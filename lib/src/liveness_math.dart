import 'dart:math' as math;

import 'models.dart';

class FacePoint {
  const FacePoint(this.x, this.y);

  final double x;
  final double y;
}

class FaceBox {
  const FaceBox({
    required this.x,
    required this.y,
    required this.width,
    required this.height,
  });

  final double x;
  final double y;
  final double width;
  final double height;

  FacePoint get center => FacePoint(x + width / 2, y + height / 2);
}

class LivenessMath {
  const LivenessMath._();

  static double distance(FacePoint a, FacePoint b) {
    return math.sqrt(math.pow(a.x - b.x, 2) + math.pow(a.y - b.y, 2));
  }

  static FacePoint center(List<FacePoint> points) {
    final sum = points.fold(
      const FacePoint(0, 0),
      (acc, point) => FacePoint(acc.x + point.x, acc.y + point.y),
    );
    return FacePoint(sum.x / points.length, sum.y / points.length);
  }

  static double eyeAspectRatio(List<FacePoint> eye) {
    if (eye.length < 6) {
      return double.nan;
    }

    final p2p6 = distance(eye[1], eye[5]);
    final p3p5 = distance(eye[2], eye[4]);
    final p1p4 = distance(eye[0], eye[3]);
    return (p2p6 + p3p5) / (2.0 * p1p4);
  }

  static double averageEyeAspectRatio(
    List<FacePoint> leftEye,
    List<FacePoint> rightEye,
  ) {
    return (eyeAspectRatio(leftEye) + eyeAspectRatio(rightEye)) / 2;
  }

  static bool areBothEyesValid(
    List<FacePoint> leftEye,
    List<FacePoint> rightEye,
  ) {
    if (leftEye.length < 6 || rightEye.length < 6) {
      return false;
    }

    final leftEar = eyeAspectRatio(leftEye);
    final rightEar = eyeAspectRatio(rightEye);
    return leftEar.isFinite && rightEar.isFinite && leftEar > 0 && rightEar > 0;
  }

  static bool isFacingForward({
    required List<FacePoint> nose,
    required List<FacePoint> leftEye,
    required List<FacePoint> rightEye,
    required List<FacePoint> mouth,
    required double maxFaceAngle,
  }) {
    if (nose.length < 4 ||
        leftEye.isEmpty ||
        rightEye.isEmpty ||
        mouth.isEmpty) {
      return false;
    }

    final noseTip = nose[3];
    final leftEyeCenter = center(leftEye);
    final rightEyeCenter = center(rightEye);
    final mouthCenter = center(mouth);
    final eyeDistance = (leftEyeCenter.x - rightEyeCenter.x).abs();
    final eyeMidpoint = (leftEyeCenter.x + rightEyeCenter.x) / 2;
    final noseOffset = (noseTip.x - eyeMidpoint).abs();
    final horizontalAlignment =
        eyeDistance > 0 && noseOffset / eyeDistance < 0.15;
    final eyeLevel = (leftEyeCenter.y + rightEyeCenter.y) / 2;
    final noseToMouthDistance = (noseTip.y - mouthCenter.y).abs();
    final eyeToNoseDistance = (noseTip.y - eyeLevel).abs();
    final verticalAlignment = eyeToNoseDistance > 0 && noseToMouthDistance > 0;
    final eyeAngle = math.atan2(
          rightEyeCenter.y - leftEyeCenter.y,
          rightEyeCenter.x - leftEyeCenter.x,
        ) *
        180 /
        math.pi;

    return horizontalAlignment &&
        verticalAlignment &&
        eyeAngle.abs() < maxFaceAngle;
  }
}

class LivenessStabilityTracker {
  LivenessStabilityTracker({
    this.requiredStableFrames = 3,
    this.maxMovementDeltaPx = 12,
    this.maxSizeDeltaRatio = 0.08,
  });

  final int requiredStableFrames;
  final double maxMovementDeltaPx;
  final double maxSizeDeltaRatio;

  FaceBox? _lastBox;
  int _stableFrameCount = 0;

  int get stableFrameCount => _stableFrameCount;

  bool update(FaceBox box) {
    final lastBox = _lastBox;
    if (lastBox == null) {
      _lastBox = box;
      _stableFrameCount = 0;
      return false;
    }

    final centerMovement = LivenessMath.distance(box.center, lastBox.center);
    final widthDeltaRatio = (box.width - lastBox.width).abs() / lastBox.width;
    final heightDeltaRatio =
        (box.height - lastBox.height).abs() / lastBox.height;
    final stable = centerMovement < maxMovementDeltaPx &&
        widthDeltaRatio < maxSizeDeltaRatio &&
        heightDeltaRatio < maxSizeDeltaRatio;

    _lastBox = box;
    _stableFrameCount = stable ? _stableFrameCount + 1 : 0;
    return _stableFrameCount >= requiredStableFrames;
  }

  void reset() {
    _lastBox = null;
    _stableFrameCount = 0;
  }
}

class SmileDwellTracker {
  SmileDwellTracker({this.requiredDwell = const Duration(milliseconds: 250)});

  final Duration requiredDwell;
  DateTime? _startedAt;

  bool update({required bool isSmiling, required DateTime now}) {
    if (!isSmiling) {
      _startedAt = null;
      return false;
    }

    _startedAt ??= now;
    return now.difference(_startedAt!) >= requiredDwell;
  }

  void reset() {
    _startedAt = null;
  }
}

class LivenessStageLogic {
  const LivenessStageLogic._();

  static LivenessStage afterStraightSnapshot(SingleAction? singleAction) {
    return singleAction == SingleAction.smile
        ? LivenessStage.smile
        : LivenessStage.blink;
  }

  static LivenessStage afterBlink(SingleAction? singleAction) {
    return singleAction == SingleAction.blink
        ? LivenessStage.completed
        : LivenessStage.smile;
  }

  static bool hasTimedOut({
    required DateTime start,
    required DateTime now,
    required Duration maxDuration,
  }) {
    return now.difference(start) > maxDuration;
  }
}
