import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'face_liveness_controller.dart';
import 'face_liveness_controller_factory.dart';
import 'models.dart';

class FaceLiveness extends StatefulWidget {
  const FaceLiveness({
    super.key,
    this.showDebug = false,
    this.options = const FaceDetectionOptions(),
    this.onFaceDetectionStatusChange,
    this.onError,
    this.onCompleted,
  });

  final bool showDebug;
  final FaceDetectionOptions options;
  final ValueChanged<bool>? onFaceDetectionStatusChange;
  final ValueChanged<String>? onError;
  final ValueChanged<FaceLivenessResult>? onCompleted;

  @override
  State<FaceLiveness> createState() => _FaceLivenessState();
}

class _FaceLivenessState extends State<FaceLiveness> {
  late FaceLivenessController _controller;
  FaceLivenessState _state = const FaceLivenessState();
  String? _lastError;

  @override
  void initState() {
    super.initState();
    _createController();
  }

  @override
  void didUpdateWidget(covariant FaceLiveness oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.options != widget.options) {
      _controller.dispose();
      _createController();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _createController() {
    _controller = createFaceLivenessController(
      options: widget.options,
      onStateChanged: (state) {
        if (mounted) {
          setState(() => _state = state);
        }
      },
      onError: (message) {
        widget.onError?.call(message);
        if (mounted) {
          setState(() => _lastError = message);
        }
      },
      onCompleted: (result) {
        widget.onCompleted?.call(result);
      },
      onFaceDetectionStatusChanged: (isValid) {
        widget.onFaceDetectionStatusChange?.call(isValid);
      },
    );
    _state = _controller.state;
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 400),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colorScheme.surface,
          border: Border.all(color: colorScheme.outlineVariant),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _CameraFrame(
                state: _state,
                viewType: _controller.viewType,
              ),
              const SizedBox(height: 16),
              Text(
                _instructionText(),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: 16),
              if (_lastError != null) ...[
                Text(
                  _lastError!,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: colorScheme.error),
                ),
                const SizedBox(height: 12),
              ],
              FilledButton.icon(
                onPressed: _state.isLoadingModel
                    ? null
                    : _state.stage == LivenessStage.idle
                        ? () {
                            setState(() => _lastError = null);
                            _controller.start();
                          }
                        : _controller.stop,
                icon: Icon(
                  _state.stage == LivenessStage.idle
                      ? Icons.photo_camera_front
                      : Icons.refresh,
                ),
                label: Text(
                  _state.stage == LivenessStage.idle
                      ? 'Start verification'
                      : 'Cancel',
                ),
              ),
              if (widget.showDebug) ...[
                const SizedBox(height: 16),
                _DebugPanel(state: _state),
              ],
            ],
          ),
        ),
      ),
    );
  }

  String _instructionText() {
    if (!_state.isCameraReady && _state.stage == LivenessStage.idle) {
      return 'Click "Start verification" to begin.';
    }

    final singleAction = widget.options.singleAction;
    switch (_state.stage) {
      case LivenessStage.lookStraight:
        if (!_state.isValidFaceDetected) {
          return 'Center your face in the oval and look straight at the camera.';
        }
        return 'Hold still while we capture your image...';
      case LivenessStage.blink:
        if (!_state.bothEyesVisible) {
          return 'Show both eyes clearly to continue.';
        }
        return singleAction == SingleAction.blink
            ? 'Blink once to finish verification.'
            : 'Blink your eyes naturally.';
      case LivenessStage.smile:
        return singleAction == SingleAction.smile
            ? 'Give us a big smile to finish verification.'
            : 'Almost done! Show us a genuine smile with teeth showing.';
      case LivenessStage.completed:
        return 'Processing your verification...';
      case LivenessStage.idle:
        return 'Follow the instructions on the screen.';
    }
  }
}

class _CameraFrame extends StatelessWidget {
  const _CameraFrame({
    required this.state,
    required this.viewType,
  });

  final FaceLivenessState state;
  final String? viewType;

  @override
  Widget build(BuildContext context) {
    final validColor = Colors.green.shade600;
    final invalidColor = Theme.of(context).colorScheme.error;
    final borderColor = state.isValidFaceDetected
        ? validColor
        : state.faceDetectionAttempted
            ? invalidColor
            : Colors.grey.shade600;

    return AspectRatio(
      aspectRatio: 1,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(color: Colors.grey.shade100),
            if (state.imageCaptured && state.snapshotObjectUrl != null)
              Image.network(
                state.snapshotObjectUrl!,
                fit: BoxFit.cover,
                gaplessPlayback: true,
              )
            else if (kIsWeb && viewType != null)
              HtmlElementView(viewType: viewType!)
            else
              const Center(child: Icon(Icons.videocam_off, size: 48)),
            Center(
              child: SizedBox(
                width: 210,
                height: 260,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    border: Border.all(color: borderColor, width: 3),
                    borderRadius: BorderRadius.circular(130),
                  ),
                ),
              ),
            ),
            if (state.isLoadingModel)
              const ColoredBox(
                color: Color(0x99000000),
                child: Center(child: CircularProgressIndicator()),
              ),
            if (state.isCameraReady && !state.imageCaptured)
              Align(
                alignment: Alignment.topCenter,
                child: Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: state.isValidFaceDetected
                          ? Colors.green.shade700
                          : Colors.black.withValues(alpha: 0.7),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      child: Text(
                        _statusText(),
                        style: const TextStyle(color: Colors.white),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  String _statusText() {
    if (!state.isCameraReady) {
      return 'Camera not ready';
    }
    if (!state.faceDetectionAttempted) {
      return 'Align your face in the frame';
    }
    if (state.stage == LivenessStage.blink) {
      if (!state.bothEyesVisible) {
        return 'Both eyes must be visible';
      }
      if (state.isValidFaceDetected) {
        return 'Ready - blink now';
      }
    }
    if (state.stage == LivenessStage.smile && state.isValidFaceDetected) {
      return 'Smile big - show those teeth!';
    }
    if (state.isValidFaceDetected) {
      return 'Face aligned';
    }
    return 'Center your face and look straight';
  }
}

class _DebugPanel extends StatelessWidget {
  const _DebugPanel({required this.state});

  final FaceLivenessState state;

  @override
  Widget build(BuildContext context) {
    final detection = state.lastDetectionResult;
    return Align(
      alignment: Alignment.centerLeft,
      child: DefaultTextStyle.merge(
        style: Theme.of(context).textTheme.bodySmall,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Model Loaded: ${state.isModelLoaded}'),
            Text('Camera Ready: ${state.isCameraReady}'),
            Text('Stage: ${state.stage.name}'),
            Text('Face Count: ${detection?.faceCount ?? 0}'),
            Text('Facing Forward: ${detection?.isFacingForward ?? false}'),
            Text(
              'Confidence: ${(detection?.confidence ?? 0).toStringAsFixed(2)}',
            ),
            Text('Blink Detected: ${state.blinkDetected}'),
            Text('Smile Detected: ${state.smileDetected}'),
          ],
        ),
      ),
    );
  }
}
