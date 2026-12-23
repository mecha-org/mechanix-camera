import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:mechanix_camera/features/camera/bloc/camera_bloc.dart';

const double _buttonSize = 48;

/// Where the held capture button slides to lock recording. Fills in as the
/// button gets closer ([progress], 0 to 1).
class LockTarget extends StatelessWidget {
  const LockTarget({super.key, required this.progress});

  final double progress;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Container(
      height: _buttonSize,
      width: _buttonSize,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: Color.lerp(
          colors.surfaceContainerHighest,
          colors.onSurface,
          progress,
        ),
        shape: BoxShape.circle,
      ),
      child: Icon(
        Icons.lock_outline,
        size: 22,
        color: Color.lerp(colors.onSurface, colors.surface, progress),
      ),
    );
  }
}

/// Takes a photo while recording (shown once recording is locked).
class RecordingShutterButton extends StatelessWidget {
  const RecordingShutterButton({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: () => context.read<CameraBloc>().add(CameraCaptureRequested()),
        child: Container(
          height: _buttonSize,
          width: _buttonSize,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: colors.surfaceContainerHighest,
            shape: BoxShape.circle,
          ),
          child: Container(
            height: 34,
            width: 34,
            decoration: BoxDecoration(
              color: colors.onSurface,
              shape: BoxShape.circle,
            ),
          ),
        ),
      ),
    );
  }
}
