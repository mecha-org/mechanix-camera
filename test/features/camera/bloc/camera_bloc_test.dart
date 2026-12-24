import 'package:bloc_test/bloc_test.dart';
import 'package:camera/camera.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mechanix_camera/features/camera/bloc/camera_bloc.dart';
import 'package:mechanix_camera/features/camera/data/camera_repository.dart';
import 'package:mechanix_camera/features/camera/model/camera_types.dart';
import 'package:mechanix_camera/features/camera/model/captured_media.dart';
import 'package:mocktail/mocktail.dart';

// ---------------------------------------------------------------------------
// Mocks
// ---------------------------------------------------------------------------

class MockCameraRepository extends Mock implements CameraRepository {}

class MockCameraController extends Mock implements CameraController {}

// ---------------------------------------------------------------------------
// Tests
// ---------------------------------------------------------------------------

void main() {
  late MockCameraRepository mockRepo;
  late MockCameraController mockController;

  setUpAll(() {
    registerFallbackValue(FocusMode.auto);
    registerFallbackValue(ExposureMode.auto);
    registerFallbackValue(CameraAspectRatio.ratio4x3);
  });

  setUp(() {
    mockRepo = MockCameraRepository();
    mockController = MockCameraController();
    // CameraBloc.close() always calls _repository.dispose(), so stub it
    // globally to avoid MissingStubError on every test teardown.
    when(() => mockRepo.dispose()).thenAnswer((_) async {});
    when(() => mockRepo.setFocusMode(any())).thenAnswer((_) async {});
    when(() => mockRepo.setExposureMode(any())).thenAnswer((_) async {});
    when(() => mockRepo.pausePreview()).thenAnswer((_) async {});
    when(() => mockRepo.resumePreview()).thenAnswer((_) async {});
  });

  // ── Initial state ────────────────────────────────────────────────────────

  test('initial state is CameraInitial', () {
    expect(CameraBloc(mockRepo).state, isA<CameraInitial>());
  });

  // ── controller getter ───────────────────────────────────────────────────

  group('controller getter', () {
    test('throws StateError when controller is null', () {
      final bloc = CameraBloc(mockRepo);
      when(() => mockRepo.controller).thenReturn(null);
      expect(() => bloc.controller, throwsStateError);
    });

    test('returns controller when controller is not null', () {
      final bloc = CameraBloc(mockRepo);
      when(() => mockRepo.controller).thenReturn(mockController);
      expect(bloc.controller, mockController);
    });
  });

  // =========================================================================
  group('CameraInitialized', () {
    // ── Happy path ───────────────────────────────────────────────────────

    blocTest<CameraBloc, CameraState>(
      'emits [CameraLoading, CameraReady] on successful initialization',
      build: () {
        // initialize() returns Future<CameraController> — must return the
        // mock, not async {} (which would return null and fail the type check).
        when(
          () => mockRepo.initialize(),
        ).thenAnswer((_) async => mockController);
        // The bloc also checks controller getter for null after initialize().
        when(() => mockRepo.controller).thenReturn(mockController);
        return CameraBloc(mockRepo);
      },
      act: (bloc) => bloc.add(const CameraInitialized()),
      expect: () => [isA<CameraLoading>(), isA<CameraReady>()],
    );

    // ── controller == null after initialize → CameraError ────────────────
    // initialize() itself succeeds but the getter returns null — this covers
    // the explicit null-check inside _onCameraInitialized.

    blocTest<CameraBloc, CameraState>(
      'emits [CameraLoading, CameraError] when controller is null after init',
      build: () {
        when(
          () => mockRepo.initialize(),
        ).thenAnswer((_) async => mockController);
        when(() => mockRepo.controller).thenReturn(null);
        return CameraBloc(mockRepo);
      },
      act: (bloc) => bloc.add(const CameraInitialized()),
      expect: () => [
        isA<CameraLoading>(),
        isA<CameraError>().having(
          (s) => s.message,
          'message',
          'Something went wrong. Please restart the app.',
        ),
      ],
    );

    // ── CameraAccessDenied ───────────────────────────────────────────────

    blocTest<CameraBloc, CameraState>(
      'emits [CameraLoading, CameraError] with permission message '
      'when CameraAccessDenied is thrown',
      build: () {
        when(
          () => mockRepo.initialize(),
        ).thenThrow(CameraException('CameraAccessDenied', 'Permission denied'));
        return CameraBloc(mockRepo);
      },
      act: (bloc) => bloc.add(const CameraInitialized()),
      expect: () => [
        isA<CameraLoading>(),
        isA<CameraError>().having(
          (s) => s.message,
          'message',
          'Camera access denied. Please grant permission.',
        ),
      ],
    );

    // ── Other CameraException ────────────────────────────────────────────

    blocTest<CameraBloc, CameraState>(
      'emits [CameraLoading, CameraError] with description '
      'for other CameraExceptions',
      build: () {
        when(
          () => mockRepo.initialize(),
        ).thenThrow(CameraException('some_other_code', 'Lens broken'));
        return CameraBloc(mockRepo);
      },
      act: (bloc) => bloc.add(const CameraInitialized()),
      expect: () => [
        isA<CameraLoading>(),
        isA<CameraError>().having(
          (s) => s.message,
          'message',
          contains('Lens broken'),
        ),
      ],
    );

    // ── Generic exception ────────────────────────────────────────────────

    blocTest<CameraBloc, CameraState>(
      'emits [CameraLoading, CameraError] on unexpected exception',
      build: () {
        when(
          () => mockRepo.initialize(),
        ).thenThrow(Exception('Something went wrong'));
        return CameraBloc(mockRepo);
      },
      act: (bloc) => bloc.add(const CameraInitialized()),
      expect: () => [
        isA<CameraLoading>(),
        isA<CameraError>().having(
          (s) => s.message,
          'message',
          contains('Unexpected error'),
        ),
      ],
    );

    // ── droppable: only the first event is processed ─────────────────────

    blocTest<CameraBloc, CameraState>(
      'ignores subsequent CameraInitialized events while first is in '
      'progress (droppable)',
      build: () {
        when(() => mockRepo.controller).thenReturn(mockController);
        when(() => mockRepo.initialize()).thenAnswer((_) async {
          await Future.delayed(const Duration(milliseconds: 50));
          return mockController;
        });
        return CameraBloc(mockRepo);
      },
      act: (bloc) async {
        bloc.add(const CameraInitialized());
        bloc.add(const CameraInitialized());
        bloc.add(const CameraInitialized());
      },
      verify: (_) => verify(() => mockRepo.initialize()).called(1),
    );
  });

  // =========================================================================
  group('CameraCaptureRequested', () {
    // Puts the repository into a state where initialization succeeds.
    void arrangeReady() {
      when(() => mockRepo.initialize()).thenAnswer((_) async => mockController);
      when(() => mockRepo.controller).thenReturn(mockController);
    }

    // ── Guard: not CameraReady + null controller → no emission ────────────

    blocTest<CameraBloc, CameraState>(
      'does nothing when state is not CameraReady and controller is null',
      build: () {
        when(() => mockRepo.controller).thenReturn(null);
        return CameraBloc(mockRepo);
      },
      // Bloc starts in CameraInitial — never initialized.
      act: (bloc) => bloc.add(CameraCaptureRequested()),
      expect: () => [],
    );

    // ── Happy path ─────────────────────────────────────────────────────────

    blocTest<CameraBloc, CameraState>(
      'emits CameraReady with lastCaptured on successful capture',
      build: () {
        arrangeReady();
        when(
          () => mockRepo.capture(),
        ).thenAnswer((_) async => '/storage/images/photo.jpg');
        return CameraBloc(mockRepo);
      },
      act: (bloc) async {
        bloc.add(const CameraInitialized());
        await Future.delayed(Duration.zero);
        bloc.add(CameraCaptureRequested());
      },
      expect: () => [
        isA<CameraLoading>(),
        isA<CameraReady>(), // after init — no path yet
        isA<CameraCaptureInProgress>(),
        isA<CameraReady>().having(
          (s) => s.lastCaptured,
          'lastCaptured',
          const CapturedMedia.photo('/storage/images/photo.jpg'),
        ),
      ],
    );

    // ── CameraException during capture ────────────────────────────────────

    blocTest<CameraBloc, CameraState>(
      'emits CameraError with description on CameraException during capture',
      build: () {
        arrangeReady();
        when(
          () => mockRepo.capture(),
        ).thenThrow(CameraException('diskFull', 'Disk full'));
        return CameraBloc(mockRepo);
      },
      act: (bloc) async {
        bloc.add(const CameraInitialized());
        await Future.delayed(Duration.zero);
        bloc.add(CameraCaptureRequested());
      },
      expect: () => [
        isA<CameraLoading>(),
        isA<CameraReady>(),
        isA<CameraCaptureInProgress>(),
        isA<CameraError>().having((s) => s.message, 'message', 'Disk full'),
      ],
    );

    // ── Null description fallback ──────────────────────────────────────────

    blocTest<CameraBloc, CameraState>(
      'emits CameraError with fallback message when '
      'CameraException description is null',
      build: () {
        arrangeReady();
        when(
          () => mockRepo.capture(),
        ).thenThrow(CameraException('unknown', null));
        return CameraBloc(mockRepo);
      },
      act: (bloc) async {
        bloc.add(const CameraInitialized());
        await Future.delayed(Duration.zero);
        bloc.add(CameraCaptureRequested());
      },
      expect: () => [
        isA<CameraLoading>(),
        isA<CameraReady>(),
        isA<CameraCaptureInProgress>(),
        isA<CameraError>().having(
          (s) => s.message,
          'message',
          'Capture failed',
        ),
      ],
    );

    // ── Generic exception ──────────────────────────────────────────────────

    blocTest<CameraBloc, CameraState>(
      'emits CameraError on unexpected exception during capture',
      build: () {
        arrangeReady();
        when(
          () => mockRepo.capture(),
        ).thenThrow(Exception('Storage unavailable'));
        return CameraBloc(mockRepo);
      },
      act: (bloc) async {
        bloc.add(const CameraInitialized());
        await Future.delayed(Duration.zero);
        bloc.add(CameraCaptureRequested());
      },
      expect: () => [
        isA<CameraLoading>(),
        isA<CameraReady>(),
        isA<CameraCaptureInProgress>(),
        isA<CameraError>().having(
          (s) => s.message,
          'message',
          contains('Unexpected error'),
        ),
      ],
    );

    // ── droppable: only the first event is processed ─────────────────────

    blocTest<CameraBloc, CameraState>(
      'ignores subsequent CameraCaptureRequested events while first is in progress (droppable)',
      build: () {
        arrangeReady();
        when(() => mockRepo.capture()).thenAnswer((_) async {
          await Future.delayed(const Duration(milliseconds: 50));
          return 'photo.jpg';
        });
        return CameraBloc(mockRepo);
      },
      seed: () => const CameraReady(),
      act: (bloc) async {
        bloc.add(CameraCaptureRequested());
        bloc.add(CameraCaptureRequested());
        bloc.add(CameraCaptureRequested());
      },
      verify: (_) => verify(() => mockRepo.capture()).called(1),
    );
  });

  // =========================================================================
  group('LastCaptureImageRequested', () {
    // ── Happy path ────────────────────────────────────────────────────────

    blocTest<CameraBloc, CameraState>(
      'emits CapturedImagePreview selecting lastCaptured '
      'when state is CameraReady with a captured path',
      build: () {
        when(() => mockRepo.getAllStoredMedia()).thenAnswer((_) async => []);
        return CameraBloc(mockRepo);
      },
      seed: () => const CameraReady(
        lastCaptured: CapturedMedia.photo('captured_0000.jpg'),
      ),
      act: (bloc) => bloc.add(LastCaptureImageRequested()),
      expect: () => [
        isA<CapturedImagePreview>().having(
          (s) => s.selected,
          'selected',
          const CapturedMedia.photo('captured_0000.jpg'),
        ),
      ],
    );

    // ── media forwarded from repository ───────────────────────────────────

    blocTest<CameraBloc, CameraState>(
      'CapturedImagePreview.media matches what repository returns',
      build: () {
        when(() => mockRepo.getAllStoredMedia()).thenAnswer(
          (_) async => const [
            CapturedMedia.photo('a.jpg'),
            CapturedMedia.photo('b.jpg'),
          ],
        );
        return CameraBloc(mockRepo);
      },
      seed: () => const CameraReady(
        lastCaptured: CapturedMedia.photo('captured_0000.jpg'),
      ),
      act: (bloc) => bloc.add(LastCaptureImageRequested()),
      expect: () => [
        isA<CapturedImagePreview>().having(
          (s) => s.media.length,
          'media.length',
          2,
        ),
      ],
    );

    // ── Guard: no lastCaptured → no emission ───────────────────────────

    blocTest<CameraBloc, CameraState>(
      'does nothing when CameraReady has no lastCaptured',
      build: () => CameraBloc(mockRepo),
      seed: () => const CameraReady(), // lastCaptured is null
      act: (bloc) => bloc.add(LastCaptureImageRequested()),
      expect: () => [],
    );

    // ── Guard: wrong state → no emission ──────────────────────────────────

    blocTest<CameraBloc, CameraState>(
      'does nothing when state is not CameraReady',
      build: () => CameraBloc(mockRepo),
      seed: () => CameraInitial(),
      act: (bloc) => bloc.add(LastCaptureImageRequested()),
      expect: () => [],
    );

    // ── In order: later requests find the gallery already open ───────────

    blocTest<CameraBloc, CameraState>(
      'ignores LastCaptureImageRequested events while the gallery is open',
      build: () {
        when(() => mockRepo.getAllStoredMedia()).thenAnswer((_) async {
          await Future.delayed(const Duration(milliseconds: 50));
          return [];
        });
        return CameraBloc(mockRepo);
      },
      seed: () =>
          const CameraReady(lastCaptured: CapturedMedia.photo('photo.jpg')),
      act: (bloc) async {
        bloc.add(LastCaptureImageRequested());
        bloc.add(LastCaptureImageRequested());
        bloc.add(LastCaptureImageRequested());
      },
      verify: (_) => verify(() => mockRepo.getAllStoredMedia()).called(1),
    );
  });

  // =========================================================================
  group('CloseImagePreview', () {
    // ── Happy path ────────────────────────────────────────────────────────

    blocTest<CameraBloc, CameraState>(
      'emits CameraReady preserving lastCaptured when preview is closed',
      build: () {
        when(() => mockRepo.controller).thenReturn(mockController);
        return CameraBloc(mockRepo);
      },
      // CapturedImagePreview.media is required — use an empty list.
      seed: () => const CapturedImagePreview(
        selected: CapturedMedia.photo('captured_0000.jpg'),
        media: [],
      ),
      act: (bloc) => bloc.add(CloseImagePreview()),
      expect: () => [
        isA<CameraReady>().having(
          (s) => s.lastCaptured,
          'lastCaptured',
          const CapturedMedia.photo('captured_0000.jpg'),
        ),
      ],
    );

    // ── Guard: wrong state → no emission ──────────────────────────────────

    blocTest<CameraBloc, CameraState>(
      'does nothing when state is not CapturedImagePreview',
      build: () {
        when(() => mockRepo.controller).thenReturn(mockController);
        return CameraBloc(mockRepo);
      },
      seed: () => const CameraReady(),
      act: (bloc) => bloc.add(CloseImagePreview()),
      expect: () => [],
    );

    // ── Guard: null controller → no emission ──────────────────────────────

    blocTest<CameraBloc, CameraState>(
      'does nothing when controller is null even if state is CapturedImagePreview',
      build: () {
        when(() => mockRepo.controller).thenReturn(null);
        return CameraBloc(mockRepo);
      },
      seed: () => const CapturedImagePreview(
        selected: CapturedMedia.photo('captured_0000.jpg'),
        media: [],
      ),
      act: (bloc) => bloc.add(CloseImagePreview()),
      expect: () => [],
    );
  });

  // =========================================================================
  group('OpenCameraWithSettings', () {
    // OpenCameraWithSettings takes a positional CameraSettingsPanel argument.
    // The enum only has: aspectRatio, none.

    blocTest<CameraBloc, CameraState>(
      'emits CameraReady with isSettingsOpen=true and correct panel',
      build: () => CameraBloc(mockRepo),
      seed: () => const CameraReady(),
      act: (bloc) => bloc.add(
        const OpenCameraWithSettings(CameraSettingsPanel.aspectRatio),
      ),
      expect: () => [
        isA<CameraReady>()
            .having((s) => s.isSettingsOpen, 'isSettingsOpen', true)
            .having(
              (s) => s.settingsPanel,
              'settingsPanel',
              CameraSettingsPanel.aspectRatio,
            ),
      ],
    );

    // ── Preserves other CameraReady fields via copyWith ───────────────────

    blocTest<CameraBloc, CameraState>(
      'preserves lastCaptured when opening settings',
      build: () => CameraBloc(mockRepo),
      seed: () =>
          const CameraReady(lastCaptured: CapturedMedia.photo('photo.jpg')),
      act: (bloc) => bloc.add(
        const OpenCameraWithSettings(CameraSettingsPanel.aspectRatio),
      ),
      expect: () => [
        isA<CameraReady>().having(
          (s) => s.lastCaptured,
          'lastCaptured',
          const CapturedMedia.photo('photo.jpg'),
        ),
      ],
    );

    // ── Guard: wrong state → no emission ──────────────────────────────────

    blocTest<CameraBloc, CameraState>(
      'does nothing when state is not CameraReady',
      build: () => CameraBloc(mockRepo),
      seed: () => CameraInitial(),
      act: (bloc) => bloc.add(
        const OpenCameraWithSettings(CameraSettingsPanel.aspectRatio),
      ),
      expect: () => [],
    );
  });

  // =========================================================================
  group('CloseCameraWithSettings', () {
    blocTest<CameraBloc, CameraState>(
      'emits CameraReady with isSettingsOpen=false and panel reset to none',
      build: () => CameraBloc(mockRepo),
      seed: () => const CameraReady(
        isSettingsOpen: true,
        settingsPanel: CameraSettingsPanel.aspectRatio,
      ),
      act: (bloc) => bloc.add(CloseCameraWithSettings()),
      expect: () => [
        isA<CameraReady>()
            .having((s) => s.isSettingsOpen, 'isSettingsOpen', false)
            .having(
              (s) => s.settingsPanel,
              'settingsPanel',
              CameraSettingsPanel.none,
            ),
      ],
    );

    // ── Preserves other CameraReady fields via copyWith ───────────────────

    blocTest<CameraBloc, CameraState>(
      'preserves lastCaptured when closing settings',
      build: () => CameraBloc(mockRepo),
      seed: () => const CameraReady(
        lastCaptured: CapturedMedia.photo('photo.jpg'),
        isSettingsOpen: true,
        settingsPanel: CameraSettingsPanel.aspectRatio,
      ),
      act: (bloc) => bloc.add(CloseCameraWithSettings()),
      expect: () => [
        isA<CameraReady>().having(
          (s) => s.lastCaptured,
          'lastCaptured',
          const CapturedMedia.photo('photo.jpg'),
        ),
      ],
    );

    // ── Guard: wrong state → no emission ──────────────────────────────────

    blocTest<CameraBloc, CameraState>(
      'does nothing when state is not CameraReady',
      build: () => CameraBloc(mockRepo),
      seed: () => CameraInitial(),
      act: (bloc) => bloc.add(CloseCameraWithSettings()),
      expect: () => [],
    );
  });

  // =========================================================================
  group('CameraCapturedImageSelected', () {
    // ── Happy path ────────────────────────────────────────────────────────

    blocTest<CameraBloc, CameraState>(
      'emits CapturedImagePreview with the selected media',
      build: () => CameraBloc(mockRepo),
      seed: () => const CapturedImagePreview(
        selected: CapturedMedia.photo('old_image.jpg'),
        media: [],
      ),
      act: (bloc) => bloc.add(
        const CameraCapturedImageSelected(CapturedMedia.photo('new_image.jpg')),
      ),
      expect: () => [
        isA<CapturedImagePreview>().having(
          (s) => s.selected,
          'selected',
          const CapturedMedia.photo('new_image.jpg'),
        ),
      ],
    );

    // ── media is preserved from the existing state ───────────────────────

    blocTest<CameraBloc, CameraState>(
      'preserves media from the current CapturedImagePreview state',
      build: () => CameraBloc(mockRepo),
      seed: () => const CapturedImagePreview(
        selected: CapturedMedia.photo('old_image.jpg'),
        media: [CapturedMedia.photo('a.jpg'), CapturedMedia.photo('b.jpg')],
      ),
      act: (bloc) => bloc.add(
        const CameraCapturedImageSelected(CapturedMedia.photo('new_image.jpg')),
      ),
      expect: () => [
        isA<CapturedImagePreview>().having(
          (s) => s.media.length,
          'media.length',
          2,
        ),
      ],
    );

    // ── selection is updated, media is unchanged ─────────────────────────────

    blocTest<CameraBloc, CameraState>(
      'updates selection and keeps media in the same emission',
      build: () => CameraBloc(mockRepo),
      seed: () => const CapturedImagePreview(
        selected: CapturedMedia.photo('old_image.jpg'),
        media: [CapturedMedia.photo('a.jpg')],
      ),
      act: (bloc) => bloc.add(
        const CameraCapturedImageSelected(
          CapturedMedia.photo('selected_image.jpg'),
        ),
      ),
      expect: () => [
        isA<CapturedImagePreview>()
            .having(
              (s) => s.selected,
              'selected',
              const CapturedMedia.photo('selected_image.jpg'),
            )
            .having((s) => s.media.length, 'media.length', 1),
      ],
    );

    // ── Guard: wrong state → no emission ──────────────────────────────────

    blocTest<CameraBloc, CameraState>(
      'does nothing when state is CameraInitial',
      build: () => CameraBloc(mockRepo),
      seed: () => CameraInitial(),
      act: (bloc) => bloc.add(
        const CameraCapturedImageSelected(CapturedMedia.photo('new_image.jpg')),
      ),
      expect: () => [],
    );

    blocTest<CameraBloc, CameraState>(
      'does nothing when state is CameraReady',
      build: () => CameraBloc(mockRepo),
      seed: () =>
          const CameraReady(lastCaptured: CapturedMedia.photo('old_image.jpg')),
      act: (bloc) => bloc.add(
        const CameraCapturedImageSelected(CapturedMedia.photo('new_image.jpg')),
      ),
      expect: () => [],
    );

    blocTest<CameraBloc, CameraState>(
      'does nothing when state is CameraLoading',
      build: () => CameraBloc(mockRepo),
      seed: () => CameraLoading(),
      act: (bloc) => bloc.add(
        const CameraCapturedImageSelected(CapturedMedia.photo('new_image.jpg')),
      ),
      expect: () => [],
    );

    blocTest<CameraBloc, CameraState>(
      'does nothing when state is CameraError',
      build: () => CameraBloc(mockRepo),
      seed: () => const CameraError('some error'),
      act: (bloc) => bloc.add(
        const CameraCapturedImageSelected(CapturedMedia.photo('new_image.jpg')),
      ),
      expect: () => [],
    );
  });

  // =========================================================================
  group('CameraDisposed', () {
    blocTest<CameraBloc, CameraState>(
      'a dispose queued behind a recording start saves the recording first',
      build: () {
        when(
          () => mockRepo.getVideoAspectRatios(),
        ).thenAnswer((_) async => {CameraAspectRatio.ratio4x3});
        when(() => mockRepo.aspectRatio).thenReturn(CameraAspectRatio.ratio4x3);
        when(() => mockRepo.startVideoRecording()).thenAnswer((_) async {});
        when(
          () => mockRepo.stopVideoRecording(),
        ).thenAnswer((_) async => const CapturedMedia.video('video.mp4'));
        return CameraBloc(mockRepo);
      },
      seed: () => const CameraReady(),
      act: (bloc) => bloc
        ..add(const VideoRecordingStarted())
        ..add(CameraDisposed()),
      expect: () => [
        isA<CameraRecording>(),
        isA<CameraReady>(),
        isA<CameraInitial>(),
      ],
      verify: (_) => verifyInOrder([
        () => mockRepo.startVideoRecording(),
        () => mockRepo.stopVideoRecording(),
        () => mockRepo.dispose(),
      ]),
    );

    blocTest<CameraBloc, CameraState>(
      'calls repository.dispose() and emits CameraInitial',
      build: () => CameraBloc(mockRepo),
      seed: () => const CameraReady(),
      act: (bloc) => bloc.add(CameraDisposed()),
      expect: () => [isA<CameraInitial>()],
      // dispose() fires once for the event and once when bloc_test closes
      // the bloc — accept any count >= 1.
      verify: (_) =>
          verify(() => mockRepo.dispose()).called(greaterThanOrEqualTo(1)),
    );

    blocTest<CameraBloc, CameraState>(
      'emits CameraInitial regardless of current state',
      build: () => CameraBloc(mockRepo),
      seed: () => const CameraError('some error'),
      act: (bloc) => bloc.add(CameraDisposed()),
      expect: () => [isA<CameraInitial>()],
    );
  });

  // =========================================================================
  group('camera stream pause and resume', () {
    const photo = CapturedMedia.photo('photo.jpg');
    const video = CapturedMedia.video('video.mp4');

    void stubRecording() {
      when(
        () => mockRepo.getVideoAspectRatios(),
      ).thenAnswer((_) async => {CameraAspectRatio.ratio4x3});
      when(() => mockRepo.aspectRatio).thenReturn(CameraAspectRatio.ratio4x3);
      when(() => mockRepo.startVideoRecording()).thenAnswer((_) async {});
      when(() => mockRepo.stopVideoRecording()).thenAnswer((_) async => video);
    }

    blocTest<CameraBloc, CameraState>(
      'opening the gallery pauses the stream',
      build: () {
        when(() => mockRepo.controller).thenReturn(mockController);
        when(() => mockRepo.getAllStoredMedia()).thenAnswer((_) async => []);
        return CameraBloc(mockRepo);
      },
      seed: () => const CameraReady(lastCaptured: photo),
      act: (bloc) => bloc.add(LastCaptureImageRequested()),
      expect: () => [isA<CapturedImagePreview>()],
      verify: (_) {
        verify(() => mockRepo.pausePreview()).called(1);
        verifyNever(() => mockRepo.resumePreview());
      },
    );

    blocTest<CameraBloc, CameraState>(
      'closing the gallery resumes the stream',
      build: () {
        when(() => mockRepo.controller).thenReturn(mockController);
        return CameraBloc(mockRepo);
      },
      seed: () => const CapturedImagePreview(selected: photo, media: []),
      act: (bloc) => bloc.add(CloseImagePreview()),
      expect: () => [isA<CameraReady>()],
      verify: (_) => verify(() => mockRepo.resumePreview()).called(1),
    );

    blocTest<CameraBloc, CameraState>(
      'closing the gallery while the app is hidden keeps the stream paused',
      build: () {
        when(() => mockRepo.controller).thenReturn(mockController);
        return CameraBloc(mockRepo);
      },
      seed: () => const CapturedImagePreview(selected: photo, media: []),
      act: (bloc) => bloc
        ..add(const CameraVisibilityChanged(visible: false))
        ..add(CloseImagePreview()),
      expect: () => [isA<CameraReady>()],
      verify: (_) {
        verify(() => mockRepo.pausePreview()).called(2);
        verifyNever(() => mockRepo.resumePreview());
      },
    );

    blocTest<CameraBloc, CameraState>(
      'hiding the app pauses the stream and showing it resumes',
      build: () {
        when(() => mockRepo.controller).thenReturn(mockController);
        return CameraBloc(mockRepo);
      },
      seed: () => const CameraReady(),
      act: (bloc) => bloc
        ..add(const CameraVisibilityChanged(visible: false))
        ..add(const CameraVisibilityChanged(visible: true)),
      expect: () => [],
      verify: (_) => verifyInOrder([
        () => mockRepo.pausePreview(),
        () => mockRepo.resumePreview(),
      ]),
    );

    blocTest<CameraBloc, CameraState>(
      'showing the app with the gallery open keeps the stream paused',
      build: () {
        when(() => mockRepo.controller).thenReturn(mockController);
        return CameraBloc(mockRepo);
      },
      seed: () => const CapturedImagePreview(selected: photo, media: []),
      act: (bloc) => bloc.add(const CameraVisibilityChanged(visible: true)),
      verify: (_) {
        verify(() => mockRepo.pausePreview()).called(1);
        verifyNever(() => mockRepo.resumePreview());
      },
    );

    blocTest<CameraBloc, CameraState>(
      'hiding the app while recording saves the recording, then pauses',
      build: () {
        stubRecording();
        when(() => mockRepo.controller).thenReturn(mockController);
        return CameraBloc(mockRepo);
      },
      seed: () => const CameraReady(),
      act: (bloc) => bloc
        ..add(const VideoRecordingStarted())
        ..add(const CameraVisibilityChanged(visible: false)),
      expect: () => [
        isA<CameraRecording>(),
        isA<CameraReady>().having((s) => s.lastCaptured, 'lastCaptured', video),
      ],
      verify: (_) => verifyInOrder([
        () => mockRepo.startVideoRecording(),
        () => mockRepo.stopVideoRecording(),
        () => mockRepo.pausePreview(),
      ]),
    );

    blocTest<CameraBloc, CameraState>(
      'a gallery request queued behind a recording start finds it recording',
      build: () {
        stubRecording();
        when(() => mockRepo.controller).thenReturn(mockController);
        return CameraBloc(mockRepo);
      },
      seed: () => const CameraReady(lastCaptured: photo),
      act: (bloc) => bloc
        ..add(const VideoRecordingStarted())
        ..add(LastCaptureImageRequested()),
      expect: () => [isA<CameraRecording>()],
      verify: (_) {
        verifyNever(() => mockRepo.getAllStoredMedia());
        verifyNever(() => mockRepo.pausePreview());
      },
    );

    blocTest<CameraBloc, CameraState>(
      'a failed pause still opens the gallery',
      build: () {
        when(() => mockRepo.controller).thenReturn(mockController);
        when(() => mockRepo.getAllStoredMedia()).thenAnswer((_) async => []);
        when(() => mockRepo.pausePreview()).thenThrow(Exception('busy'));
        return CameraBloc(mockRepo);
      },
      seed: () => const CameraReady(lastCaptured: photo),
      act: (bloc) => bloc.add(LastCaptureImageRequested()),
      expect: () => [isA<CapturedImagePreview>()],
    );

    blocTest<CameraBloc, CameraState>(
      'does not pause or resume without a camera',
      build: () {
        when(() => mockRepo.controller).thenReturn(null);
        return CameraBloc(mockRepo);
      },
      seed: () => const CameraError('no camera'),
      act: (bloc) => bloc.add(const CameraVisibilityChanged(visible: false)),
      expect: () => [],
      verify: (_) {
        verifyNever(() => mockRepo.pausePreview());
        verifyNever(() => mockRepo.resumePreview());
      },
    );
  });

  // =========================================================================
  group('storage check while recording', () {
    const video = CapturedMedia.video('video.mp4');
    const interval = Duration(milliseconds: 10);

    setUp(() {
      when(
        () => mockRepo.getVideoAspectRatios(),
      ).thenAnswer((_) async => {CameraAspectRatio.ratio4x3});
      when(() => mockRepo.aspectRatio).thenReturn(CameraAspectRatio.ratio4x3);
      when(() => mockRepo.startVideoRecording()).thenAnswer((_) async {});
      when(() => mockRepo.stopVideoRecording()).thenAnswer((_) async => video);
    });

    blocTest<CameraBloc, CameraState>(
      'stops and saves the recording when storage runs low',
      build: () {
        when(() => mockRepo.isStorageLow()).thenAnswer((_) async => true);
        return CameraBloc(mockRepo, storageCheckInterval: interval);
      },
      seed: () => const CameraReady(),
      act: (bloc) => bloc.add(const VideoRecordingStarted()),
      wait: const Duration(milliseconds: 100),
      expect: () => [
        isA<CameraRecording>(),
        isA<CameraReady>()
            .having((s) => s.lastCaptured, 'lastCaptured', video)
            .having(
              (s) => s.notice,
              'notice',
              CameraNotice.recordingStoppedStorageFull,
            ),
      ],
      // The checks stop with the recording.
      verify: (_) {
        verify(() => mockRepo.isStorageLow()).called(1);
        verify(() => mockRepo.stopVideoRecording()).called(1);
      },
    );

    blocTest<CameraBloc, CameraState>(
      'keeps recording while there is enough storage',
      build: () {
        when(() => mockRepo.isStorageLow()).thenAnswer((_) async => false);
        return CameraBloc(mockRepo, storageCheckInterval: interval);
      },
      seed: () => const CameraReady(),
      act: (bloc) => bloc.add(const VideoRecordingStarted()),
      wait: const Duration(milliseconds: 100),
      expect: () => [isA<CameraRecording>()],
      verify: (_) {
        verify(() => mockRepo.isStorageLow()).called(greaterThanOrEqualTo(2));
        verifyNever(() => mockRepo.stopVideoRecording());
      },
    );

    blocTest<CameraBloc, CameraState>(
      'keeps recording when storage can not be checked',
      build: () {
        when(() => mockRepo.isStorageLow()).thenThrow(Exception('df failed'));
        return CameraBloc(mockRepo, storageCheckInterval: interval);
      },
      seed: () => const CameraReady(),
      act: (bloc) => bloc.add(const VideoRecordingStarted()),
      wait: const Duration(milliseconds: 50),
      expect: () => [isA<CameraRecording>()],
      verify: (_) => verifyNever(() => mockRepo.stopVideoRecording()),
    );

    blocTest<CameraBloc, CameraState>(
      'stops checking after the recording is stopped',
      build: () {
        when(() => mockRepo.isStorageLow()).thenAnswer((_) async => false);
        return CameraBloc(mockRepo, storageCheckInterval: interval);
      },
      seed: () => const CameraReady(),
      act: (bloc) => bloc
        ..add(const VideoRecordingStarted())
        ..add(const VideoRecordingStopped()),
      wait: const Duration(milliseconds: 50),
      expect: () => [isA<CameraRecording>(), isA<CameraReady>()],
      verify: (_) => verifyNever(() => mockRepo.isStorageLow()),
    );
  });

  // =========================================================================
  group('low storage notice', () {
    const photo = CapturedMedia.photo('photo.jpg');

    blocTest<CameraBloc, CameraState>(
      'a photo refused for low storage keeps the camera ready with a notice',
      build: () {
        when(() => mockRepo.controller).thenReturn(mockController);
        when(() => mockRepo.capture()).thenThrow(const LowStorageException());
        return CameraBloc(mockRepo);
      },
      seed: () => const CameraReady(lastCaptured: photo),
      act: (bloc) => bloc.add(CameraCaptureRequested()),
      expect: () => [
        isA<CameraCaptureInProgress>(),
        const CameraReady(
          lastCaptured: photo,
          notice: CameraNotice.storageFull,
        ),
      ],
    );

    blocTest<CameraBloc, CameraState>(
      'a recording refused for low storage shows a notice and restores the '
      'aspect ratio',
      build: () {
        when(
          () => mockRepo.getVideoAspectRatios(),
        ).thenAnswer((_) async => {CameraAspectRatio.ratio4x3});
        when(() => mockRepo.aspectRatio).thenReturn(CameraAspectRatio.ratio8x9);
        when(() => mockRepo.setAspectRatio(any())).thenAnswer((_) async {});
        when(
          () => mockRepo.startVideoRecording(),
        ).thenThrow(const LowStorageException());
        return CameraBloc(mockRepo);
      },
      seed: () => const CameraReady(lastCaptured: photo),
      act: (bloc) => bloc.add(const VideoRecordingStarted()),
      expect: () => [
        const CameraReady(
          lastCaptured: photo,
          notice: CameraNotice.storageFull,
        ),
      ],
      verify: (_) => verifyInOrder([
        () => mockRepo.setAspectRatio(CameraAspectRatio.ratio4x3),
        () => mockRepo.setAspectRatio(CameraAspectRatio.ratio8x9),
      ]),
    );

    blocTest<CameraBloc, CameraState>(
      'a second refused recording shows the notice again once it was shown',
      build: () {
        when(
          () => mockRepo.getVideoAspectRatios(),
        ).thenAnswer((_) async => {CameraAspectRatio.ratio4x3});
        when(() => mockRepo.aspectRatio).thenReturn(CameraAspectRatio.ratio4x3);
        when(
          () => mockRepo.startVideoRecording(),
        ).thenThrow(const LowStorageException());
        return CameraBloc(mockRepo);
      },
      seed: () => const CameraReady(lastCaptured: photo),
      act: (bloc) async {
        bloc.add(const VideoRecordingStarted());
        await Future<void>.delayed(Duration.zero);
        bloc.add(const CameraNoticeShown());
        await Future<void>.delayed(Duration.zero);
        bloc.add(const VideoRecordingStarted());
      },
      expect: () => [
        const CameraReady(
          lastCaptured: photo,
          notice: CameraNotice.storageFull,
        ),
        const CameraReady(lastCaptured: photo),
        const CameraReady(
          lastCaptured: photo,
          notice: CameraNotice.storageFull,
        ),
      ],
    );

    blocTest<CameraBloc, CameraState>(
      'CameraNoticeShown does nothing without a notice',
      build: () => CameraBloc(mockRepo),
      seed: () => const CameraReady(lastCaptured: photo),
      act: (bloc) => bloc.add(const CameraNoticeShown()),
      expect: () => [],
    );

    test('copyWith drops the notice', () {
      const ready = CameraReady(notice: CameraNotice.storageFull);
      expect(ready.copyWith(isSettingsOpen: true).notice, isNull);
    });
  });

  // =========================================================================
  group('close()', () {
    test(
      'calls repository.dispose() exactly once when bloc is closed',
      () async {
        final bloc = CameraBloc(mockRepo);
        await bloc.close();

        verify(() => mockRepo.dispose()).called(1);
      },
    );
  });
}
