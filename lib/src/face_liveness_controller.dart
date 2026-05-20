import 'models.dart';

typedef FaceLivenessStateChanged = void Function(FaceLivenessState state);
typedef FaceLivenessError = void Function(String message);
typedef FaceLivenessCompleted = void Function(FaceLivenessResult result);
typedef FaceDetectionStatusChanged = void Function(bool isValid);

abstract class FaceLivenessController {
  String? get viewType;

  FaceLivenessState get state;

  Future<void> start();

  Future<void> stop();

  void dispose();
}
