import 'package:flutter/services.dart';

enum CameraSettingsPanel { aspectRatio, none, zoom }

enum ExposureControlPosition { start, end }

/// Aspect ratios the camera offers, as width:height on screen. 8:9 is about
/// the panel's own shape; full is the sensor's own shape (3:4), so its photo
/// is the whole picture; 4:3 and 16:9 are landscape bands.
enum CameraAspectRatio {
  ratio8x9('8:9', 8 / 9),
  ratioFull('3:4', 3 / 4),
  ratio4x3('4:3', 4 / 3),
  ratio16x9('16:9', 16 / 9);

  const CameraAspectRatio(this.id, this.value);

  /// Name the camera plugin knows this ratio by.
  final String id;

  /// Width divided by height.
  final double value;
}

class SettingsOptionItem {
  final String label;
  final VoidCallback onTap;

  const SettingsOptionItem({required this.label, required this.onTap});
}
