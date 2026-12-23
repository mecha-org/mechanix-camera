import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:mechanix_camera/core/utils/app_colors.dart';
import 'package:mechanix_camera/core/utils/constants.dart';
import 'package:mechanix_camera/core/widgets/images.dart';
import 'package:mechanix_camera/features/camera/bloc/camera_bloc.dart';
import 'package:mechanix_camera/features/camera/bloc/camera_settings/camera_settings_bloc.dart';
import 'package:mechanix_camera/features/camera/model/camera_types.dart';
import 'package:mechanix_camera/features/camera/presentation/widgets/camera/settings/selected_menu_bar.dart';

class SettingsBar extends StatelessWidget {
  const SettingsBar({super.key});

  static const _buttonStyle = ButtonStyle(
    fixedSize: WidgetStatePropertyAll(Size(48, 48)),
  );

  @override
  Widget build(BuildContext context) {
    return const Column(
      mainAxisSize: MainAxisSize.min,
      children: [SelectedMenuBar(), _BottomSettingsBar()],
    );
  }
}

class _BottomSettingsBar extends StatelessWidget {
  const _BottomSettingsBar();

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 60,
      width: double.infinity,
      color: AppColors.bottomBarColor,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          const _CloseButton(),
          Row(
            children: [
              const _AspectRatioButton(),
              // Only when the camera supports digital zoom.
              BlocSelector<CameraSettingsBloc, CameraSettingsState, bool>(
                selector: (state) => state.maxZoomLevel > state.minZoomLevel,
                builder: (context, canZoom) =>
                    canZoom ? const _ZoomButton() : const SizedBox.shrink(),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CloseButton extends StatelessWidget {
  const _CloseButton();

  @override
  Widget build(BuildContext context) {
    return IconButton(
      style: SettingsBar._buttonStyle,
      onPressed: () {
        context.read<CameraBloc>().add(CloseCameraWithSettings());
      },
      icon: const Images(image: AppConstants.close, size: Size(16, 16)),
    );
  }
}

class _AspectRatioButton extends StatelessWidget {
  const _AspectRatioButton();

  @override
  Widget build(BuildContext context) {
    return BlocSelector<CameraBloc, CameraState, CameraSettingsPanel>(
      selector: (state) {
        if (state is CameraReady) {
          return state.settingsPanel;
        }

        return CameraSettingsPanel.none;
      },
      builder: (context, settingsPanel) {
        final isOpen = settingsPanel == CameraSettingsPanel.aspectRatio;

        return IconButton(
          style: SettingsBar._buttonStyle,
          onPressed: () {
            context.read<CameraBloc>().add(
              OpenCameraWithSettings(
                isOpen
                    ? CameraSettingsPanel.none
                    : CameraSettingsPanel.aspectRatio,
              ),
            );
          },
          icon: const Images(
            image: AppConstants.aspectRatio,
            size: Size(23, 20),
          ),
        );
      },
    );
  }
}

class _ZoomButton extends StatelessWidget {
  const _ZoomButton();

  @override
  Widget build(BuildContext context) {
    return BlocSelector<CameraBloc, CameraState, CameraSettingsPanel>(
      selector: (state) {
        if (state is CameraReady) {
          return state.settingsPanel;
        }

        return CameraSettingsPanel.none;
      },
      builder: (context, settingsPanel) {
        final isOpen = settingsPanel == CameraSettingsPanel.zoom;

        return IconButton(
          style: SettingsBar._buttonStyle,
          onPressed: () {
            context.read<CameraBloc>().add(
              OpenCameraWithSettings(
                isOpen ? CameraSettingsPanel.none : CameraSettingsPanel.zoom,
              ),
            );
          },
          icon: const Icon(Icons.zoom_in),
        );
      },
    );
  }
}
