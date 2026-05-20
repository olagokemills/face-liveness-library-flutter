# Web setup

This package targets Flutter `>=3.44.0` and Dart `>=3.12.0`. Browser APIs are
implemented with `package:web` plus `dart:js_interop`, not `dart:html`.

Add face-api.js to the hosting app's `web/index.html` before Flutter boots:

```html
<script src="https://cdn.jsdelivr.net/npm/face-api.js@0.22.2/dist/face-api.min.js"></script>
```

Camera access requires HTTPS or localhost.

For best UX, preload models before `runApp`:

```dart
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await preloadFaceLivenessModels();
  runApp(const MyApp());
}
```

The default model URL expects app-hosted assets:

```text
assets/assets/face-liveness/models
```

If models are served from a different path, pass:

```dart
const FaceDetectionOptions(modelUrl: '/assets/face-liveness/models')
```

If the model files are committed into this package and shipped as package
assets, use:

```dart
await preloadFaceLivenessModels(modelUrl: packageFaceLivenessModelUrl);

FaceLiveness(
  options: const FaceDetectionOptions(
    modelUrl: packageFaceLivenessModelUrl,
  ),
)
```
