import 'dart:js' as js;
import 'dart:js_util' as js_util;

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
      final faceapi = js.context['faceapi'];
      if (faceapi == null) {
        throw StateError(
          'face-api.js was not found. Add the CDN script to web/index.html.',
        );
      }

      final nets = js_util.getProperty<Object>(faceapi, 'nets');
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

Future<void> _loadNet(Object nets, String netName, String modelUrl) {
  final net = js_util.getProperty<Object>(nets, netName);
  final promise = js_util.callMethod<Object>(net, 'loadFromUri', [modelUrl]);
  return js_util.promiseToFuture<void>(promise);
}
