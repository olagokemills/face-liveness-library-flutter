import 'package:face_validator_flt/face_liveness.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('LivenessMath', () {
    test('calculates eye aspect ratio', () {
      final eye = [
        const FacePoint(0, 0),
        const FacePoint(1, -1),
        const FacePoint(2, -1),
        const FacePoint(4, 0),
        const FacePoint(2, 1),
        const FacePoint(1, 1),
      ];

      expect(LivenessMath.eyeAspectRatio(eye), closeTo(0.5, 0.001));
    });

    test('validates both eyes', () {
      final eye = [
        const FacePoint(0, 0),
        const FacePoint(1, -1),
        const FacePoint(2, -1),
        const FacePoint(4, 0),
        const FacePoint(2, 1),
        const FacePoint(1, 1),
      ];

      expect(LivenessMath.areBothEyesValid(eye, eye), isTrue);
      expect(LivenessMath.areBothEyesValid(eye.take(3).toList(), eye), isFalse);
    });

    test('detects forward-facing landmark geometry', () {
      final leftEye = [
        const FacePoint(40, 40),
        const FacePoint(42, 39),
        const FacePoint(44, 39),
        const FacePoint(46, 40),
        const FacePoint(44, 41),
        const FacePoint(42, 41),
      ];
      final rightEye = [
        const FacePoint(80, 40),
        const FacePoint(82, 39),
        const FacePoint(84, 39),
        const FacePoint(86, 40),
        const FacePoint(84, 41),
        const FacePoint(82, 41),
      ];

      expect(
        LivenessMath.isFacingForward(
          nose: const [
            FacePoint(63, 50),
            FacePoint(64, 54),
            FacePoint(65, 58),
            FacePoint(64, 62),
          ],
          leftEye: leftEye,
          rightEye: rightEye,
          mouth: const [
            FacePoint(52, 84),
            FacePoint(64, 88),
            FacePoint(76, 84),
          ],
          maxFaceAngle: 10,
        ),
        isTrue,
      );
    });
  });

  group('LivenessStabilityTracker', () {
    test('requires consecutive stable frames', () {
      final tracker = LivenessStabilityTracker(requiredStableFrames: 2);

      expect(
        tracker.update(
          const FaceBox(x: 0, y: 0, width: 100, height: 120),
        ),
        isFalse,
      );
      expect(
        tracker.update(
          const FaceBox(x: 2, y: 2, width: 101, height: 121),
        ),
        isFalse,
      );
      expect(
        tracker.update(
          const FaceBox(x: 3, y: 3, width: 102, height: 122),
        ),
        isTrue,
      );
    });

    test('resets on large movement', () {
      final tracker = LivenessStabilityTracker(requiredStableFrames: 1);

      tracker.update(const FaceBox(x: 0, y: 0, width: 100, height: 120));
      expect(
        tracker.update(const FaceBox(x: 100, y: 0, width: 100, height: 120)),
        isFalse,
      );
      expect(tracker.stableFrameCount, 0);
    });
  });

  group('SmileDwellTracker', () {
    test('requires continuous smile dwell', () {
      final start = DateTime(2026);
      final tracker = SmileDwellTracker(
        requiredDwell: const Duration(milliseconds: 250),
      );

      expect(tracker.update(isSmiling: true, now: start), isFalse);
      expect(
        tracker.update(
          isSmiling: true,
          now: start.add(const Duration(milliseconds: 249)),
        ),
        isFalse,
      );
      expect(
        tracker.update(
          isSmiling: true,
          now: start.add(const Duration(milliseconds: 250)),
        ),
        isTrue,
      );
    });

    test('resets when smile is lost', () {
      final start = DateTime(2026);
      final tracker = SmileDwellTracker(
        requiredDwell: const Duration(milliseconds: 250),
      );

      tracker.update(isSmiling: true, now: start);
      tracker.update(
        isSmiling: false,
        now: start.add(const Duration(milliseconds: 200)),
      );
      expect(
        tracker.update(
          isSmiling: true,
          now: start.add(const Duration(milliseconds: 300)),
        ),
        isFalse,
      );
    });
  });

  group('LivenessStageLogic', () {
    test('selects next stage after straight snapshot', () {
      expect(
        LivenessStageLogic.afterStraightSnapshot(null),
        LivenessStage.blink,
      );
      expect(
        LivenessStageLogic.afterStraightSnapshot(SingleAction.blink),
        LivenessStage.blink,
      );
      expect(
        LivenessStageLogic.afterStraightSnapshot(SingleAction.smile),
        LivenessStage.smile,
      );
    });

    test('selects next stage after blink', () {
      expect(LivenessStageLogic.afterBlink(null), LivenessStage.smile);
      expect(
        LivenessStageLogic.afterBlink(SingleAction.blink),
        LivenessStage.completed,
      );
    });

    test('detects timeout only after max duration is exceeded', () {
      final start = DateTime(2026);
      expect(
        LivenessStageLogic.hasTimedOut(
          start: start,
          now: start.add(const Duration(seconds: 20)),
          maxDuration: const Duration(seconds: 20),
        ),
        isFalse,
      );
      expect(
        LivenessStageLogic.hasTimedOut(
          start: start,
          now: start.add(const Duration(seconds: 21)),
          maxDuration: const Duration(seconds: 20),
        ),
        isTrue,
      );
    });
  });
}
