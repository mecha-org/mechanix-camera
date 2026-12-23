import 'dart:async';
import 'dart:io';
import 'dart:ui';

import 'package:camera/camera.dart';
import 'package:camera_elinux/camera_elinux.dart';
import 'package:mechanix_camera/core/utils/app_logger.dart';
import 'package:mechanix_camera/core/utils/constants.dart';
import 'package:mechanix_camera/features/camera/model/camera_types.dart';
import 'package:mechanix_camera/features/camera/model/captured_media.dart';

import 'camera_repository.dart';

class CameraRepositoryImpl implements CameraRepository {
  CameraController? _controller;

  // The camera starts every session at its default aspect ratio.
  static const _defaultAspectRatio = CameraAspectRatio.ratio8x9;

  CameraAspectRatio _aspectRatio = _defaultAspectRatio;
  final _aspectRatioChanges = StreamController<CameraAspectRatio>.broadcast();
  Set<CameraAspectRatio>? _videoAspectRatios;

  @override
  CameraAspectRatio get aspectRatio => _aspectRatio;

  @override
  Stream<CameraAspectRatio> get aspectRatioChanges =>
      _aspectRatioChanges.stream;

  void _updateAspectRatio(CameraAspectRatio aspectRatio) {
    if (aspectRatio == _aspectRatio) return;
    _aspectRatio = aspectRatio;
    _aspectRatioChanges.add(aspectRatio);
  }

  @override
  CameraController? get controller => _controller;

  @override
  Future<CameraController> initialize() async {
    final cameras = await availableCameras();

    if (cameras.isEmpty) {
      throw Exception('No cameras found on this device.');
    }

    _controller = CameraController(
      cameras[0],
      ResolutionPreset.max,
      imageFormatGroup: ImageFormatGroup.jpeg,
    );

    await _controller!.initialize();
    _videoAspectRatios = null;
    _updateAspectRatio(_defaultAspectRatio);
    AppLogger.i('Camera controller initialized');
    return _controller!;
  }

  @override
  Future<String> capture() async {
    try {
      isCameraControllerInitialized();

      await checkStorage();

      final defaultImagePath = getDefaultStoragePath(AppConstants.storagePath);

      final savePath =
          '$defaultImagePath/${DateTime.now().millisecondsSinceEpoch}.jpg';

      if (!await Directory(defaultImagePath).exists()) {
        await Directory(defaultImagePath).create(recursive: true);
      }

      final file = await _controller!.takePicture();

      await file.saveTo(savePath);

      final tempFile = File(file.path);

      if (await tempFile.exists()) {
        await tempFile.delete();
      }

      return savePath;
    } catch (e) {
      AppLogger.i('Error capturing image: $e');
      rethrow;
    }
  }

  @override
  Future<void> setFocusMode(FocusMode focusMode) async {
    try {
      isCameraControllerInitialized();
      await _controller!.setFocusMode(focusMode);
    } catch (e) {
      AppLogger.e('Error setting focus mode: $e');
    }
  }

  @override
  Future<void> setFocusPoint(Offset point) async {
    try {
      isCameraControllerInitialized();
      await _controller!.setFocusPoint(point);
    } catch (e) {
      AppLogger.e('Error setting focus point: $e');
    }
  }

  @override
  Future<void> setExposureMode(ExposureMode exposureMode) async {
    try {
      isCameraControllerInitialized();
      await _controller!.setExposureMode(exposureMode);
    } catch (e) {
      AppLogger.e('Error setting exposure mode: $e');
    }
  }

  @override
  Future<void> setExposurePoint(Offset point) async {
    try {
      isCameraControllerInitialized();
      await _controller!.setExposurePoint(point);
    } catch (e) {
      AppLogger.e('Error setting exposure point: $e');
    }
  }

  @override
  Future<void> setExposureOffset(double offset) async {
    try {
      isCameraControllerInitialized();
      await _controller!.setExposureOffset(offset);
    } catch (e) {
      AppLogger.e('Error setting exposure offset: $e');
    }
  }

  @override
  Future<void> setZoomLevel(double zoomLevel) async {
    try {
      isCameraControllerInitialized();
      await _controller!.setZoomLevel(zoomLevel);
    } catch (e) {
      AppLogger.e('Error setting zoom level: $e');
    }
  }

  @override
  Future<void> setAspectRatio(CameraAspectRatio aspectRatio) async {
    isCameraControllerInitialized();
    await ELinuxCamera.setAspectRatio(_controller!.cameraId, aspectRatio.id);
    _updateAspectRatio(aspectRatio);
  }

  @override
  Future<Set<CameraAspectRatio>> getVideoAspectRatios() async {
    isCameraControllerInitialized();
    if (_videoAspectRatios case final known?) return known;
    final ids = await ELinuxCamera.getVideoAspectRatios(_controller!.cameraId);
    final ratios = {
      for (final ratio in CameraAspectRatio.values)
        if (ids.contains(ratio.id)) ratio,
    };
    _videoAspectRatios = ratios;
    return ratios;
  }

  @override
  Future<void> startVideoRecording() async {
    isCameraControllerInitialized();
    await checkStorage();
    await _controller!.startVideoRecording();
  }

  @override
  Future<CapturedMedia> stopVideoRecording() async {
    isCameraControllerInitialized();
    final file = await _controller!.stopVideoRecording();

    final directory = getDefaultStoragePath(AppConstants.videoStoragePath);
    await Directory(directory).create(recursive: true);
    final savePath = '$directory/${DateTime.now().millisecondsSinceEpoch}.mp4';
    await _move(file.path, savePath);

    // The camera writes the recording's first frame next to it.
    final thumbnail = File(ELinuxCamera.videoThumbnailPath(file.path));
    if (await thumbnail.exists()) {
      final thumbnailPath = videoThumbnailPath(savePath);
      await Directory(File(thumbnailPath).parent.path).create(recursive: true);
      await _move(thumbnail.path, thumbnailPath);
    }
    return _videoMedia(savePath);
  }

  /// Moves [from] to [to]: a rename where possible (videos are large),
  /// otherwise a copy.
  Future<void> _move(String from, String to) async {
    try {
      await File(from).rename(to);
    } on FileSystemException {
      await File(from).copy(to);
      await File(from).delete();
    }
  }

  /// Where the thumbnail of the video at [videoPath] is kept: the user's
  /// cache directory, named after the video.
  String videoThumbnailPath(String videoPath) {
    final env = Platform.environment;
    final cacheHome = env['XDG_CACHE_HOME']?.isNotEmpty == true
        ? env['XDG_CACHE_HOME']!
        : getDefaultStoragePath('/.cache');
    final name = videoPath.split('/').last;
    final base = name.contains('.')
        ? name.substring(0, name.lastIndexOf('.'))
        : name;
    return '$cacheHome${AppConstants.thumbnailCachePath}/$base.jpg';
  }

  CapturedMedia _videoMedia(String path) {
    final thumbnail = videoThumbnailPath(path);
    return CapturedMedia.video(
      path,
      thumbnailPath: File(thumbnail).existsSync() ? thumbnail : null,
    );
  }

  @override
  Future<List<CapturedMedia>> getAllStoredMedia() async {
    final photos = await _listFiles(
      getDefaultStoragePath(AppConstants.storagePath),
      '.jpg',
    );
    final videos = await _listFiles(
      getDefaultStoragePath(AppConstants.videoStoragePath),
      '.mp4',
    );

    final files = [...photos, ...videos];
    final modified = {
      for (final file in files) file.path: await file.lastModified(),
    };
    files.sort((a, b) => modified[b.path]!.compareTo(modified[a.path]!));

    return [
      for (final file in files)
        file.path.endsWith('.mp4')
            ? _videoMedia(file.path)
            : CapturedMedia.photo(file.path),
    ];
  }

  Future<List<File>> _listFiles(String path, String extension) async {
    final directory = Directory(path);
    if (!await directory.exists()) return [];
    return directory
        .list()
        .where((entity) => entity is File && entity.path.endsWith(extension))
        .cast<File>()
        .toList();
  }

  @override
  Future<void> dispose() async {
    await _controller?.dispose();
    _controller = null;
  }

  void isCameraControllerInitialized() {
    if (_controller == null || !_controller!.value.isInitialized) {
      AppLogger.i('Camera controller not initialized');
      throw Exception('Camera is not initialized.');
    }
  }

  Future<void> checkStorage() async {
    final result = await Process.run('df', ['-k', '/']);

    if (result.exitCode == 0) {
      final lines = result.stdout.toString().trim().split('\n');

      final columns = lines[1].split(RegExp(r'\s+'));

      final availableKb = int.parse(columns[3]);

      AppLogger.i('Available storage:  ${availableKb.toStringAsFixed(2)} KB');

      if (availableKb < AppConstants.minimumStorageRequired) {
        throw Exception('Low storage space');
      }
    } else {
      AppLogger.e('Error: ${result.stderr}');
      throw Exception('Error: ${result.stderr}');
    }
  }

  /// [path] under the home directory, e.g. [AppConstants.storagePath].
  String getDefaultStoragePath(String path) {
    final homeDir = Platform.environment['HOME'];

    if (homeDir == null || homeDir.isEmpty) {
      return AppConstants.tempStoragePath + path;
    }

    return homeDir + path;
  }

  void orientationChange() {
    _controller!.lockCaptureOrientation();
    _controller!.value.deviceOrientation;
  }
}
