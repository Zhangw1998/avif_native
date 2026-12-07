# avif_native

Pure Dart AVIF encoding and decoding through FFI and Dart native-assets hooks. Consumers do not install libavif, codecs, CMake, or a compiler.

For Flutter widgets and image providers, use [`flutter_avif_native`](https://github.com/Zhangw1998/flutter_avif_native).

## Build configuration

Configuration belongs in the application or workspace root `pubspec.yaml`:

```yaml
hooks:
  user_defines:
    avif_native:
      features: full       # decode, encode, full, or auto
      decoder: dav1d       # aom or dav1d
      encoder: aom         # aom
```

Available initial profiles:

```text
decode + dav1d
encode + aom
full + aom + aom
full + dav1d + aom
```

For the smallest decode- or encode-only build, `features` is enough:

```yaml
hooks:
  user_defines:
    avif_native:
      features: decode # defaults to dav1d
```

```yaml
hooks:
  user_defines:
    avif_native:
      features: encode # defaults to aom
```

`auto` currently uses the selected full profile. A future link hook can infer used FFI symbols.

All variants export the same ABI. Check `avifNativeCapabilities`, or let unsupported encode/decode calls throw `UnsupportedError` with configuration instructions.

### Building from source

Packagers that must build the native library from source (F-Droid, Nix, and other distributions) can point the hook at their build instead of downloading a release artifact:

```yaml
hooks:
  user_defines:
    avif_native:
      library: path/to/libavif_native.dylib
```

A relative `library` path is resolved against the `pubspec.yaml` that declares it; absolute paths are used as-is. When `library` is set the hook bundles that file as the code asset and skips the release manifest, the download, and the SHA-256 checks. `features`, `decoder`, and `encoder` then only affect the `{profile}` placeholder described below.

Flutter runs the build hook once per target: once for every Android ABI in an Android build, and once per architecture for macOS and iOS. A single define can cover all of them with the `{target}`, `{profile}`, and `{libraryFileName}` placeholders, whose values match `native/manifest.json` and the build scripts in `tool/native/`:

```yaml
hooks:
  user_defines:
    avif_native:
      features: full
      decoder: dav1d
      library: prebuilt/{target}/{profile}/{libraryFileName}
```

`tool/native/build_unix.sh` writes `dist/{target}/{profile}/{libraryFileName}`, so point `prebuilt/` at a copy of `dist/` for the app. A universal Android build with the `full + dav1d + aom` profile needs every ABI Flutter targets:

```sh
tool/native/build_unix.sh android-arm full-dav1d-aom
tool/native/build_unix.sh android-arm64 full-dav1d-aom
tool/native/build_unix.sh android-x64 full-dav1d-aom
```

Without placeholders, or when building one target at a time, use the plain path of that target's library (for example `--target-platform android-arm64`). `{profile}` follows the `features`, `decoder`, and `encoder` defines and defaults to `full-aom-aom`. Libraries supplied this way are bundled as-is: build them for the target operating system and architecture, since no checksum is verified.

## API

```dart
import 'dart:io';
import 'package:avif_native/avif_native.dart';

void main() {
  final image = decodeAvif(File('image.avif').readAsBytesSync());
  final encoded = encodeAvifFrames(
    width: image.width,
    height: image.height,
    frames: [
      for (final frame in image.frames)
        AvifEncodeFrame(rgba: frame.rgba, duration: frame.duration),
    ],
  );
  File('output.avif').writeAsBytesSync(encoded);
}
```

Supports still and animated AVIF, alpha, EXIF bytes, quantizers, codec speed, threads, timescale, and repetition count.

Decoded frames are straight (non-premultiplied) RGBA by default. Pass
`premultiplyAlpha: true` when handing pixels to a renderer that expects
premultiplied alpha, such as Flutter's `ui.PixelFormat.rgba8888`:

```dart
final image = decodeAvif(bytes, premultiplyAlpha: true);
```

`encodeAvifFrames` expects straight RGBA, so do not feed premultiplied frames
back into the encoder.

Native sources are pinned in `native/versions.json`; third-party licenses are in `LICENSES/`.
