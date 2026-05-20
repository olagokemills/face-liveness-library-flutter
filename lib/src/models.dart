import 'dart:typed_data';

enum SingleAction { blink, smile }

enum LivenessStage { idle, lookStraight, blink, smile, completed }

class FaceDetectionOptions {
  const FaceDetectionOptions({
    this.detectionInterval = const Duration(milliseconds: 120),
    this.scoreThreshold = 0.3,
    this.minConfidence = 0.35,
    this.maxFaceAngle = 10,
    this.singleAction,
    this.modelUrl = 'assets/assets/face-liveness/models',
    this.maxLivenessDuration = const Duration(seconds: 20),
    this.recordVideo = true,
    this.maxConsecutiveDetectionErrors = 8,
    this.autoRecoverCamera = true,
  });

  final Duration detectionInterval;

  /// Minimum face detector score accepted by face-api.js.
  final double scoreThreshold;

  /// Minimum confidence this package treats as an aligned valid face.
  final double minConfidence;

  /// Maximum eye-line roll angle accepted by the forward-facing helper.
  final double maxFaceAngle;

  /// Optional shorter flow after the straight-frame snapshot.
  final SingleAction? singleAction;

  /// URL passed to face-api.js `loadFromUri`.
  ///
  /// For app-hosted Flutter web assets, use:
  /// `assets/assets/face-liveness/models`.
  ///
  /// For package-hosted assets, use `packageFaceLivenessModelUrl`.
  final String modelUrl;

  /// Maximum duration after the first valid face is detected.
  ///
  /// The timer intentionally does not start when the camera opens, so slow
  /// model detection or initial alignment does not force a manual retry.
  final Duration maxLivenessDuration;

  /// Whether to record optional WebM video with `MediaRecorder`.
  final bool recordVideo;

  /// Number of consecutive face-api exceptions before camera auto-recovery.
  final int maxConsecutiveDetectionErrors;

  /// Restarts the browser camera stream after repeated detection exceptions.
  final bool autoRecoverCamera;
}

class FaceDetectionResult {
  const FaceDetectionResult({
    required this.faceCount,
    required this.isFacingForward,
    required this.confidence,
    this.facePosition,
  });

  final int faceCount;
  final bool isFacingForward;
  final double confidence;
  final FacePosition? facePosition;

  static const empty = FaceDetectionResult(
    faceCount: 0,
    isFacingForward: false,
    confidence: 0,
  );
}

class FacePosition {
  const FacePosition({
    required this.x,
    required this.y,
    required this.width,
    required this.height,
  });

  final double x;
  final double y;
  final double width;
  final double height;
}

class FaceLivenessResult {
  const FaceLivenessResult({
    required this.snapshot,
    required this.snapshotMimeType,
    this.video,
    this.videoMimeType,
  });

  final Uint8List snapshot;
  final String snapshotMimeType;
  final Uint8List? video;
  final String? videoMimeType;
}

class FaceLivenessState {
  const FaceLivenessState({
    this.isLoadingModel = false,
    this.isModelLoaded = false,
    this.isCameraReady = false,
    this.imageCaptured = false,
    this.isValidFaceDetected = false,
    this.faceDetectionAttempted = false,
    this.lastDetectionResult,
    this.stage = LivenessStage.idle,
    this.hasStraightSnapshot = false,
    this.blinkDetected = false,
    this.smileDetected = false,
    this.bothEyesVisible = true,
    this.snapshotObjectUrl,
  });

  final bool isLoadingModel;
  final bool isModelLoaded;
  final bool isCameraReady;
  final bool imageCaptured;
  final bool isValidFaceDetected;
  final bool faceDetectionAttempted;
  final FaceDetectionResult? lastDetectionResult;
  final LivenessStage stage;
  final bool hasStraightSnapshot;
  final bool blinkDetected;
  final bool smileDetected;
  final bool bothEyesVisible;
  final String? snapshotObjectUrl;

  FaceLivenessState copyWith({
    bool? isLoadingModel,
    bool? isModelLoaded,
    bool? isCameraReady,
    bool? imageCaptured,
    bool? isValidFaceDetected,
    bool? faceDetectionAttempted,
    FaceDetectionResult? lastDetectionResult,
    LivenessStage? stage,
    bool? hasStraightSnapshot,
    bool? blinkDetected,
    bool? smileDetected,
    bool? bothEyesVisible,
    String? snapshotObjectUrl,
    bool clearSnapshotObjectUrl = false,
  }) {
    return FaceLivenessState(
      isLoadingModel: isLoadingModel ?? this.isLoadingModel,
      isModelLoaded: isModelLoaded ?? this.isModelLoaded,
      isCameraReady: isCameraReady ?? this.isCameraReady,
      imageCaptured: imageCaptured ?? this.imageCaptured,
      isValidFaceDetected: isValidFaceDetected ?? this.isValidFaceDetected,
      faceDetectionAttempted:
          faceDetectionAttempted ?? this.faceDetectionAttempted,
      lastDetectionResult: lastDetectionResult ?? this.lastDetectionResult,
      stage: stage ?? this.stage,
      hasStraightSnapshot: hasStraightSnapshot ?? this.hasStraightSnapshot,
      blinkDetected: blinkDetected ?? this.blinkDetected,
      smileDetected: smileDetected ?? this.smileDetected,
      bothEyesVisible: bothEyesVisible ?? this.bothEyesVisible,
      snapshotObjectUrl: clearSnapshotObjectUrl
          ? null
          : snapshotObjectUrl ?? this.snapshotObjectUrl,
    );
  }
}
