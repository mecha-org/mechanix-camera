import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:mechanix_camera/features/camera/bloc/camera_bloc.dart';
import 'package:mechanix_camera/features/camera/presentation/widgets/camera/camera_footer.dart';
import 'package:mechanix_camera/features/camera/presentation/widgets/camera/camera_preview.dart';
import 'package:mechanix_camera/features/camera/presentation/widgets/camera/settings_bar.dart';
import 'package:mechanix_camera/features/camera/presentation/widgets/camera/recording_timer.dart';
import 'package:mechanix_camera/l10n/app_localizations.dart';

class CameraScreen extends StatefulWidget {
  const CameraScreen({super.key});

  @override
  State<CameraScreen> createState() => _CameraScreenState();
}

class _CameraScreenState extends State<CameraScreen> {
  /// Pauses the camera while the app is hidden.
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    final bloc = context.read<CameraBloc>();
    _lifecycle = AppLifecycleListener(
      onHide: () => bloc.add(const CameraVisibilityChanged(visible: false)),
      onShow: () => bloc.add(const CameraVisibilityChanged(visible: true)),
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  void _showNotice(CameraNotice notice) {
    final l10n = AppLocalizations.of(context)!;
    final message = switch (notice) {
      CameraNotice.storageFull => l10n.storageFull,
      CameraNotice.recordingStoppedStorageFull =>
        l10n.recordingStoppedStorageFull,
    };
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
      );
  }

  @override
  Widget build(BuildContext context) => BlocListener<CameraBloc, CameraState>(
    listenWhen: (previous, current) =>
        current is CameraReady && current.notice != null && previous != current,
    listener: (context, state) {
      _showNotice((state as CameraReady).notice!);
      context.read<CameraBloc>().add(const CameraNoticeShown());
    },
    child: _buildScreen(context),
  );

  Widget _buildScreen(BuildContext context) => Scaffold(
    body: Stack(
      children: [
        const Positioned.fill(child: CameraPreviewWidget()),
        const Align(
          alignment: Alignment.topCenter,
          child: SafeArea(
            child: Padding(
              padding: EdgeInsets.only(top: 16),
              child: RecordingTimer(),
            ),
          ),
        ),
        const Align(
          alignment: Alignment.bottomCenter,
          child: Padding(
            padding: EdgeInsets.only(bottom: 20, left: 10, right: 10),
            child: CameraFooter(),
          ),
        ),
        Align(
          alignment: Alignment.bottomCenter,
          child: ColoredBox(
            color: Theme.of(context).colorScheme.primaryContainer,
            child: BlocBuilder<CameraBloc, CameraState>(
              builder: (context, state) => switch (state) {
                CameraReady(isSettingsOpen: false) => const SizedBox.shrink(),
                CameraReady(isSettingsOpen: true) => const SettingsBar(),
                _ => const SizedBox.shrink(),
              },
            ),
          ),
        ),
      ],
    ),
  );
}
