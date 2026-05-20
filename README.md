# Face Validator Flutter

A Flutter web-only face liveness scaffold based on the behavior of
`ugx-face-liveness@1.0.0`.

## Platform Baseline

- Flutter: `>=3.44.0`
- Dart: `>=3.12.0 <4.0.0`
- Web bindings: `package:web`
- JS bridge: `dart:js_interop` and `dart:js_interop_unsafe`

The implementation does not use `dart:html` or `dart:js`. Those older web
libraries are deprecated in current Dart; `package:web` is the supported path
for browser APIs.

The package uses browser camera APIs, `face-api.js`, and face-api model assets
to guide a user through:

1. Look straight and hold still.
2. Auto-capture a JPEG snapshot.
3. Blink once.
4. Smile.
5. Return the JPEG snapshot plus an optional WebM recording.

It does not use native Android or iOS APIs. Non-web platforms return a clear
unsupported error.

## Install

Add this package to your app, then import:

```dart
import 'package:face_validator_flt/face_liveness.dart';
```

## Web Setup

### 1. Load face-api.js

Add `face-api.js` to your Flutter web app's `web/index.html` before Flutter
boots:

```html
<script src="https://cdn.jsdelivr.net/npm/face-api.js@0.22.2/dist/face-api.min.js"></script>
```

This mirrors the current TypeScript integration. The Flutter package calls the
same browser global: `window.faceapi`.

### 2. Add model files

Download the face-api.js model files from:

```text
https://github.com/justadudewhohacks/face-api.js-models
```

Place them under:

```text
assets/face-liveness/models/
```

Then register the folder in the hosting app's `pubspec.yaml`:

```yaml
flutter:
  assets:
    - assets/face-liveness/models/
```

The default model URL is the Flutter web URL for app assets:

```text
assets/assets/face-liveness/models
```

That means the default works when the model files are in the app's own
`assets/face-liveness/models/` directory.

## Preload Models At App Startup

Yes, you should preload the models at entry point if you want to avoid slow
loading when the user taps "Start verification".

```dart
import 'package:face_validator_flt/face_liveness.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  if (kIsWeb) {
    await preloadFaceLivenessModels();
  }

  runApp(const MyApp());
}
```

If your app serves models from a custom path:

```dart
await preloadFaceLivenessModels(
  modelUrl: '/assets/face-liveness/models',
);
```

Use the same URL in the widget options:

```dart
FaceLiveness(
  options: const FaceDetectionOptions(
    modelUrl: '/assets/face-liveness/models',
  ),
)
```

The preload function is cached by `modelUrl`. If the widget starts after a
successful preload, it reuses the loaded face-api nets instead of fetching the
models again.

## Usage

```dart
FaceLiveness(
  showDebug: true,
  options: const FaceDetectionOptions(),
  onFaceDetectionStatusChange: (isValid) {},
  onError: (message) {},
  onCompleted: (result) {
    final snapshot = result.snapshot;
    final video = result.video;
  },
)
```

## Full Page Example

```dart
class VerifyFacePage extends StatelessWidget {
  const VerifyFacePage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Verify face')),
      body: Center(
        child: FaceLiveness(
          showDebug: false,
          options: const FaceDetectionOptions(
            detectionInterval: Duration(milliseconds: 120),
            scoreThreshold: 0.3,
            minConfidence: 0.35,
            maxFaceAngle: 10,
            recordVideo: true,
            maxConsecutiveDetectionErrors: 8,
            autoRecoverCamera: true,
          ),
          onFaceDetectionStatusChange: (isValid) {
            // Optional: update surrounding form state.
          },
          onError: (message) {
            // Show message in your app's error surface.
          },
          onCompleted: (result) async {
            // result.snapshot is JPEG bytes.
            // result.video is WebM bytes when MediaRecorder is available.
            await uploadLivenessMedia(
              snapshot: result.snapshot,
              snapshotMimeType: result.snapshotMimeType,
              video: result.video,
              videoMimeType: result.videoMimeType,
            );
          },
        ),
      ),
    );
  }
}
```

## Single-Action Mode

For a shorter flow, require only blink or smile after the straight-frame
snapshot:

```dart
FaceLiveness(
  options: const FaceDetectionOptions(
    singleAction: SingleAction.blink,
  ),
)
```

```dart
FaceLiveness(
  options: const FaceDetectionOptions(
    singleAction: SingleAction.smile,
  ),
)
```

## Avoiding Manual Stop/Retry

This scaffold is designed so users should not need to stop and retry just
because detection is slow or temporarily misses the face.

- The widget keeps scanning when no face is found.
- The liveness timeout starts after the first valid face is detected, not when
  the camera opens.
- Transient `face-api.js` detection errors are tolerated.
- After repeated detection errors, the web controller restarts the camera stream
  automatically when `autoRecoverCamera` is enabled.

Tune the recovery behavior with:

```dart
FaceLiveness(
  options: const FaceDetectionOptions(
    maxConsecutiveDetectionErrors: 8,
    autoRecoverCamera: true,
  ),
)
```

For kiosk-style flows where the user may take longer to align their face, either
increase `maxLivenessDuration` or keep the default and rely on the fact that the
timer starts only after a valid face has been seen.

## Packaging Models In The Plugin

Technically, yes: the model files can be packaged as Flutter package assets.
This repo already contains `assets/face-liveness/models/` and exposes the
constant:

```dart
packageFaceLivenessModelUrl
```

which resolves to:

```text
assets/packages/face_validator_flt/assets/face-liveness/models
```

To make that work, commit the real face-api model files into this package's
`assets/face-liveness/models/` directory and use:

```dart
await preloadFaceLivenessModels(
  modelUrl: packageFaceLivenessModelUrl,
);

FaceLiveness(
  options: const FaceDetectionOptions(
    modelUrl: packageFaceLivenessModelUrl,
  ),
)
```

The tradeoff is package size and licensing. The current scaffold ships only a
placeholder README in the model directory. For production, either package the
models here after confirming license/size is acceptable, or host them in the app
so each app controls model versioning and cache headers.

For a runnable demo, see `example/`.

## Limitations

This mirrors the upstream Angular package's browser-side heuristic checks. It is
not a production-grade anti-spoofing model by itself. For identity verification,
send the captured media to a server-side verification system.
