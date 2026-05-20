import 'models.dart';

const appFaceLivenessModelUrl = 'assets/assets/face-liveness/models';
const packageFaceLivenessModelUrl =
    'assets/packages/face_validator_flt/assets/face-liveness/models';

Future<void> preloadFaceLivenessModels({
  String modelUrl = appFaceLivenessModelUrl,
}) {
  throw UnsupportedError('Face liveness model preloading is only supported on web.');
}

Future<void> ensureFaceLivenessModelsLoaded(FaceDetectionOptions options) {
  return preloadFaceLivenessModels(modelUrl: options.modelUrl);
}
