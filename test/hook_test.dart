import 'dart:io';

import 'package:code_assets/code_assets.dart';
import 'package:hooks/hooks.dart';
import 'package:test/test.dart';

import '../hook/build.dart' as hook;

void main() {
  late Directory temp;

  setUp(() {
    temp = Directory.systemTemp.createTempSync('avif_native_hook_');
  });

  tearDown(() {
    if (temp.existsSync()) temp.deleteSync(recursive: true);
  });

  PackageUserDefines defines(Map<String, Object?> values) => PackageUserDefines(
    workspacePubspec: PackageUserDefinesSource(
      defines: values,
      basePath: temp.uri,
    ),
  );

  File createLibrary(String relativePath) {
    final file = File.fromUri(temp.uri.resolve(relativePath));
    file.parent.createSync(recursive: true);
    file.writeAsBytesSync(const <int>[0]);
    return file;
  }

  List<CodeAsset> codeAssets(BuildOutput output) => [
    for (final asset in output.assets.encodedAssets)
      if (asset.isCodeAsset) CodeAsset.fromEncoded(asset),
  ];

  test(
    'bundles a locally built library from the library user define',
    () async {
      final library = createLibrary('build/${_libraryFileName()}');
      await testCodeBuildHook(
        mainMethod: hook.main,
        userDefines: defines({'library': 'build/${_libraryFileName()}'}),
        check: (input, output) {
          expect(output.dependencies, contains(library.uri));
          expect(
            output.dependencies,
            isNot(contains(input.packageRoot.resolve('native/manifest.json'))),
          );
          final asset = codeAssets(output).single;
          expect(asset.id, 'package:avif_native/src/avif_ffi.dart');
          expect(asset.file, library.uri);
          expect(asset.linkMode, isA<DynamicLoadingBundled>());
        },
      );
    },
  );

  test('supports an absolute library path', () async {
    final library = createLibrary('absolute/${_libraryFileName()}');
    await testCodeBuildHook(
      mainMethod: hook.main,
      userDefines: defines({'library': library.path}),
      check: (_, output) {
        expect(codeAssets(output).single.file, library.uri);
      },
    );
  });

  test('expands {target}, {profile}, and {libraryFileName}', () async {
    final library = createLibrary(
      '${_expectedTarget()}/decode-dav1d/${_libraryFileName()}',
    );
    await testCodeBuildHook(
      mainMethod: hook.main,
      userDefines: defines({
        'features': 'decode',
        'library': '{target}/{profile}/{libraryFileName}',
      }),
      check: (_, output) {
        expect(codeAssets(output).single.file, library.uri);
      },
    );
  });

  test('resolves a different library for every Android ABI', () async {
    for (final (architecture, target) in const [
      (Architecture.arm64, 'android-arm64'),
      (Architecture.arm, 'android-arm'),
    ]) {
      final library = createLibrary('$target/decode-dav1d/libavif_native.so');
      await testCodeBuildHook(
        mainMethod: hook.main,
        targetOS: OS.android,
        targetArchitecture: architecture,
        userDefines: defines({
          'features': 'decode',
          'library': '{target}/{profile}/{libraryFileName}',
        }),
        check: (_, output) {
          expect(codeAssets(output).single.file, library.uri);
        },
      );
    }
  });

  test('rejects a library define that is not a string', () async {
    await expectLater(
      testCodeBuildHook(
        mainMethod: hook.main,
        userDefines: defines({'library': true}),
        check: (_, _) {},
      ),
      throwsA(isA<FormatException>()),
    );
  });

  test('rejects a missing library file', () async {
    await expectLater(
      testCodeBuildHook(
        mainMethod: hook.main,
        userDefines: defines({'library': 'missing/${_libraryFileName()}'}),
        check: (_, _) {},
      ),
      throwsA(isA<StateError>()),
    );
  });

  test('rejects unknown placeholders', () async {
    await expectLater(
      testCodeBuildHook(
        mainMethod: hook.main,
        userDefines: defines({'library': '{platform}/${_libraryFileName()}'}),
        check: (_, _) {},
      ),
      throwsA(isA<FormatException>()),
    );
  });
}

/// The default shared library file name of the host, matching what
/// `tool/native/build_unix.sh` and `tool/native/build_windows.ps1` produce.
String _libraryFileName() => OS.current.dylibFileName('avif_native');

/// The `target` placeholder value for the host, mirroring `_target` in
/// `hook/build.dart`.
String _expectedTarget() {
  final os = OS.current;
  final arch = Architecture.current;
  return switch (os) {
    OS.macOS => 'macos-${arch.name}',
    OS.linux => 'linux-${arch.name}',
    OS.windows => 'windows-${arch.name}',
    _ => throw UnsupportedError('Unsupported host: ${os.name} ${arch.name}'),
  };
}
