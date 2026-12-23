import 'dart:io';

import 'package:bloc/bloc.dart';
import 'package:bloc_concurrency/bloc_concurrency.dart';
import 'package:camera/camera.dart';
import 'package:equatable/equatable.dart';
import 'package:mechanix_camera/core/utils/app_logger.dart';
import 'package:mechanix_camera/features/camera/data/camera_repository.dart';
import 'package:mechanix_camera/features/camera/model/camera_types.dart';
import 'package:mechanix_camera/features/camera/model/captured_media.dart';

part 'camera_event.dart';
part 'camera_state.dart';

class CameraBloc extends Bloc<CameraEvent, CameraState> {
  final CameraRepository _repository;

  /// The aspect ratio to go back to after recording, when recording needed
  /// another one.
  CameraAspectRatio? _aspectRatioBeforeRecording;

  CameraController get controller {
    final ctrl = _repository.controller;
    if (ctrl == null) {
      AppLogger.i('CameraController accessed before initialization.');
      throw StateError('CameraController accessed before initialization.');
    }
    return ctrl;
  }

  CameraBloc(this._repository) : super(CameraInitial()) {
    on<CameraInitialized>(_onCameraInitialized, transformer: droppable());
    on<CameraCaptureRequested>(
      _onCameraCaptureRequested,
      transformer: droppable(),
    );
    on<LastCaptureImageRequested>(
      _onLastCaptureImage,
      transformer: droppable(),
    );
    on<CloseImagePreview>(_onCloseImagePreview, transformer: droppable());
    on<OpenCameraWithSettings>(
      _onOpenCameraWithSettings,
      transformer: droppable(),
    );
    on<CloseCameraWithSettings>(
      _onCloseCameraWithSettings,
      transformer: droppable(),
    );
    on<CameraCapturedImageSelected>(_onCapturedImageSelected);
    // In order: a stop queued behind a slow start (aspect ratio switch) runs
    // after it.
    on<VideoRecordingEvent>(_onVideoRecordingEvent, transformer: sequential());
    on<CameraDisposed>(_onCameraDisposed);
  }

  Future<void> _onCameraInitialized(
    CameraInitialized event,
    Emitter<CameraState> emit,
  ) async {
    emit(CameraLoading());

    try {
      await _repository.initialize();

      if (_repository.controller == null) {
        emit(
          const CameraError('Something went wrong. Please restart the app.'),
        );
        return;
      }

      await _repository.setFocusMode(FocusMode.auto);
      await _repository.setExposureMode(ExposureMode.auto);

      emit(const CameraReady());
    } on CameraException catch (e) {
      switch (e.code) {
        case 'CameraAccessDenied':
          emit(
            const CameraError('Camera access denied. Please grant permission.'),
          );
          break;
        default:
          emit(CameraError('Camera error: ${e.description}'));
      }
    } catch (e) {
      emit(CameraError('Unexpected error: $e'));
    }
  }

  Future<void> _onCameraCaptureRequested(
    CameraCaptureRequested event,
    Emitter<CameraState> emit,
  ) async {
    // A photo while recording: the recording carries on.
    if (state is CameraRecording) {
      try {
        final imagePath = await _repository.capture();
        if (state case final CameraRecording recording) {
          emit(
            recording.copyWith(lastCaptured: CapturedMedia.photo(imagePath)),
          );
        }
      } catch (e) {
        AppLogger.e('Error capturing image while recording: $e');
      }
      return;
    }

    if (state is! CameraReady && _repository.controller == null) return;

    try {
      emit(CameraCaptureInProgress());

      final imagePath = await _repository.capture();

      emit(CameraReady(lastCaptured: CapturedMedia.photo(imagePath)));
    } on CameraException catch (e) {
      emit(CameraError(e.description ?? 'Capture failed'));
    } catch (e) {
      emit(CameraError('Unexpected error: $e'));
    }
  }

  Future<void> _onLastCaptureImage(
    LastCaptureImageRequested event,
    Emitter<CameraState> emit,
  ) async {
    try {
      if (state case CameraReady(lastCaptured: final last?)) {
        final media = await _repository.getAllStoredMedia();

        emit(CapturedImagePreview(selected: last, media: media));
      }
    } catch (e) {
      emit(CameraError('Unexpected error: $e'));
    }
  }

  void _onCapturedImageSelected(
    CameraCapturedImageSelected event,
    Emitter<CameraState> emit,
  ) {
    if (state is CapturedImagePreview) {
      emit(
        CapturedImagePreview(
          selected: event.media,
          media: (state as CapturedImagePreview).media,
        ),
      );
    }
  }

  void _onCloseImagePreview(
    CloseImagePreview event,
    Emitter<CameraState> emit,
  ) {
    if (state is CapturedImagePreview && _repository.controller != null) {
      emit(CameraReady(lastCaptured: (state as CapturedImagePreview).selected));
    }
  }

  void _onOpenCameraWithSettings(
    OpenCameraWithSettings event,
    Emitter<CameraState> emit,
  ) {
    if (state is CameraReady) {
      emit(
        (state as CameraReady).copyWith(
          isSettingsOpen: true,
          settingsPanel: event.settingsPanel,
        ),
      );
    }
  }

  void _onCloseCameraWithSettings(
    CloseCameraWithSettings event,
    Emitter<CameraState> emit,
  ) {
    if (state is CameraReady) {
      emit(
        (state as CameraReady).copyWith(
          isSettingsOpen: false,
          settingsPanel: CameraSettingsPanel.none,
        ),
      );
    }
  }

  Future<void> _onVideoRecordingEvent(
    VideoRecordingEvent event,
    Emitter<CameraState> emit,
  ) async {
    switch (event) {
      case VideoRecordingStarted():
        await _startRecording(emit);
      case VideoRecordingLocked():
        if (state case final CameraRecording recording) {
          emit(recording.copyWith(isLocked: true));
        }
      case VideoRecordingStopped():
        await _stopRecording(emit);
    }
  }

  Future<void> _startRecording(Emitter<CameraState> emit) async {
    final ready = state;
    if (ready is! CameraReady) return;

    try {
      final recordable = await _repository.getVideoAspectRatios();
      if (recordable.isEmpty) {
        AppLogger.e('This camera cannot record video');
        return;
      }

      final current = _repository.aspectRatio;
      if (!recordable.contains(current)) {
        _aspectRatioBeforeRecording = current;
        await _repository.setAspectRatio(
          recordable.contains(CameraAspectRatio.ratio4x3)
              ? CameraAspectRatio.ratio4x3
              : recordable.first,
        );
      }

      await _repository.startVideoRecording();
      emit(
        CameraRecording(
          startedAt: DateTime.now(),
          lastCaptured: ready.lastCaptured,
        ),
      );
    } catch (e) {
      AppLogger.e('Error starting video recording: $e');
      await _restoreAspectRatio();
    }
  }

  Future<void> _stopRecording(Emitter<CameraState> emit) async {
    final recording = state;
    if (recording is! CameraRecording) return;

    var lastCaptured = recording.lastCaptured;
    try {
      lastCaptured = await _repository.stopVideoRecording();
      AppLogger.i('Video saved: ${lastCaptured.path}');
    } catch (e) {
      AppLogger.e('Error stopping video recording: $e');
    }
    await _restoreAspectRatio();
    emit(CameraReady(lastCaptured: lastCaptured));
  }

  Future<void> _restoreAspectRatio() async {
    final previous = _aspectRatioBeforeRecording;
    _aspectRatioBeforeRecording = null;
    if (previous == null) return;
    try {
      await _repository.setAspectRatio(previous);
    } catch (e) {
      AppLogger.e('Error restoring aspect ratio: $e');
    }
  }

  Future<void> _onCameraDisposed(
    CameraDisposed event,
    Emitter<CameraState> emit,
  ) async {
    if (state is CameraRecording) {
      await _stopRecording(emit);
    }
    await _repository.dispose();
    emit(CameraInitial());
  }

  @override
  Future<void> close() async {
    await _repository.dispose();
    return super.close();
  }
}
