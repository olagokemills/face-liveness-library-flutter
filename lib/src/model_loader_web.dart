import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'models.dart';

const appFaceLivenessModelUrl = 'assets/assets/face-liveness/models';
const packageFaceLivenessModelUrl =
    'assets/packages/face_validator_flt/assets/face-liveness/models';

final Set<String> _loadedModelUrls = <String>{};
final Map<String, Future<void>> _loadingModelUrls = <String, Future<void>>{};

Future<void> preloadFaceLivenessModels({
  String modelUrl = appFaceLivenessModelUrl,
}) {
  if (_loadedModelUrls.contains(modelUrl)) {
    return Future.value();
  }

  return _loadingModelUrls.putIfAbsent(modelUrl, () async {
    try {
      final faceapi = globalContext.getProperty<JSAny?>('faceapi'.toJS);
      if (faceapi == null || faceapi.isUndefinedOrNull) {
        throw StateError(
          'face-api.js was not found. Add the CDN script to web/index.html.',
        );
      }

      final nets = (faceapi as JSObject).getProperty<JSObject>('nets'.toJS);
      await Future.wait([
        _loadNet(nets, 'tinyFaceDetector', modelUrl),
        _loadNet(nets, 'faceLandmark68Net', modelUrl),
        _loadNet(nets, 'faceRecognitionNet', modelUrl),
        _loadNet(nets, 'faceExpressionNet', modelUrl),
      ]);
      _loadedModelUrls.add(modelUrl);
    } catch (_) {
      _loadingModelUrls.remove(modelUrl);
      rethrow;
    }
  });
}

Future<void> ensureFaceLivenessModelsLoaded(FaceDetectionOptions options) {
  return preloadFaceLivenessModels(modelUrl: options.modelUrl);
}

Future<void> _loadNet(JSObject nets, String netName, String modelUrl) {
  final net = nets.getProperty<JSObject>(netName.toJS);
  final promise = net.callMethod<JSPromise<JSAny>>(
    'loadFromUri'.toJS,
    modelUrl.toJS,
  );
  return promise.toDart.then((_) {});
}
