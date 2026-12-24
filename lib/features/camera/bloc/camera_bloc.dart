import 'dart:async';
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

  /// Whether the app is shown. The camera stream runs only while it is, and
  /// the gallery is closed.
  bool _visible = true;

  /// How often a recording checks that storage isn't running out.
  final Duration _storageCheckInterval;
  Timer? _storageCheckTimer;

  CameraController get controller {
    final ctrl = _repository.controller;
    if (ctrl == null) {
      AppLogger.i('CameraController accessed before initialization.');
      throw StateError('CameraController accessed before initialization.');
    }
    return ctrl;
  }

  CameraBloc(
    this._repository, {
    Duration storageCheckInterval = const Duration(seconds: 5),
  }) : _storageCheckInterval = storageCheckInterval,
       super(CameraInitial()) {
    on<CameraInitialized>(_onCameraInitialized, transformer: droppable());
    on<CameraCaptureRequested>(
      _onCameraCaptureRequested,
      transformer: droppable(),
    );
    on<OpenCameraWithSettings>(
      _onOpenCameraWithSettings,
      transformer: droppable(),
    );
    on<CloseCameraWithSettings>(
      _onCloseCameraWithSettings,
      transformer: droppable(),
    );
    on<CameraCapturedImageSelected>(_onCapturedImageSelected);
    on<CameraNoticeShown>(_onNoticeShown);
    // In order: e.g. a stop queued behind a slow start (aspect ratio switch)
    // runs after it, and the gallery can't pause the stream mid-start.
    on<CameraSessionEvent>(_onSessionEvent, transformer: sequential());
  }

  Future<void> _onSessionEvent(
    CameraSessionEvent event,
    Emitter<CameraState> emit,
  ) async {
    switch (event) {
      case LastCaptureImageRequested():
        await _openGallery(emit);
      case CloseImagePreview():
        await _closeGallery(emit);
      case CameraVisibilityChanged(:final visible):
        await _onVisibilityChanged(visible, emit);
      case VideoRecordingStarted():
        await _startRecording(emit);
      case VideoRecordingLocked():
        if (state case final CameraRecording recording) {
          emit(recording.copyWith(isLocked: true));
        }
      case VideoRecordingStopped():
        await _stopRecording(emit);
      case _RecordingStorageChecked():
        await _checkRecordingStorage(emit);
      case CameraDisposed():
        await _dispose(emit);
    }
  }

  /// Runs the camera stream while the app is shown and the gallery closed,
  /// pauses it otherwise.
  Future<void> _updatePreview() async {
    if (_repository.controller == null) return;
    try {
      if (_visible && state is! CapturedImagePreview) {
        await _repository.resumePreview();
      } else {
        await _repository.pausePreview();
      }
    } catch (e) {
      AppLogger.e('Error pausing or resuming the camera preview: $e');
    }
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
      // The app may have been hidden while the camera started.
      await _updatePreview();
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
    final previous = switch (state) {
      CameraReady(:final lastCaptured) => lastCaptured,
      _ => null,
    };

    try {
      emit(CameraCaptureInProgress());

      final imagePath = await _repository.capture();

      emit(CameraReady(lastCaptured: CapturedMedia.photo(imagePath)));
    } on LowStorageException {
      emit(
        CameraReady(lastCaptured: previous, notice: CameraNotice.storageFull),
      );
    } on CameraException catch (e) {
      emit(CameraError(e.description ?? 'Capture failed'));
    } catch (e) {
      emit(CameraError('Unexpected error: $e'));
    }
  }

  Future<void> _openGallery(Emitter<CameraState> emit) async {
    try {
      if (state case CameraReady(lastCaptured: final last?)) {
        final media = await _repository.getAllStoredMedia();

        emit(CapturedImagePreview(selected: last, media: media));
        await _updatePreview();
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

  Future<void> _closeGallery(Emitter<CameraState> emit) async {
    if (state is CapturedImagePreview && _repository.controller != null) {
      emit(CameraReady(lastCaptured: (state as CapturedImagePreview).selected));
      await _updatePreview();
    }
  }

  Future<void> _onVisibilityChanged(
    bool visible,
    Emitter<CameraState> emit,
  ) async {
    _visible = visible;
    // The camera can't keep recording in the background: the stream pauses.
    if (!visible && state is CameraRecording) {
      await _stopRecording(emit);
    }
    await _updatePreview();
  }

  void _onNoticeShown(CameraNoticeShown event, Emitter<CameraState> emit) {
    // copyWith drops the notice.
    if (state case final CameraReady ready when ready.notice != null) {
      emit(ready.copyWith());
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
      _storageCheckTimer = Timer.periodic(
        _storageCheckInterval,
        (_) => add(const _RecordingStorageChecked()),
      );
    } on LowStorageException {
      AppLogger.e('Not starting video recording: storage is low');
      await _restoreAspectRatio();
      emit(
        CameraReady(
          lastCaptured: ready.lastCaptured,
          notice: CameraNotice.storageFull,
        ),
      );
    } catch (e) {
      AppLogger.e('Error starting video recording: $e');
      await _restoreAspectRatio();
    }
  }

  Future<void> _stopRecording(
    Emitter<CameraState> emit, {
    CameraNotice? notice,
  }) async {
    final recording = state;
    if (recording is! CameraRecording) return;

    _storageCheckTimer?.cancel();
    _storageCheckTimer = null;
    var lastCaptured = recording.lastCaptured;
    try {
      lastCaptured = await _repository.stopVideoRecording();
      AppLogger.i('Video saved: ${lastCaptured.path}');
    } catch (e) {
      AppLogger.e('Error stopping video recording: $e');
    }
    await _restoreAspectRatio();
    emit(CameraReady(lastCaptured: lastCaptured, notice: notice));
  }

  /// Stops (and saves) the recording when storage runs low, before the disk
  /// fills up.
  Future<void> _checkRecordingStorage(Emitter<CameraState> emit) async {
    if (state is! CameraRecording) return;
    try {
      if (!await _repository.isStorageLow()) return;
    } catch (e) {
      AppLogger.e('Error checking storage while recording: $e');
      return;
    }
    AppLogger.e('Storage is running low: stopping the recording');
    await _stopRecording(
      emit,
      notice: CameraNotice.recordingStoppedStorageFull,
    );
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

  Future<void> _dispose(Emitter<CameraState> emit) async {
    if (state is CameraRecording) {
      await _stopRecording(emit);
    }
    await _repository.dispose();
    emit(CameraInitial());
  }

  @override
  Future<void> close() async {
    _storageCheckTimer?.cancel();
    // Safe after CameraDisposed: the repository releases the camera once.
    await _repository.dispose();
    return super.close();
  }
}
