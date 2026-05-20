import 'face_liveness_controller.dart';
import 'models.dart';

class UnsupportedFaceLivenessController implements FaceLivenessController {
  UnsupportedFaceLivenessController({
    required this.options,
    required this.onStateChanged,
    required this.onError,
  });

  final FaceDetectionOptions options;
  final FaceLivenessStateChanged onStateChanged;
  final FaceLivenessError onError;

  FaceLivenessState _state = const FaceLivenessState();

  @override
  String? get viewType => null;

  @override
  FaceLivenessState get state => _state;

  @override
  Future<void> start() async {
    _state = _state.copyWith(stage: LivenessStage.idle);
    onStateChanged(_state);
    onError('Face liveness is only supported on Flutter web.');
  }

  @override
  Future<void> stop() async {
    _state = const FaceLivenessState();
    onStateChanged(_state);
  }

  @override
  void dispose() {}
}

FaceLivenessController createFaceLivenessController({
  required FaceDetectionOptions options,
  required FaceLivenessStateChanged onStateChanged,
  required FaceLivenessError onError,
  required FaceLivenessCompleted onCompleted,
  required FaceDetectionStatusChanged onFaceDetectionStatusChanged,
}) {
  return UnsupportedFaceLivenessController(
    options: options,
    onStateChanged: onStateChanged,
    onError: onError,
  );
}
