part of 'camera_bloc.dart';

sealed class CameraState extends Equatable {
  const CameraState();

  @override
  List<Object?> get props => [];
}

final class CameraInitial extends CameraState {}

final class CameraLoading extends CameraState {}

final class CameraReady extends CameraState {
  /// The newest photo or video, for the gallery button.
  final CapturedMedia? lastCaptured;
  final bool isSettingsOpen;
  final CameraSettingsPanel settingsPanel;

  const CameraReady({
    this.lastCaptured,
    this.isSettingsOpen = false,
    this.settingsPanel = CameraSettingsPanel.none,
  });

  CameraReady copyWith({
    CapturedMedia? lastCaptured,
    bool? isSettingsOpen,
    CameraSettingsPanel? settingsPanel,
  }) {
    return CameraReady(
      lastCaptured: lastCaptured ?? this.lastCaptured,
      isSettingsOpen: isSettingsOpen ?? this.isSettingsOpen,
      settingsPanel: settingsPanel ?? this.settingsPanel,
    );
  }

  @override
  List<Object?> get props => [lastCaptured, isSettingsOpen, settingsPanel];
}

final class CameraCaptureInProgress extends CameraState {}

/// Recording video. [lastCaptured] is the newest photo or video (photos can
/// be taken while recording).
final class CameraRecording extends CameraState {
  final DateTime startedAt;
  final bool isLocked;
  final CapturedMedia? lastCaptured;

  const CameraRecording({
    required this.startedAt,
    this.isLocked = false,
    this.lastCaptured,
  });

  CameraRecording copyWith({bool? isLocked, CapturedMedia? lastCaptured}) {
    return CameraRecording(
      startedAt: startedAt,
      isLocked: isLocked ?? this.isLocked,
      lastCaptured: lastCaptured ?? this.lastCaptured,
    );
  }

  @override
  List<Object?> get props => [startedAt, isLocked, lastCaptured];
}

final class CameraError extends CameraState {
  final String message;
  const CameraError(this.message);

  @override
  List<Object> get props => [message];
}

/// The gallery: [selected] is shown, [media] are all saved photos and
/// videos, newest first.
final class CapturedImagePreview extends CameraState {
  final CapturedMedia selected;
  final List<CapturedMedia> media;

  const CapturedImagePreview({required this.selected, required this.media});

  @override
  List<Object> get props => [selected, media];
}
