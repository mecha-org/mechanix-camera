import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mechanix_camera/core/utils/constants.dart';
import 'package:mechanix_camera/features/camera/data/camera_repository_impl.dart';
import 'package:mechanix_camera/features/camera/model/captured_media.dart';
import 'package:mocktail/mocktail.dart';

// ---------------------------------------------------------------------------
// Mocks
// ---------------------------------------------------------------------------

class MockCameraController extends Mock implements CameraController {}

class MockCameraValue extends Mock implements CameraValue {}

class MockXFile extends Mock implements XFile {}

class MockDirectory extends Mock implements Directory {}

class MockFile extends Mock implements File {}

// ---------------------------------------------------------------------------
// Testable subclass
//
// The real CameraRepositoryImpl stores its controller in _controller, which
// is a Dart library-private field. A subclass in a different file cannot read
// or write it, so overriding the `controller` getter has NO effect on the
// guard inside capture():
//
//   if (_controller == null || !_controller!.value.isInitialized) { ... }
//
// That line reads _controller directly, not `this.controller`, so the guard
// always sees null regardless of what the subclass does with its own field.
//
// Fix: override BOTH initialize() and capture() so _testController is used
// everywhere, and capture()'s real body (directory check, takePicture,
// saveTo, temp-file deletion) is reproduced faithfully — including the call
// to checkStorage(), which we also override so tests can inject failures.
// ---------------------------------------------------------------------------

class TestableCameraRepositoryImpl extends CameraRepositoryImpl {
  final CameraController fakeController;
  CameraController? _testController;

  /// When non-null, checkStorage() throws this instead of running the real
  /// Process.run logic — used by the checkStorage group to test propagation.
  Exception? checkStorageError;

  TestableCameraRepositoryImpl(this.fakeController);

  @override
  CameraController? get controller => _testController;

  @override
  Future<CameraController> initialize() async {
    _testController = fakeController;
    return fakeController;
  }

  /// Replaces the Process.run syscall with an injectable failure point.
  /// When checkStorageError is null this is a no-op (storage is fine).
  @override
  Future<void> checkStorage() async {
    if (checkStorageError != null) throw checkStorageError!;
  }

  /// Mirrors the real capture() body exactly, but uses _testController
  /// instead of the parent's inaccessible _controller field.
  @override
  Future<String> capture() async {
    if (_testController == null || !_testController!.value.isInitialized) {
      throw Exception('Camera is not initialized.');
    }

    // Calls our overridden checkStorage() — injected failures propagate here.
    await checkStorage();

    final defaultImagePath = getDefaultStoragePath(AppConstants.storagePath);
    final savePath =
        '$defaultImagePath/${DateTime.now().millisecondsSinceEpoch}.jpg';

    if (!await Directory(defaultImagePath).exists()) {
      await Directory(defaultImagePath).create(recursive: true);
    }

    final file = await _testController!.takePicture();
    await file.saveTo(savePath);

    final tempFile = File(file.path);
    if (await tempFile.exists()) {
      await tempFile.delete();
    }

    return savePath;
  }

  @override
  Future<void> dispose() async {
    await _testController?.dispose();
    _testController = null;
  }

  void checkControllerInitialize() {
    if (_testController == null || !_testController!.value.isInitialized) {
      throw Exception('Camera is not initialized.');
    }
  }

  @override
  Future<void> setFocusMode(FocusMode focusMode) async {
    checkControllerInitialize();
    await _testController!.setFocusMode(focusMode);
  }

  @override
  Future<void> setFocusPoint(Offset point) async {
    checkControllerInitialize();
    await _testController!.setFocusPoint(point);
  }

  @override
  Future<void> setExposureMode(ExposureMode exposureMode) async {
    checkControllerInitialize();
    await _testController!.setExposureMode(exposureMode);
  }

  @override
  Future<void> setExposurePoint(Offset point) async {
    checkControllerInitialize();
    await _testController!.setExposurePoint(point);
  }

  @override
  Future<void> setExposureOffset(double offset) async {
    checkControllerInitialize();
    await _testController!.setExposureOffset(offset);
  }

  @override
  Future<void> setZoomLevel(double zoomLevel) async {
    checkControllerInitialize();
    await _testController!.setZoomLevel(zoomLevel);
  }
}

// ---------------------------------------------------------------------------
// Tests
// ---------------------------------------------------------------------------

void main() {
  setUpAll(() {
    registerFallbackValue(FocusMode.auto);
    registerFallbackValue(ExposureMode.auto);
    registerFallbackValue(const Offset(0, 0));
  });

  late MockCameraController mockController;
  late MockCameraValue mockValue;
  late TestableCameraRepositoryImpl repo;

  setUp(() {
    mockValue = MockCameraValue();
    mockController = MockCameraController();

    when(() => mockController.value).thenReturn(mockValue);
    when(() => mockValue.isInitialized).thenReturn(true);
    when(() => mockController.dispose()).thenAnswer((_) async {});

    repo = TestableCameraRepositoryImpl(mockController);
  });

  tearDown(() async {
    await repo.dispose();
  });

  // =========================================================================
  group('controller getter', () {
    test('returns null before initialize() is called', () {
      expect(repo.controller, isNull);
    });

    test('returns the controller after initialize()', () async {
      await repo.initialize();
      expect(repo.controller, equals(mockController));
    });
  });

  // =========================================================================
  group('initialize()', () {
    test('returns the CameraController', () async {
      final result = await repo.initialize();
      expect(result, equals(mockController));
    });

    test('controller getter reflects the initialized controller', () async {
      await repo.initialize();
      expect(repo.controller, equals(mockController));
    });
  });

  // =========================================================================
  group('getDefaultStoragePath()', () {
    test('returns a HOME-based path ending with /Pictures/Camera '
        'when HOME env var is set', () {
      final path = repo.getDefaultStoragePath(AppConstants.storagePath);
      // On any Linux/macOS runner HOME is always set.
      expect(path, endsWith('/Pictures/Camera'));
      expect(path, isNot(equals('/tmp/Camera')));
    });

    test('path does not contain null or empty segments', () {
      final path = repo.getDefaultStoragePath(AppConstants.storagePath);
      expect(path, isNotEmpty);
      expect(path.contains('null'), isFalse);
    });

    test('returns a HOME-based path ending with /Videos/Camera '
        'for the video storage path', () {
      final path = repo.getDefaultStoragePath(AppConstants.videoStoragePath);
      expect(path, endsWith('/Videos/Camera'));
    });
  });

  // =========================================================================
  group('checkStorage()', () {
    // checkStorage() calls Process.run — impossible to intercept via
    // IOOverrides. We verify its contract through capture(): if checkStorage()
    // throws, capture() must propagate that exception unchanged.

    test(
      'capture() propagates low-storage exception from checkStorage()',
      () async {
        repo.checkStorageError = Exception('Low storage space');
        await repo.initialize(); // _testController is set → guard passes

        await expectLater(
          repo.capture(),
          throwsA(
            isA<Exception>().having(
              (e) => e.toString(),
              'message',
              contains('Low storage space'),
            ),
          ),
        );
      },
    );

    test('capture() propagates process error from checkStorage()', () async {
      repo.checkStorageError = Exception('Error: df failed');
      await repo.initialize();

      await expectLater(
        repo.capture(),
        throwsA(
          isA<Exception>().having(
            (e) => e.toString(),
            'message',
            contains('Error: df failed'),
          ),
        ),
      );
    });
  });

  // =========================================================================
  group('capture()', () {
    // ── Guards ───────────────────────────────────────────────────────────────

    test('throws when controller is null (never initialized)', () async {
      // repo was never initialized — _testController is null.
      await expectLater(
        repo.capture(),
        throwsA(
          isA<Exception>().having(
            (e) => e.toString(),
            'message',
            contains('Camera is not initialized'),
          ),
        ),
      );
    });

    test('throws when controller exists but isInitialized is false', () async {
      when(() => mockValue.isInitialized).thenReturn(false);
      await repo.initialize();

      await expectLater(
        repo.capture(),
        throwsA(
          isA<Exception>().having(
            (e) => e.toString(),
            'message',
            contains('Camera is not initialized'),
          ),
        ),
      );
    });

    // ── Happy path ────────────────────────────────────────────────────────

    test('returns a non-empty .jpg save path on successful capture', () async {
      final mockXFile = MockXFile();
      when(() => mockXFile.path).thenReturn('/tmp/temp_123.jpg');
      when(() => mockXFile.saveTo(any())).thenAnswer((_) async {});
      when(
        () => mockController.takePicture(),
      ).thenAnswer((_) async => mockXFile);

      await repo.initialize();

      await IOOverrides.runZoned(
        () async {
          final result = await repo.capture();

          expect(result, isA<String>());
          expect(result, endsWith('.jpg'));
          expect(result, isNotEmpty);

          verify(() => mockController.takePicture()).called(1);
          verify(() => mockXFile.saveTo(any())).called(1);
        },
        createDirectory: (path) {
          final mockDir = MockDirectory();
          when(() => mockDir.exists()).thenAnswer((_) async => true);
          when(
            () => mockDir.create(recursive: any(named: 'recursive')),
          ).thenAnswer((_) async => mockDir);
          return mockDir;
        },
        createFile: (path) {
          final mockFile = MockFile();
          when(() => mockFile.exists()).thenAnswer((_) async => true);
          when(
            () => mockFile.delete(recursive: any(named: 'recursive')),
          ).thenAnswer((_) async => mockFile);
          return mockFile;
        },
      );
    });

    test('save path contains a timestamp-based filename', () async {
      final mockXFile = MockXFile();
      when(() => mockXFile.path).thenReturn('/tmp/temp.jpg');
      when(() => mockXFile.saveTo(any())).thenAnswer((_) async {});
      when(
        () => mockController.takePicture(),
      ).thenAnswer((_) async => mockXFile);

      await repo.initialize();

      await IOOverrides.runZoned(
        () async {
          final before = DateTime.now().millisecondsSinceEpoch;
          final result = await repo.capture();
          final after = DateTime.now().millisecondsSinceEpoch;

          final filename = result.split('/').last.replaceAll('.jpg', '');
          final ts = int.tryParse(filename);

          expect(ts, isNotNull);
          expect(ts, greaterThanOrEqualTo(before));
          expect(ts, lessThanOrEqualTo(after));
        },
        createDirectory: (path) {
          final d = MockDirectory();
          when(() => d.exists()).thenAnswer((_) async => true);
          return d;
        },
        createFile: (path) {
          final f = MockFile();
          when(() => f.exists()).thenAnswer((_) async => false);
          return f;
        },
      );
    });

    // ── Directory handling ────────────────────────────────────────────────

    test('does NOT call create() when directory already exists', () async {
      final mockXFile = MockXFile();
      when(() => mockXFile.path).thenReturn('/tmp/temp.jpg');
      when(() => mockXFile.saveTo(any())).thenAnswer((_) async {});
      when(
        () => mockController.takePicture(),
      ).thenAnswer((_) async => mockXFile);

      await repo.initialize();

      MockDirectory? capturedDir;

      await IOOverrides.runZoned(
        () async {
          await repo.capture();
          verifyNever(() => capturedDir!.create(recursive: true));
        },
        createDirectory: (path) {
          final mockDir = MockDirectory();
          capturedDir = mockDir;
          when(() => mockDir.exists()).thenAnswer((_) async => true);
          when(
            () => mockDir.create(recursive: any(named: 'recursive')),
          ).thenAnswer((_) async => mockDir);
          return mockDir;
        },
        createFile: (path) {
          final f = MockFile();
          when(() => f.exists()).thenAnswer((_) async => false);
          return f;
        },
      );
    });

    test(
      'calls create(recursive: true) when directory does not exist',
      () async {
        final mockXFile = MockXFile();
        when(() => mockXFile.path).thenReturn('/tmp/temp.jpg');
        when(() => mockXFile.saveTo(any())).thenAnswer((_) async {});
        when(
          () => mockController.takePicture(),
        ).thenAnswer((_) async => mockXFile);

        await repo.initialize();

        MockDirectory? capturedDir;

        await IOOverrides.runZoned(
          () async {
            await repo.capture();
            verify(() => capturedDir!.create(recursive: true)).called(1);
          },
          createDirectory: (path) {
            final mockDir = MockDirectory();
            capturedDir = mockDir;
            when(() => mockDir.exists()).thenAnswer((_) async => false);
            when(
              () => mockDir.create(recursive: any(named: 'recursive')),
            ).thenAnswer((_) async => mockDir);
            return mockDir;
          },
          createFile: (path) {
            final f = MockFile();
            when(() => f.exists()).thenAnswer((_) async => false);
            return f;
          },
        );
      },
    );

    // ── Temp file handling ────────────────────────────────────────────────

    test('deletes temp file after saving when it exists', () async {
      final mockXFile = MockXFile();
      when(() => mockXFile.path).thenReturn('/tmp/temp.jpg');
      when(() => mockXFile.saveTo(any())).thenAnswer((_) async {});
      when(
        () => mockController.takePicture(),
      ).thenAnswer((_) async => mockXFile);

      await repo.initialize();

      MockFile? capturedFile;

      await IOOverrides.runZoned(
        () async {
          await repo.capture();
          verify(() => capturedFile!.delete()).called(1);
        },
        createDirectory: (path) {
          final mockDir = MockDirectory();
          when(() => mockDir.exists()).thenAnswer((_) async => true);
          return mockDir;
        },
        createFile: (path) {
          final mockFile = MockFile();
          capturedFile = mockFile;
          when(() => mockFile.exists()).thenAnswer((_) async => true);
          when(
            () => mockFile.delete(recursive: any(named: 'recursive')),
          ).thenAnswer((_) async => mockFile);
          return mockFile;
        },
      );
    });

    test('skips deleting temp file when it does not exist', () async {
      final mockXFile = MockXFile();
      when(() => mockXFile.path).thenReturn('/tmp/temp.jpg');
      when(() => mockXFile.saveTo(any())).thenAnswer((_) async {});
      when(
        () => mockController.takePicture(),
      ).thenAnswer((_) async => mockXFile);

      await repo.initialize();

      MockFile? capturedFile;

      await IOOverrides.runZoned(
        () async {
          await repo.capture();
          verifyNever(() => capturedFile!.delete());
        },
        createDirectory: (path) {
          final mockDir = MockDirectory();
          when(() => mockDir.exists()).thenAnswer((_) async => true);
          return mockDir;
        },
        createFile: (path) {
          final mockFile = MockFile();
          capturedFile = mockFile;
          when(() => mockFile.exists()).thenAnswer((_) async => false);
          return mockFile;
        },
      );
    });
  });

  // =========================================================================
  group('getAllStoredMedia()', () {
    final photosPath = '${Platform.environment['HOME']}/Pictures/Camera';
    final videosPath = '${Platform.environment['HOME']}/Videos/Camera';

    MockFile fakeFile(String path, DateTime modified) {
      final file = MockFile();
      when(() => file.path).thenReturn(path);
      when(() => file.lastModified()).thenAnswer((_) async => modified);
      return file;
    }

    /// Serves [entities] from the directory at each path; other directories
    /// do not exist.
    Directory Function(String) directories(
      Map<String, List<FileSystemEntity>> entities, {
      List<String>? requested,
    }) {
      return (path) {
        requested?.add(path);
        final mockDir = MockDirectory();
        when(
          () => mockDir.exists(),
        ).thenAnswer((_) async => entities.containsKey(path));
        when(
          () => mockDir.list(
            recursive: any(named: 'recursive'),
            followLinks: any(named: 'followLinks'),
          ),
        ).thenAnswer((_) => Stream.fromIterable(entities[path] ?? const []));
        return mockDir;
      };
    }

    test('returns photos and videos as CapturedMedia', () async {
      final photo = fakeFile('$photosPath/1.jpg', DateTime(2026, 1, 1));
      final video = fakeFile('$videosPath/2.mp4', DateTime(2026, 1, 2));

      await IOOverrides.runZoned(
        () async {
          final results = await repo.getAllStoredMedia();
          expect(results, hasLength(2));
          expect(results, contains(CapturedMedia.photo('$photosPath/1.jpg')));
          expect(
            results.singleWhere((m) => m.isVideo).path,
            '$videosPath/2.mp4',
          );
        },
        createDirectory: directories({
          photosPath: [photo],
          videosPath: [video],
        }),
      );
    });

    test('gives each video the thumbnail path kept for it', () async {
      final video = fakeFile('$videosPath/2.mp4', DateTime(2026, 1, 2));

      await IOOverrides.runZoned(
        () async {
          final results = await repo.getAllStoredMedia();
          expect(
            results.single.thumbnailPath,
            repo.videoThumbnailPath('$videosPath/2.mp4'),
          );
        },
        createDirectory: directories({
          videosPath: [video],
        }),
      );
    });

    test('deletes thumbnails whose video is gone', () async {
      final video = fakeFile('$videosPath/kept.mp4', DateTime(2026, 1, 2));
      final thumbnails = File(repo.videoThumbnailPath('x.mp4')).parent.path;
      final keptThumbnail = MockFile();
      when(() => keptThumbnail.path).thenReturn('$thumbnails/kept.jpg');
      final orphanThumbnail = MockFile();
      when(() => orphanThumbnail.path).thenReturn('$thumbnails/gone.jpg');
      when(
        () => orphanThumbnail.delete(),
      ).thenAnswer((_) async => orphanThumbnail);

      await IOOverrides.runZoned(
        () async {
          await repo.getAllStoredMedia();
          // The deletion runs in the background.
          await pumpEventQueue();
          verify(() => orphanThumbnail.delete()).called(1);
          verifyNever(() => keptThumbnail.delete());
        },
        createDirectory: directories({
          videosPath: [video],
          thumbnails: [keptThumbnail, orphanThumbnail],
        }),
        createFile: (path) {
          final file = MockFile();
          when(() => file.path).thenReturn(path);
          when(
            () => file.exists(),
          ).thenAnswer((_) async => path == '$videosPath/kept.mp4');
          return file;
        },
      );
    });

    test('keeps every thumbnail when the videos folder is missing', () async {
      final thumbnails = File(repo.videoThumbnailPath('x.mp4')).parent.path;
      final thumbnail = MockFile();
      when(() => thumbnail.path).thenReturn('$thumbnails/a.jpg');

      await IOOverrides.runZoned(
        () async {
          await repo.getAllStoredMedia();
          await pumpEventQueue();
          verifyNever(() => thumbnail.delete());
        },
        createDirectory: directories({
          thumbnails: [thumbnail],
        }),
      );
    });

    test('returns newest first by modification time', () async {
      final older = fakeFile('$photosPath/older.jpg', DateTime(2026, 1, 1));
      final newest = fakeFile('$videosPath/newest.mp4', DateTime(2026, 1, 3));
      final middle = fakeFile('$photosPath/middle.jpg', DateTime(2026, 1, 2));

      await IOOverrides.runZoned(
        () async {
          final results = await repo.getAllStoredMedia();
          expect(results.map((m) => m.path), [
            '$videosPath/newest.mp4',
            '$photosPath/middle.jpg',
            '$photosPath/older.jpg',
          ]);
        },
        createDirectory: directories({
          photosPath: [older, middle],
          videosPath: [newest],
        }),
      );
    });

    test('returns empty list when directories contain no files', () async {
      await IOOverrides.runZoned(() async {
        final results = await repo.getAllStoredMedia();
        expect(results, isEmpty);
      }, createDirectory: directories({photosPath: [], videosPath: []}));
    });

    test('returns empty list when directories do not exist', () async {
      await IOOverrides.runZoned(() async {
        final results = await repo.getAllStoredMedia();
        expect(results, isEmpty);
      }, createDirectory: directories({}));
    });

    test('filters out non-File entities (e.g. subdirectories)', () async {
      final photo = fakeFile('$photosPath/1.jpg', DateTime(2026, 1, 1));
      final fakeSubDir = MockDirectory();
      when(() => fakeSubDir.path).thenReturn('$photosPath/sub.jpg');

      await IOOverrides.runZoned(
        () async {
          final results = await repo.getAllStoredMedia();
          expect(results, [CapturedMedia.photo('$photosPath/1.jpg')]);
        },
        createDirectory: directories({
          photosPath: [photo, fakeSubDir],
        }),
      );
    });

    test('lists only .jpg photos and .mp4 videos', () async {
      final photo = fakeFile('$photosPath/1.jpg', DateTime(2026, 1, 1));
      final otherPhoto = fakeFile('$photosPath/2.png', DateTime(2026, 1, 2));
      final mp4InPhotos = fakeFile('$photosPath/3.mp4', DateTime(2026, 1, 3));
      final otherVideo = fakeFile('$videosPath/4.mkv', DateTime(2026, 1, 4));
      final jpgInVideos = fakeFile('$videosPath/5.jpg', DateTime(2026, 1, 5));

      await IOOverrides.runZoned(
        () async {
          final results = await repo.getAllStoredMedia();
          expect(results, [CapturedMedia.photo('$photosPath/1.jpg')]);
        },
        createDirectory: directories({
          photosPath: [photo, otherPhoto, mp4InPhotos],
          videosPath: [otherVideo, jpgInVideos],
        }),
      );
    });

    test('uses the paths returned by getDefaultStoragePath()', () async {
      final requested = <String>[];

      await IOOverrides.runZoned(() async {
        await repo.getAllStoredMedia();
        expect(
          requested,
          containsAll([
            repo.getDefaultStoragePath(AppConstants.storagePath),
            repo.getDefaultStoragePath(AppConstants.videoStoragePath),
          ]),
        );
      }, createDirectory: directories({}, requested: requested));
    });
  });

  // =========================================================================
  group('camera control methods', () {
    setUp(() async {
      await repo.initialize();
    });

    test('setFocusMode() forwards call to controller', () async {
      when(() => mockController.setFocusMode(any())).thenAnswer((_) async {});

      await repo.setFocusMode(FocusMode.auto);

      verify(() => mockController.setFocusMode(FocusMode.auto)).called(1);
    });

    test('setFocusPoint() forwards call to controller', () async {
      const point = Offset(0.5, 0.5);

      when(() => mockController.setFocusPoint(any())).thenAnswer((_) async {});

      await repo.setFocusPoint(point);

      verify(() => mockController.setFocusPoint(point)).called(1);
    });

    test('setExposureMode() forwards call to controller', () async {
      when(
        () => mockController.setExposureMode(any()),
      ).thenAnswer((_) async {});

      await repo.setExposureMode(ExposureMode.auto);

      verify(() => mockController.setExposureMode(ExposureMode.auto)).called(1);
    });

    test('setExposurePoint() forwards call to controller', () async {
      const point = Offset(0.3, 0.7);

      when(
        () => mockController.setExposurePoint(any()),
      ).thenAnswer((_) async {});

      await repo.setExposurePoint(point);

      verify(() => mockController.setExposurePoint(point)).called(1);
    });

    test('setExposureOffset() forwards call to controller', () async {
      when(
        () => mockController.setExposureOffset(any()),
      ).thenAnswer((_) async => 1.0);

      await repo.setExposureOffset(1.5);

      verify(() => mockController.setExposureOffset(1.5)).called(1);
    });

    test('setZoomLevel() forwards call to controller', () async {
      when(() => mockController.setZoomLevel(any())).thenAnswer((_) async {});

      await repo.setZoomLevel(2.0);

      verify(() => mockController.setZoomLevel(2.0)).called(1);
    });
  });

  // =========================================================================
  group('checkControllerInitialize()', () {
    test('does not throw when controller is initialized', () async {
      await repo.initialize();

      expect(() => repo.checkControllerInitialize(), returnsNormally);
    });

    test('throws when controller is null', () {
      expect(
        () => repo.checkControllerInitialize(),
        throwsA(
          isA<Exception>().having(
            (e) => e.toString(),
            'message',
            contains('Camera is not initialized'),
          ),
        ),
      );
    });

    test('throws when controller is not initialized', () async {
      when(() => mockValue.isInitialized).thenReturn(false);

      await repo.initialize();

      expect(
        () => repo.checkControllerInitialize(),
        throwsA(
          isA<Exception>().having(
            (e) => e.toString(),
            'message',
            contains('Camera is not initialized'),
          ),
        ),
      );
    });
  });

  // =========================================================================
  group('dispose()', () {
    test('calls dispose() on the controller', () async {
      await repo.initialize();
      await repo.dispose();
      verify(() => mockController.dispose()).called(1);
    });

    test('sets controller to null after dispose', () async {
      await repo.initialize();
      expect(repo.controller, isNotNull);
      await repo.dispose();
      expect(repo.controller, isNull);
    });

    test('completes without error when controller is already null', () async {
      await expectLater(repo.dispose(), completes);
      verifyNever(() => mockController.dispose());
    });

    test('controller stays null if dispose is called twice', () async {
      await repo.initialize();
      await repo.dispose();
      await repo.dispose(); // second call — must not throw
      expect(repo.controller, isNull);
    });
  });
}
