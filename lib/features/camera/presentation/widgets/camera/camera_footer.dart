import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:mechanix_camera/features/camera/bloc/camera_bloc.dart';
import 'package:mechanix_camera/features/camera/presentation/widgets/camera/capture_button.dart';
import 'package:mechanix_camera/features/camera/presentation/widgets/camera/capture_image_button.dart';
import 'package:mechanix_camera/features/camera/presentation/widgets/camera/recording_side_button.dart';
import 'package:mechanix_camera/features/camera/presentation/widgets/camera/settings_button.dart';

/// Thumbnail, capture button and settings. While the capture button is held
/// to record, the settings button becomes the lock target it slides onto;
/// once locked, a shutter for photos while recording.
class CameraFooter extends StatefulWidget {
  const CameraFooter({super.key});

  @override
  State<CameraFooter> createState() => _CameraFooterState();
}

class _CameraFooterState extends State<CameraFooter> {
  /// While the capture button is held to record: how far it has slid
  /// towards the lock, 0 to 1. Null otherwise.
  final ValueNotifier<double?> _hold = ValueNotifier(null);

  /// Width of the side buttons (thumbnail, settings).
  static const double _sideButtonSize = 48;

  @override
  void dispose() {
    _hold.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<CameraBloc, CameraState>(
      builder: (context, state) {
        final visible = switch (state) {
          CameraReady(isSettingsOpen: false) ||
          CameraCaptureInProgress() ||
          CameraRecording() => true,
          _ => false,
        };
        if (!visible) return const SizedBox.shrink();

        return LayoutBuilder(
          builder: (context, constraints) {
            // From the capture button's centre to the side button's centre.
            final lockDistance = constraints.maxWidth / 2 - _sideButtonSize / 2;

            return Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                CapturedImageButton(enabled: state is! CameraRecording),
                CaptureButton(lockDistance: lockDistance, hold: _hold),
                ValueListenableBuilder<double?>(
                  valueListenable: _hold,
                  builder: (context, hold, _) => switch (state) {
                    CameraRecording(isLocked: true) =>
                      const RecordingShutterButton(),
                    CameraRecording() => LockTarget(progress: hold ?? 0),
                    _ when hold != null => LockTarget(progress: hold),
                    _ => const SettingsButton(),
                  },
                ),
              ],
            );
          },
        );
      },
    );
  }
}
