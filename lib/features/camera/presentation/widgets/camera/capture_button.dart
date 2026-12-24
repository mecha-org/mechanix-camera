import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:mechanix_camera/core/utils/app_colors.dart';
import 'package:mechanix_camera/features/camera/bloc/camera_bloc.dart';

/// Tap: take a photo. Hold: record video until released, or slide right onto
/// the lock to keep recording; then tap to stop.
class CaptureButton extends StatefulWidget {
  const CaptureButton({
    super.key,
    required this.lockDistance,
    required this.hold,
  });

  /// How far the held button slides to reach the lock.
  final double lockDistance;

  /// While held to record: the slide towards the lock, 0 to 1; null
  /// otherwise. Shared with the lock target.
  final ValueNotifier<double?> hold;

  @override
  State<CaptureButton> createState() => _CaptureButtonState();
}

class _CaptureButtonState extends State<CaptureButton> {
  /// How long a press lasts before it records instead of taking a photo.
  static const _holdToRecord = Duration(milliseconds: 300);

  /// Fraction of the way to the lock at which recording locks.
  static const _lockAt = 0.85;

  static const double _size = 80;
  static const double _innerSize = 60;
  static const double _stopSize = 28;

  CameraBloc get _bloc => context.read<CameraBloc>();

  bool get _holding => widget.hold.value != null;

  void _onTap() {
    switch (_bloc.state) {
      case CameraReady():
        _bloc.add(CameraCaptureRequested());
      case CameraRecording(isLocked: true):
        _bloc.add(const VideoRecordingStopped());
      default:
        break;
    }
  }

  void _onHoldStart(LongPressStartDetails details) {
    if (_bloc.state is! CameraReady) return;
    widget.hold.value = 0;
    _bloc.add(const VideoRecordingStarted());
  }

  void _onHoldMove(LongPressMoveUpdateDetails details) {
    if (!_holding || widget.lockDistance <= 0) return;
    final progress = (details.localOffsetFromOrigin.dx / widget.lockDistance)
        .clamp(0.0, 1.0);
    if (progress >= _lockAt) {
      widget.hold.value = null;
      _bloc.add(const VideoRecordingLocked());
    } else {
      widget.hold.value = progress;
    }
  }

  void _onHoldEnd() {
    // Not holding any more: locked, or the press never started recording.
    if (!_holding) return;
    widget.hold.value = null;
    _bloc.add(const VideoRecordingStopped());
  }

  @override
  void dispose() {
    if (_holding) {
      _bloc.add(const VideoRecordingStopped());
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return RawGestureDetector(
      behavior: HitTestBehavior.opaque,
      gestures: {
        TapGestureRecognizer:
            GestureRecognizerFactoryWithHandlers<TapGestureRecognizer>(
              () => TapGestureRecognizer(debugOwner: this),
              (recognizer) => recognizer.onTap = _onTap,
            ),
        LongPressGestureRecognizer:
            GestureRecognizerFactoryWithHandlers<LongPressGestureRecognizer>(
              () => LongPressGestureRecognizer(
                duration: _holdToRecord,
                debugOwner: this,
              ),
              (recognizer) => recognizer
                ..onLongPressStart = _onHoldStart
                ..onLongPressMoveUpdate = _onHoldMove
                ..onLongPressEnd = ((_) => _onHoldEnd())
                ..onLongPressCancel = _onHoldEnd,
            ),
      },
      child: BlocBuilder<CameraBloc, CameraState>(
        buildWhen: (previous, current) =>
            previous.runtimeType != current.runtimeType ||
            current is CameraRecording,
        builder: (context, state) {
          return ValueListenableBuilder<double?>(
            valueListenable: widget.hold,
            builder: (context, hold, _) {
              // Red only once the camera records: the start can take a
              // moment (an aspect ratio switch) or fail.
              final recording = state is CameraRecording;
              final locked = recording && state.isLocked;
              final innerSize = locked ? _stopSize : _innerSize;

              return Container(
                height: _size,
                width: _size,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: colors.surfaceContainerHighest,
                  shape: BoxShape.circle,
                ),
                child: Transform.translate(
                  // The held button follows the finger towards the lock.
                  offset: Offset((hold ?? 0) * widget.lockDistance, 0),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    curve: Curves.easeOut,
                    height: innerSize,
                    width: innerSize,
                    decoration: BoxDecoration(
                      color: recording
                          ? AppColors.recordingColor
                          : colors.onSurface,
                      borderRadius: BorderRadius.circular(
                        locked ? 6 : innerSize / 2,
                      ),
                    ),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
