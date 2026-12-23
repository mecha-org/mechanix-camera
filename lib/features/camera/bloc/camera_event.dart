part of 'camera_bloc.dart';

sealed class CameraEvent extends Equatable {
  const CameraEvent();

  @override
  List<Object> get props => [];
}

class CameraInitialized extends CameraEvent {
  const CameraInitialized();
}

class CameraDisposed extends CameraEvent {}

class CameraCaptureRequested extends CameraEvent {}

class LastCaptureImageRequested extends CameraEvent {}

class CloseImagePreview extends CameraEvent {}

class OpenCameraWithSettings extends CameraEvent {
  final CameraSettingsPanel settingsPanel;

  const OpenCameraWithSettings(this.settingsPanel);

  @override
  List<Object> get props => [settingsPanel];
}

class CloseCameraWithSettings extends CameraEvent {}

class GetAllStoredImages extends CameraEvent {
  final List<File> files;

  const GetAllStoredImages(this.files);

  @override
  List<Object> get props => [files];
}

class CameraCapturedImageSelected extends CameraEvent {
  final CapturedMedia media;

  const CameraCapturedImageSelected(this.media);

  @override
  List<Object> get props => [media];
}

/// Hold-to-record: the capture button was held long enough to record.
sealed class VideoRecordingEvent extends CameraEvent {
  const VideoRecordingEvent();
}

/// Starts recording, switching to an aspect ratio the camera can record in
/// first if needed.
class VideoRecordingStarted extends VideoRecordingEvent {
  const VideoRecordingStarted();
}

/// The user slid the held button onto the lock: keep recording after
/// release.
class VideoRecordingLocked extends VideoRecordingEvent {
  const VideoRecordingLocked();
}

/// Stops recording and restores the aspect ratio from before it.
class VideoRecordingStopped extends VideoRecordingEvent {
  const VideoRecordingStopped();
}
