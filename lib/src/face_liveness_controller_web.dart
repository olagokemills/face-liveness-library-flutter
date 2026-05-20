import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';
import 'dart:ui_web' as ui_web;

import 'package:web/web.dart' as web;

import 'face_liveness_controller.dart';
import 'liveness_math.dart';
import 'model_loader.dart';
import 'models.dart';

class WebFaceLivenessController implements FaceLivenessController {
  WebFaceLivenessController({
    required this.options,
    required this.onStateChanged,
    required this.onError,
    required this.onCompleted,
    required this.onFaceDetectionStatusChanged,
  }) {
    _video
      ..autoplay = true
      ..muted = true
      ..setAttribute('playsinline', 'true')
      ..style.width = '100%'
      ..style.height = '100%'
      ..style.objectFit = 'cover'
      ..style.transform = 'scaleX(-1)';

    _viewType = 'face-liveness-video-${DateTime.now().microsecondsSinceEpoch}';
    ui_web.platformViewRegistry.registerViewFactory(_viewType, (_) => _video);
  }

  final FaceDetectionOptions options;
  final FaceLivenessStateChanged onStateChanged;
  final FaceLivenessError onError;
  final FaceLivenessCompleted onCompleted;
  final FaceDetectionStatusChanged onFaceDetectionStatusChanged;

  final web.HTMLVideoElement _video =
      web.document.createElement('video') as web.HTMLVideoElement;
  final web.HTMLCanvasElement _canvas =
      web.document.createElement('canvas') as web.HTMLCanvasElement;
  final LivenessStabilityTracker _stabilityTracker = LivenessStabilityTracker();

  late final String _viewType;
  web.MediaStream? _stream;
  JSObject? _mediaRecorder;
  final List<web.Blob> _recordedChunks = [];
  Completer<web.Blob?>? _recordingStopCompleter;
  web.Blob? _snapshotBlob;
  web.Blob? _videoBlob;
  Timer? _detectionTimer;
  bool _isDetecting = false;
  bool _isRecoveringCamera = false;
  bool _disposed = false;
  int _consecutiveDetectionErrors = 0;
  int _blinkFramesBelowThreshold = 0;
  DateTime? _smileStartTime;
  DateTime? _livenessStartTime;

  static const _blinkThreshold = 0.25;
  static const _blinkFramesRequired = 1;
  static const _smileThreshold = 0.4;
  static const _smileDwell = Duration(milliseconds: 250);

  FaceLivenessState _state = const FaceLivenessState();

  @override
  String get viewType => _viewType;

  @override
  FaceLivenessState get state => _state;

  @override
  Future<void> start() async {
    await stop();
    _setState(
      const FaceLivenessState(
        stage: LivenessStage.lookStraight,
        bothEyesVisible: true,
      ),
    );
    _snapshotBlob = null;
    _videoBlob = null;
    _blinkFramesBelowThreshold = 0;
    _smileStartTime = null;
    _livenessStartTime = null;

    try {
      if (!_state.isModelLoaded) {
        await _loadFaceDetectionModels();
      }
      await _startCamera();
      _startRecording();
      _scheduleFaceDetection();
    } catch (error) {
      await stop();
      onError(_userMessageForError(error));
    }
  }

  @override
  Future<void> stop() async {
    _stopFaceDetection();
    await _stopCamera();
    _stabilityTracker.reset();
    _setState(_state.copyWith(
      isLoadingModel: false,
      isCameraReady: false,
      stage: LivenessStage.idle,
    ));
  }

  @override
  void dispose() {
    _disposed = true;
    _stopFaceDetection();
    _stream?.getTracks().forEach((track) => track.stop());
    if (_state.snapshotObjectUrl != null) {
      web.URL.revokeObjectURL(_state.snapshotObjectUrl!);
    }
  }

  Future<void> _loadFaceDetectionModels() async {
    _setState(_state.copyWith(isLoadingModel: true));
    await ensureFaceLivenessModelsLoaded(options);
    _setState(_state.copyWith(isLoadingModel: false, isModelLoaded: true));
  }

  Future<void> _startCamera() async {
    final mediaDevices = web.window.navigator.mediaDevices;
    if (mediaDevices == null) {
      throw StateError('Browser mediaDevices API is unavailable.');
    }

    final constraints = {
      'video': {
        'facingMode': 'user',
        'width': {'ideal': 1280, 'min': 640},
        'height': {'ideal': 720, 'min': 480},
      },
      'audio': false,
    }.jsify() as JSObject;
    final streamPromise = (mediaDevices as JSObject)
        .callMethod<JSPromise<web.MediaStream>>('getUserMedia'.toJS, constraints);
    _stream = await streamPromise.toDart;
    _video.srcObject = _stream;
    if (_video.readyState == 0) {
      await _waitForEvent(_video, 'loadedmetadata');
    }
    await _video.play().toDart;
    _setState(_state.copyWith(isCameraReady: true));
  }

  void _startRecording() {
    if (!options.recordVideo || _stream == null) {
      _recordingStopCompleter = Completer<web.Blob?>()..complete(null);
      return;
    }

    try {
      final vp9 = 'video/webm;codecs=vp9';
      final vp8 = 'video/webm;codecs=vp8';
      final mediaRecorderCtor =
          globalContext.getProperty<JSObject>('MediaRecorder'.toJS);
      final mimeType = mediaRecorderCtor.callMethod<JSBoolean>(
        'isTypeSupported'.toJS,
        vp9.toJS,
      ).toDart
          ? vp9
          : mediaRecorderCtor.callMethod<JSBoolean>(
              'isTypeSupported'.toJS,
              vp8.toJS,
            ).toDart
              ? vp8
              : '';

      _recordedChunks.clear();
      _recordingStopCompleter = Completer<web.Blob?>();
      _mediaRecorder = mimeType.isEmpty
          ? mediaRecorderCtor.callAsConstructor<JSObject>(_stream!)
          : mediaRecorderCtor.callAsConstructor<JSObject>(
              _stream!,
              {'mimeType': mimeType}.jsify() as JSObject,
            );
      _addEventListener(_mediaRecorder!, 'dataavailable', (event) {
        final data = (event as JSObject).getProperty<web.Blob?>('data'.toJS);
        if (data != null && data.size > 0) {
          _recordedChunks.add(data);
        }
      });
      _addEventListener(_mediaRecorder!, 'stop', (_) {
        _videoBlob = _recordedChunks.isEmpty
            ? null
            : _createBlob(
                _recordedChunks,
                _mediaRecorder!.getProperty<JSString>('mimeType'.toJS).toDart,
              );
        if (!(_recordingStopCompleter?.isCompleted ?? true)) {
          _recordingStopCompleter!.complete(_videoBlob);
        }
      });
      _mediaRecorder!.callMethod<JSAny?>('start'.toJS);
    } catch (_) {
      _videoBlob = null;
      _recordingStopCompleter = Completer<web.Blob?>()..complete(null);
    }
  }

  Future<void> _stopCamera() async {
    await _stopRecording();
    _stream?.getTracks().forEach((track) => track.stop());
    _stream = null;
    _video.srcObject = null;
  }

  Future<web.Blob?> _stopRecording() async {
    final recorder = _mediaRecorder;
    if (recorder != null &&
        recorder.getProperty<JSString>('state'.toJS).toDart != 'inactive') {
      recorder.callMethod<JSAny?>('stop'.toJS);
    }
    return _recordingStopCompleter?.future ?? Future.value(_videoBlob);
  }

  void _scheduleFaceDetection() {
    if (_disposed || !_state.isModelLoaded || !_state.isCameraReady) {
      return;
    }
    _detectionTimer = Timer(options.detectionInterval, () async {
      await _detectFace();
      _scheduleFaceDetection();
    });
  }

  void _stopFaceDetection() {
    _detectionTimer?.cancel();
    _detectionTimer = null;
    _isDetecting = false;
  }

  Future<void> _detectFace() async {
    if (_isDetecting || _video.readyState != 4) {
      return;
    }

    _isDetecting = true;
    try {
      if (_hasTimedOut) {
        await _handleTimeout();
        return;
      }

      _canvas
        ..width = _video.videoWidth
        ..height = _video.videoHeight;
      final context = _canvas.getContext('2d') as web.CanvasRenderingContext2D?;
      if (context == null) {
        return;
      }
      (context as JSObject).callMethod<JSAny?>(
        'drawImage'.toJS,
        _video,
        0.toJS,
        0.toJS,
        _canvas.width.toJS,
        _canvas.height.toJS,
      );

      final detections = await _runFaceApiDetection();
      final detectionResult = _processFaceDetections(detections);
      final wasValid = _state.isValidFaceDetected;
      final isValid = detectionResult.faceCount == 1 &&
          detectionResult.confidence >= options.minConfidence;
      if (isValid) {
        _livenessStartTime ??= DateTime.now();
      }
      _consecutiveDetectionErrors = 0;

      _setState(_state.copyWith(
        faceDetectionAttempted: true,
        lastDetectionResult: detectionResult,
        isValidFaceDetected: isValid,
      ));
      if (wasValid != isValid) {
        onFaceDetectionStatusChanged(isValid);
      }

      if (detections.length != 1) {
        _stabilityTracker.reset();
        return;
      }

      await _advanceLiveness(detections.first);
    } catch (error) {
      _consecutiveDetectionErrors++;
      _setState(_state.copyWith(isValidFaceDetected: false));
      if (options.autoRecoverCamera &&
          _consecutiveDetectionErrors >=
              options.maxConsecutiveDetectionErrors) {
        await _recoverCameraAfterDetectionErrors();
      }
    } finally {
      _isDetecting = false;
    }
  }

  Future<void> _recoverCameraAfterDetectionErrors() async {
    if (_isRecoveringCamera || _disposed) {
      return;
    }

    _isRecoveringCamera = true;
    try {
      _stopFaceDetection();
      await _stopCamera();
      if (_state.stage != LivenessStage.idle) {
        await _startCamera();
        _startRecording();
      }
      _consecutiveDetectionErrors = 0;
    } catch (recoveryError) {
      onError(_userMessageForError(recoveryError));
    } finally {
      _isRecoveringCamera = false;
    }
  }

  bool get _hasTimedOut {
    final start = _livenessStartTime;
    return start != null &&
        DateTime.now().difference(start) > options.maxLivenessDuration;
  }

  Future<List<Object>> _runFaceApiDetection() async {
    final faceapi = globalContext.getProperty<JSObject>('faceapi'.toJS);
    final detectorOptionsCtor =
        faceapi.getProperty<JSObject>('TinyFaceDetectorOptions'.toJS);
    final optionsObject = detectorOptionsCtor.callAsConstructor<JSObject>(
      {
          'inputSize': 224,
          'scoreThreshold': options.scoreThreshold,
        }.jsify() as JSObject,
    );

    final query = faceapi.callMethod<JSObject>(
      'detectAllFaces'.toJS,
      _canvas,
      optionsObject,
    );
    final withLandmarks =
        query.callMethod<JSObject>('withFaceLandmarks'.toJS);
    final promise =
        withLandmarks.callMethod<JSPromise<JSArray<JSObject>>>(
      'withFaceExpressions'.toJS,
    );
    final jsArray = await promise.toDart;
    final length = jsArray.length;
    return [
      for (var i = 0; i < length; i++)
        jsArray.getProperty<JSObject>(i.toString().toJS),
    ];
  }

  FaceDetectionResult _processFaceDetections(List<Object> detections) {
    if (detections.isEmpty) {
      return FaceDetectionResult.empty;
    }
    if (detections.length > 1) {
      return FaceDetectionResult(
        faceCount: detections.length,
        isFacingForward: false,
        confidence: 0,
      );
    }

    final detection = detections.first;
    final detectionInfo =
        (detection as JSObject).getProperty<JSObject>('detection'.toJS);
    final box = _boxFromJs(detectionInfo.getProperty<JSObject>('box'.toJS));
    final landmarks = detection.getProperty<JSObject>('landmarks'.toJS);
    final isFacingForward = LivenessMath.isFacingForward(
      nose: _pointsFromMethod(landmarks, 'getNose'),
      leftEye: _pointsFromMethod(landmarks, 'getLeftEye'),
      rightEye: _pointsFromMethod(landmarks, 'getRightEye'),
      mouth: _pointsFromMethod(landmarks, 'getMouth'),
      maxFaceAngle: options.maxFaceAngle,
    );

    return FaceDetectionResult(
      faceCount: 1,
      isFacingForward: isFacingForward,
      confidence: _numberProperty(detectionInfo, 'score'),
      facePosition: FacePosition(
        x: box.x,
        y: box.y,
        width: box.width,
        height: box.height,
      ),
    );
  }

  Future<void> _advanceLiveness(Object detection) async {
    final detectionObject = detection as JSObject;
    final detectionInfo =
        detectionObject.getProperty<JSObject>('detection'.toJS);
    final box = _boxFromJs(detectionInfo.getProperty<JSObject>('box'.toJS));
    final landmarks = detectionObject.getProperty<JSObject>('landmarks'.toJS);
    final expressions =
        detectionObject.getProperty<JSObject>('expressions'.toJS);

    if (_state.stage == LivenessStage.lookStraight &&
        _state.isValidFaceDetected &&
        !_state.hasStraightSnapshot) {
      if (_stabilityTracker.update(box)) {
        await _captureSnapshot();
        _setState(_state.copyWith(
          hasStraightSnapshot: true,
          stage: LivenessStageLogic.afterStraightSnapshot(options.singleAction),
        ));
        _stabilityTracker.reset();
      }
    } else if (_state.stage == LivenessStage.lookStraight) {
      _stabilityTracker.reset();
    }

    if (_state.stage == LivenessStage.blink) {
      final leftEye = _pointsFromMethod(landmarks, 'getLeftEye');
      final rightEye = _pointsFromMethod(landmarks, 'getRightEye');
      if (!LivenessMath.areBothEyesValid(leftEye, rightEye)) {
        _blinkFramesBelowThreshold = 0;
        _setState(_state.copyWith(bothEyesVisible: false));
      } else {
        _setState(_state.copyWith(bothEyesVisible: true));
        final ear = LivenessMath.averageEyeAspectRatio(leftEye, rightEye);
        _blinkFramesBelowThreshold =
            ear < _blinkThreshold ? _blinkFramesBelowThreshold + 1 : 0;

        if (!_state.blinkDetected &&
            _blinkFramesBelowThreshold >= _blinkFramesRequired) {
          _setState(_state.copyWith(
            blinkDetected: true,
            stage: LivenessStageLogic.afterBlink(options.singleAction),
          ));
          if (options.singleAction == SingleAction.blink) {
            await _ensureSnapshot();
            await _finishLiveness();
          }
        }
      }
    }

    if (_state.stage == LivenessStage.smile) {
      final isSmiling = _numberProperty(expressions, 'happy') > _smileThreshold;
      if (isSmiling) {
        _smileStartTime ??= DateTime.now();
        if (DateTime.now().difference(_smileStartTime!) >= _smileDwell) {
          _setState(_state.copyWith(
            smileDetected: true,
            stage: LivenessStage.completed,
          ));
          await _ensureSnapshot();
          await _finishLiveness();
        }
      } else {
        _smileStartTime = null;
      }
    }
  }

  Future<void> _captureSnapshot() async {
    final blob = await _canvasToBlob(_canvas, 'image/jpeg', 0.9);
    if (blob == null) {
      throw StateError('Unable to capture snapshot.');
    }

    if (_state.snapshotObjectUrl != null) {
      web.URL.revokeObjectURL(_state.snapshotObjectUrl!);
    }
    _snapshotBlob = blob;
    _setState(_state.copyWith(
      snapshotObjectUrl: web.URL.createObjectURL(blob),
    ));
  }

  Future<void> _ensureSnapshot() async {
    if (_snapshotBlob == null) {
      await _captureSnapshot();
      _setState(_state.copyWith(hasStraightSnapshot: true));
    }
  }

  Future<void> _finishLiveness() async {
    _stopFaceDetection();
    await _stopCamera();
    final snapshot = _snapshotBlob;
    if (snapshot == null) {
      onError('Liveness completed but no snapshot was captured.');
      _setState(_state.copyWith(stage: LivenessStage.idle));
      return;
    }

    final snapshotBytes = await _blobToBytes(snapshot);
    final video = _videoBlob;
    final videoBytes = video == null ? null : await _blobToBytes(video);
    _setState(_state.copyWith(
      imageCaptured: true,
      isCameraReady: false,
      stage: LivenessStage.idle,
    ));
    onCompleted(FaceLivenessResult(
      snapshot: snapshotBytes,
      snapshotMimeType: snapshot.type,
      video: videoBytes,
      videoMimeType: video?.type,
    ));
  }

  Future<void> _handleTimeout() async {
    _stopFaceDetection();
    await _stopCamera();
    _setState(_state.copyWith(stage: LivenessStage.idle, isCameraReady: false));
    onError('Liveness timed out. Please try again.');
  }

  Future<Uint8List> _blobToBytes(web.Blob blob) async {
    final buffer = await blob.arrayBuffer().toDart;
    return Uint8List.view(buffer.toDart);
  }

  List<FacePoint> _pointsFromMethod(Object target, String methodName) {
    final jsArray =
        (target as JSObject).callMethod<JSArray<JSObject>>(methodName.toJS);
    final length = jsArray.length;
    return [
      for (var i = 0; i < length; i++)
        _pointFromJs(jsArray.getProperty<JSObject>(i.toString().toJS)),
    ];
  }

  FacePoint _pointFromJs(Object value) {
    return FacePoint(_numberProperty(value, 'x'), _numberProperty(value, 'y'));
  }

  FaceBox _boxFromJs(Object value) {
    return FaceBox(
      x: _numberProperty(value, 'x'),
      y: _numberProperty(value, 'y'),
      width: _numberProperty(value, 'width'),
      height: _numberProperty(value, 'height'),
    );
  }

  double _numberProperty(Object target, String property) {
    return (target as JSObject).getProperty<JSNumber>(property.toJS).toDartDouble;
  }

  String _userMessageForError(Object error) {
    final message = error.toString();
    if (message.contains('face-api.js')) {
      return message;
    }
    if (message.contains('NotAllowedError') ||
        message.contains('Permission') ||
        message.contains('denied')) {
      return 'Camera access denied or unavailable.';
    }
    if (message.contains('model') || message.contains('loadFromUri')) {
      return 'Failed to load face detection models.';
    }
    return message;
  }

  void _setState(FaceLivenessState state) {
    if (_disposed) {
      return;
    }
    _state = state;
    onStateChanged(_state);
  }
}

Future<void> _waitForEvent(web.EventTarget target, String type) {
  final completer = Completer<void>();
  late JSFunction listener;
  listener = ((JSAny? _) {
    target.removeEventListener(type, listener);
    if (!completer.isCompleted) {
      completer.complete();
    }
  }).toJS;
  target.addEventListener(type, listener);
  return completer.future;
}

void _addEventListener(
  JSObject target,
  String type,
  void Function(JSAny? event) listener,
) {
  target.callMethod<JSAny?>(
    'addEventListener'.toJS,
    type.toJS,
    listener.toJS,
  );
}

Future<web.Blob?> _canvasToBlob(
  web.HTMLCanvasElement canvas,
  String type,
  double quality,
) {
  final completer = Completer<web.Blob?>();
  final callback = ((JSAny? blob) {
    if (!completer.isCompleted) {
      completer.complete(blob as web.Blob?);
    }
  }).toJS;
  (canvas as JSObject).callMethod<JSAny?>(
    'toBlob'.toJS,
    callback,
    type.toJS,
    quality.toJS,
  );
  return completer.future;
}

web.Blob _createBlob(List<web.Blob> chunks, String type) {
  final blobCtor = globalContext.getProperty<JSObject>('Blob'.toJS);
  return blobCtor.callAsConstructor<web.Blob>(
    chunks.toJS,
    {'type': type}.jsify() as JSObject,
  );
}

FaceLivenessController createFaceLivenessController({
  required FaceDetectionOptions options,
  required FaceLivenessStateChanged onStateChanged,
  required FaceLivenessError onError,
  required FaceLivenessCompleted onCompleted,
  required FaceDetectionStatusChanged onFaceDetectionStatusChanged,
}) {
  return WebFaceLivenessController(
    options: options,
    onStateChanged: onStateChanged,
    onError: onError,
    onCompleted: onCompleted,
    onFaceDetectionStatusChanged: onFaceDetectionStatusChanged,
  );
}
