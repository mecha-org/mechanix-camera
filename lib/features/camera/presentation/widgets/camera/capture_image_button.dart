import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:mechanix_camera/core/utils/app_routes.dart';
import 'package:mechanix_camera/core/utils/helpers.dart';
import 'package:mechanix_camera/features/camera/bloc/camera_bloc.dart';
import 'package:mechanix_camera/features/camera/bloc/camera_settings/camera_settings_bloc.dart';
import 'package:mechanix_camera/features/camera/presentation/widgets/captured_image/media_thumbnail.dart';

class CapturedImageButton extends StatelessWidget {
  const CapturedImageButton({super.key, this.enabled = true});

  /// Off while recording: opening the gallery would leave the camera.
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<CameraSettingsBloc, CameraSettingsState>(
      builder: (context, settingsState) {
        return Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: enabled
                ? () {
                    context.read<CameraBloc>().add(LastCaptureImageRequested());
                    Navigator.pushNamed(context, AppRoutes.capturedImageScreen);
                  }
                : null,
            customBorder: const CircleBorder(),
            child: AnimatedRotation(
              turns: getRotationTurns(settingsState.orientation),
              duration: const Duration(milliseconds: 300),
              child: Container(
                height: 48,
                width: 48,
                decoration: const BoxDecoration(shape: BoxShape.circle),
                child: BlocBuilder<CameraBloc, CameraState>(
                  builder: (context, state) {
                    final lastCaptured = switch (state) {
                      CameraReady(:final lastCaptured) ||
                      CameraRecording(:final lastCaptured) => lastCaptured,
                      _ => null,
                    };
                    return AnimatedSwitcher(
                      duration: const Duration(milliseconds: 350),
                      switchInCurve: Curves.easeOut,
                      switchOutCurve: Curves.easeIn,
                      transitionBuilder: (child, animation) {
                        return ScaleTransition(
                          scale: Tween<double>(begin: 0.0, end: 1.0).animate(
                            CurvedAnimation(
                              parent: animation,
                              curve: Curves.easeOutBack,
                            ),
                          ),
                          child: FadeTransition(
                            opacity: animation,
                            child: child,
                          ),
                        );
                      },
                      child: lastCaptured != null
                          ? Container(
                              width: 56,
                              height: 56,
                              decoration: const BoxDecoration(
                                shape: BoxShape.circle,
                              ),
                              clipBehavior: Clip.antiAlias,
                              child: MediaThumbnail(
                                key: ValueKey(lastCaptured.path),
                                media: lastCaptured,
                                width: 48,
                                height: 48,
                              ),
                            )
                          : Container(
                              key: const ValueKey('placeholder'),
                              decoration: BoxDecoration(
                                color: Theme.of(context).colorScheme.onSurface,
                                shape: BoxShape.circle,
                              ),
                            ),
                    );
                  },
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
