part of 'camera_bloc.dart';

sealed class CameraEvent extends Equatable {
  const CameraEvent();

  @override
  List<Object> get props => [];
}

class CameraInitialized extends CameraEvent {
  const CameraInitialized();
}

/// Events that start or stop the camera stream or a recording. They are
/// handled one at a time, in order, so a pause can't run in the middle of a
/// recording start, for example.
sealed class CameraSessionEvent extends CameraEvent {
  const CameraSessionEvent();
}

/// Stops any recording and releases the camera.
class CameraDisposed extends CameraSessionEvent {}

class CameraCaptureRequested extends CameraEvent {}

/// Opens the gallery; the camera stream pauses while it is open.
class LastCaptureImageRequested extends CameraSessionEvent {}

/// Closes the gallery; the camera stream resumes.
class CloseImagePreview extends CameraSessionEvent {}

/// The app was shown or hidden. While hidden, any recording stops and the
/// camera stream pauses.
class CameraVisibilityChanged extends CameraSessionEvent {
  final bool visible;

  const CameraVisibilityChanged({required this.visible});

  @override
  List<Object> get props => [visible];
}

class OpenCameraWithSettings extends CameraEvent {
  final CameraSettingsPanel settingsPanel;

  const OpenCameraWithSettings(this.settingsPanel);

  @override
  List<Object> get props => [settingsPanel];
}

class CloseCameraWithSettings extends CameraEvent {}

/// The user was shown [CameraReady.notice]: clear it, so the same notice
/// shows again next time (an identical state would not be emitted).
class CameraNoticeShown extends CameraEvent {
  const CameraNoticeShown();
}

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

/// While recording: time to check that storage isn't running out.
class _RecordingStorageChecked extends CameraSessionEvent {
  const _RecordingStorageChecked();
}

/// Hold-to-record: the capture button was held long enough to record.
sealed class VideoRecordingEvent extends CameraSessionEvent {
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
