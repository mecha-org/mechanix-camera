import 'dart:ui';

import 'package:camera/camera.dart';
import 'package:mechanix_camera/features/camera/model/camera_types.dart';
import 'package:mechanix_camera/features/camera/model/captured_media.dart';

abstract class CameraRepository {
  Future<CameraController> initialize();

  Future<String> capture();

  Future<void> dispose();

  CameraController? get controller;

  /// Saved photos and videos, newest first.
  Future<List<CapturedMedia>> getAllStoredMedia();

  Future<void> setFocusMode(FocusMode focusMode);

  Future<void> setFocusPoint(Offset point);

  Future<void> setExposureMode(ExposureMode exposureMode);

  Future<void> setExposurePoint(Offset point);

  Future<void> setExposureOffset(double offset);

  Future<void> setZoomLevel(double zoomLevel);

  /// The camera stream's aspect ratio.
  CameraAspectRatio get aspectRatio;

  /// Every change of [aspectRatio], including ones made for recording.
  Stream<CameraAspectRatio> get aspectRatioChanges;

  /// Restarts the camera stream at [aspectRatio]. Throws on failure (e.g.
  /// while recording).
  Future<void> setAspectRatio(CameraAspectRatio aspectRatio);

  /// The aspect ratios the camera can record video in. Empty if it can't
  /// record at all.
  Future<Set<CameraAspectRatio>> getVideoAspectRatios();

  /// Starts recording video (with audio when the device provides it) in the
  /// current aspect ratio, which must be one of [getVideoAspectRatios].
  Future<void> startVideoRecording();

  /// Stops recording and returns the saved video.
  Future<CapturedMedia> stopVideoRecording();
}
