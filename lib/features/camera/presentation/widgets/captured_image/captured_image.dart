import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:mechanix_camera/core/utils/app_colors.dart';
import 'package:mechanix_camera/features/camera/bloc/camera_bloc.dart';
import 'package:mechanix_camera/features/camera/model/captured_media.dart';
import 'package:mechanix_camera/features/camera/presentation/widgets/captured_image/media_thumbnail.dart';
import 'package:mechanix_camera/features/camera/presentation/widgets/captured_image/video_playback.dart';

/// The gallery: the selected photo or video, and a strip of all of them.
class CapturedImage extends StatelessWidget {
  const CapturedImage({super.key});

  static const double _stripHeight = 70;
  static const double _stripMargin = 12;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<CameraBloc, CameraState>(
      builder: (context, state) {
        return switch (state) {
          CapturedImagePreview(:final selected, :final media) => Stack(
            children: [
              Positioned.fill(
                child: selected.isVideo
                    ? VideoPlayback(
                        key: ValueKey(selected.path),
                        path: selected.path,
                        bottomInset: _stripHeight + _stripMargin * 2,
                      )
                    : Center(
                        child: Image.file(
                          File(selected.path),
                          fit: BoxFit.cover,
                          // Decoded at the screen's physical width: the
                          // logical width would be upscaled by the pixel
                          // ratio and blur the photo.
                          cacheWidth:
                              (MediaQuery.sizeOf(context).width *
                                      MediaQuery.devicePixelRatioOf(context))
                                  .round(),
                        ),
                      ),
              ),
              Align(
                alignment: Alignment.bottomCenter,
                child: media.isEmpty
                    ? const SizedBox.shrink()
                    : RepaintBoundary(
                        child: Container(
                          height: _stripHeight,
                          width: 620,
                          margin: const EdgeInsets.symmetric(
                            vertical: _stripMargin,
                          ),
                          child: ListView.builder(
                            scrollDirection: Axis.horizontal,
                            physics: const AlwaysScrollableScrollPhysics(),
                            itemCount: media.length,
                            itemBuilder: (context, index) => _MediaTile(
                              media: media[index],
                              isSelected: media[index] == selected,
                            ),
                          ),
                        ),
                      ),
              ),
            ],
          ),
          _ => const SizedBox.shrink(),
        };
      },
    );
  }
}

class _MediaTile extends StatelessWidget {
  const _MediaTile({required this.media, required this.isSelected});

  final CapturedMedia media;
  final bool isSelected;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () {
        context.read<CameraBloc>().add(CameraCapturedImageSelected(media));
      },
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 5),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          border: isSelected
              ? Border.all(color: AppColors.selectionBorderColor, width: 2)
              : null,
        ),
        child: MediaThumbnail(media: media, width: 50, height: 70),
      ),
    );
  }
}
