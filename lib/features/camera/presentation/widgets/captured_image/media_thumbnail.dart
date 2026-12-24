import 'dart:io';

import 'package:flutter/material.dart';
import 'package:mechanix_camera/features/camera/model/captured_media.dart';

/// A small preview of a photo or video, decoded at [width] x [height]. Videos
/// get a play badge; without a thumbnail (or if it can't be read) the tile is
/// plain.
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
    final placeholder = ColoredBox(
      color: Theme.of(context).colorScheme.surfaceContainer,
    );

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
              errorBuilder: (_, _, _) => placeholder,
            )
          else
            placeholder,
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
