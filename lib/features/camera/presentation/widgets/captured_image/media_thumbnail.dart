import 'dart:io';

import 'package:flutter/material.dart';
import 'package:mechanix_camera/features/camera/model/captured_media.dart';

/// A small preview of a photo or video, decoded at [width] x [height]. Videos
/// get a play badge; a video without a thumbnail shows only the badge.
class MediaThumbnail extends StatelessWidget {
  const MediaThumbnail({
    super.key,
    required this.media,
    required this.width,
    required this.height,
  });

  final CapturedMedia media;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    final thumbnail = media.thumbnailPath;
    final pixelRatio = MediaQuery.devicePixelRatioOf(context);

    return SizedBox(
      width: width,
      height: height,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (thumbnail != null)
            Image(
              image: ResizeImage(
                FileImage(File(thumbnail)),
                width: (width * pixelRatio).round(),
                height: (height * pixelRatio).round(),
                policy: ResizeImagePolicy.fit,
              ),
              fit: BoxFit.cover,
            )
          else
            ColoredBox(color: Theme.of(context).colorScheme.surfaceContainer),
          if (media.isVideo)
            Center(
              child: Icon(
                Icons.play_arrow_rounded,
                size: width * 0.5,
                color: Colors.white,
                shadows: const [Shadow(blurRadius: 4)],
              ),
            ),
        ],
      ),
    );
  }
}
