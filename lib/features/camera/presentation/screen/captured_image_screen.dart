import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:mechanix_camera/features/camera/bloc/camera_bloc.dart';
import 'package:mechanix_camera/features/camera/presentation/widgets/captured_image/bottom_bar.dart';
import 'package:mechanix_camera/features/camera/presentation/widgets/captured_image/captured_image.dart';

class CapturedImageScreen extends StatelessWidget {
  const CapturedImageScreen({super.key});

  @override
  Widget build(BuildContext context) {
    // However the gallery is left, the camera stream resumes.
    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) context.read<CameraBloc>().add(CloseImagePreview());
      },
      child: Scaffold(
        body: const CapturedImage(),
        backgroundColor: Theme.of(context).colorScheme.surface,
        bottomNavigationBar: const BottomBar(),
      ),
    );
  }
}
