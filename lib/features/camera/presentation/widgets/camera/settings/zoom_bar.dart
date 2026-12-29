import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:mechanix_camera/features/camera/bloc/camera_settings/camera_settings_bloc.dart';
import 'package:mechanix_camera/features/camera/model/camera_types.dart';
import 'package:mechanix_camera/l10n/app_localizations.dart';

import 'settings_option_bar.dart';

class ZoomBar extends StatelessWidget {
  const ZoomBar({super.key});

  static const _presets = [1, 2, 4, 8];

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    // Only the presets the camera can do.
    return BlocSelector<CameraSettingsBloc, CameraSettingsState, double>(
      selector: (state) => state.maxZoomLevel,
      builder: (context, maxZoomLevel) {
        return SettingsOptionBar(
          items: [
            for (final level in _presets)
              if (level <= maxZoomLevel)
                SettingsOptionItem(
                  label: l10n.zoomLevel(level),
                  onTap: () {
                    context.read<CameraSettingsBloc>().add(
                      SetZoomLevel(zoomLevel: level.toDouble()),
                    );
                  },
                ),
          ],
        );
      },
    );
  }
}
