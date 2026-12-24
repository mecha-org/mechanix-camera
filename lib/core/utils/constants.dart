import 'package:flutter/cupertino.dart';

class AppConstants {
  /// Free space the camera keeps, in KB: below it, photos and recordings
  /// are refused and a running recording stops. A recording uses about
  /// 1.5 MB a second, so this leaves room to finish the file.
  static const int minimumFreeStorageKb = 100 * 1024; // 100 MB
  static const Size focusSize = Size(240, 240);

  static const String aspectRatio = 'assets/icons/aspect_ratio.png';
  static const String close = 'assets/icons/close.png';
  static const String settings = 'assets/icons/settings.png';
  static const String storagePath = '/Pictures/Camera';
  static const String videoStoragePath = '/Videos/Camera';
  static const String thumbnailCachePath = '/mechanix-camera/thumbnails';
  static const String tempStoragePath = '/tmp/Camera';
}

abstract final class CameraFocusConstants {
  // Focus box
  static const double focusBoxSize = 120.0;

  // Brightness line
  static const double brightnessIconLeftMargin = 8.0;
  static const double brightnessIconSize = 20.0;
  static const double brightnessContainerWidth = brightnessIconSize + 8.0;
  static const double brightnessHalfLineHeight = 30.0;
  static const double brightnessLineWidth = 1.5;
  static const double brightnessLineIconGap = 4.0;

  static const double brightnessTotalWidth =
      brightnessIconLeftMargin + brightnessContainerWidth;

  static const double brightnessTotalHeight =
      brightnessHalfLineHeight * 2 +
      brightnessIconSize +
      brightnessLineIconGap * 2;

  static const double totalTravel = brightnessHalfLineHeight * 2;
}
