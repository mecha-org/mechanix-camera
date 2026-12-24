import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:mechanix_camera/features/camera/bloc/camera_settings/camera_settings_bloc.dart';
import 'package:mechanix_camera/features/camera/model/camera_types.dart';
import 'package:mechanix_camera/l10n/app_localizations.dart';

import 'settings_option_bar.dart';

class AspectRatioBar extends StatelessWidget {
  const AspectRatioBar({super.key});

  String _label(AppLocalizations l10n, CameraAspectRatio aspectRatio) {
    switch (aspectRatio) {
      case CameraAspectRatio.ratio8x9:
        return l10n.aspectRatio89;
      case CameraAspectRatio.ratioFull:
        return l10n.aspectRatioFull;
      case CameraAspectRatio.ratio4x3:
        return l10n.aspectRatio43;
      case CameraAspectRatio.ratio16x9:
        return l10n.aspectRatio169;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return SettingsOptionBar(
      items: [
        for (final aspectRatio in CameraAspectRatio.values)
          SettingsOptionItem(
            label: _label(l10n, aspectRatio),
            onTap: () {
              context.read<CameraSettingsBloc>().add(
                SetAspectRatio(aspectRatio: aspectRatio),
              );
            },
          ),
      ],
    );
  }
}
