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
    final name = videoPath.split('/').last;
    final base = name.contains('.')
        ? name.substring(0, name.lastIndexOf('.'))
        : name;
    return '$_thumbnailDirectory/$base.jpg';
  }

  /// Where video thumbnails are kept, in the user's cache directory.
  String get _thumbnailDirectory {
    final env = Platform.environment;
    final cacheHome = env['XDG_CACHE_HOME']?.isNotEmpty == true
        ? env['XDG_CACHE_HOME']!
        : getDefaultStoragePath('/.cache');
    return '$cacheHome${AppConstants.thumbnailCachePath}';
  }

  /// Deletes the thumbnails of videos that are gone from [videoDirectory]
  /// (e.g. deleted in a file manager).
  Future<void> _deleteOrphanThumbnails(String videoDirectory) async {
    try {
      final directory = Directory(_thumbnailDirectory);
      if (!await directory.exists()) return;
      await for (final entity in directory.list()) {
        if (entity is! File || !entity.path.endsWith('.jpg')) continue;
        final name = entity.path.split('/').last;
        final base = name.substring(0, name.length - '.jpg'.length);
        // Checked one by one, just before deleting: a recording saved
        // meanwhile keeps its thumbnail.
        if (!await File('$videoDirectory/$base.mp4').exists()) {
          await entity.delete();
        }
      }
    } on FileSystemException catch (e) {
      AppLogger.e('Error deleting old video thumbnails: $e');
    }
  }

  /// The video's thumbnail is not checked here, as the gallery lists every
  /// video: one that is missing shows as a plain tile.
  CapturedMedia _videoMedia(String path) =>
      CapturedMedia.video(path, thumbnailPath: videoThumbnailPath(path));

  @override
  Future<List<CapturedMedia>> getAllStoredMedia() async {
    final photos = await _listFiles(
      getDefaultStoragePath(AppConstants.storagePath),
      '.jpg',
    );
    final videoDirectory = getDefaultStoragePath(AppConstants.videoStoragePath);
    final videos = await _listFiles(videoDirectory, '.mp4');
    // Only when the videos could be listed: a missing folder isn't proof
    // that the videos are gone. In the background; the gallery doesn't wait.
    if (await Directory(videoDirectory).exists()) {
      unawaited(_deleteOrphanThumbnails(videoDirectory));
    }

    final files = [...photos, ...videos];
    // Read together, not one file after another.
    final times = await Future.wait([
      for (final file in files) file.lastModified(),
    ]);
    final modified = {
      for (var i = 0; i < files.length; i++) files[i].path: times[i],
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
  Future<void> pausePreview() async {
    isCameraControllerInitialized();
    await _controller!.pausePreview();
  }

  @override
  Future<void> resumePreview() async {
    isCameraControllerInitialized();
    await _controller!.resumePreview();
  }

  @override
  Future<void> dispose() async {
    // Cleared first, so a second dispose() while this one runs does nothing.
    final controller = _controller;
    _controller = null;
    await controller?.dispose();
  }

  void isCameraControllerInitialized() {
    if (_controller == null || !_controller!.value.isInitialized) {
      AppLogger.i('Camera controller not initialized');
      throw Exception('Camera is not initialized.');
    }
  }

  /// Throws [LowStorageException] if free storage is low.
  Future<void> checkStorage() async {
    if (await isStorageLow()) {
      throw const LowStorageException();
    }
  }

  @override
  Future<bool> isStorageLow() async {
    final availableKb = await availableStorageKb();
    AppLogger.i('Available storage: $availableKb KB');
    return availableKb < AppConstants.minimumFreeStorageKb;
  }

  /// Free space, in KB, on the filesystem holding the home directory, where
  /// photos and videos are written (the camera's cache folder and the
  /// Pictures and Videos folders).
  Future<int> availableStorageKb() async {
    // -P: one line per filesystem, in the POSIX column order.
    final result = await Process.run('df', ['-Pk', getDefaultStoragePath('')]);
    if (result.exitCode != 0) {
      AppLogger.e('Error: ${result.stderr}');
      throw Exception('Error: ${result.stderr}');
    }
    final lines = result.stdout.toString().trim().split('\n');
    final columns = lines.last.split(RegExp(r'\s+'));
    return int.parse(columns[3]);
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
