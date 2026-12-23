import 'dart:convert';
import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:mechanix_camera/features/camera/data/camera_repository.dart';
import 'package:mechanix_camera/features/camera/presentation/screen/camera_screen.dart';
import 'package:mechanix_camera/features/camera/presentation/widgets/camera/capture_button.dart';
import 'package:mechanix_camera/features/camera/presentation/widgets/camera/capture_image_button.dart';
import 'package:mechanix_camera/features/camera/presentation/widgets/captured_image/captured_image.dart';
import 'package:mocktail/mocktail.dart';

import 'helpers/test_app_wrapper.dart';

class MockCameraRepository extends Mock implements CameraRepository {}

class MockCameraController extends Mock implements CameraController {}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    registerFallbackValue(FocusMode.auto);
    registerFallbackValue(ExposureMode.auto);
  });

  group('Camera App Integration Test', () {
    late MockCameraRepository mockRepo;
    late MockCameraController mockController;

    setUp(() {
      mockRepo = MockCameraRepository();
      mockController = MockCameraController();

      // Stub repository methods
      when(() => mockRepo.initialize()).thenAnswer((_) async => mockController);
      when(() => mockRepo.controller).thenReturn(mockController);
      when(() => mockRepo.dispose()).thenAnswer((_) async {});
      when(() => mockRepo.getAllStoredMedia()).thenAnswer((_) async => []);
      when(
        () => mockRepo.aspectRatioChanges,
      ).thenAnswer((_) => const Stream.empty());
      when(() => mockRepo.setFocusMode(any())).thenAnswer((_) async {});
      when(() => mockRepo.setExposureMode(any())).thenAnswer((_) async {});

      // Stub controller properties used in UI
      const controllerValue = CameraValue(
        isInitialized: true,
        errorDescription: null,
        previewSize: Size(1920, 1080),
        isRecordingVideo: false,
        isTakingPicture: false,
        isStreamingImages: false,
        isRecordingPaused: false,
        flashMode: FlashMode.off,
        exposureMode: ExposureMode.auto,
        focusMode: FocusMode.auto,
        deviceOrientation: DeviceOrientation.portraitUp,
        lockedCaptureOrientation: null,
        exposurePointSupported: true,
        focusPointSupported: true,
        description: CameraDescription(
          name: '0',
          lensDirection: CameraLensDirection.back,
          sensorOrientation: 0,
        ),
      );
      when(() => mockController.value).thenReturn(controllerValue);
      when(() => mockController.buildPreview()).thenReturn(Container());
      when(() => mockController.getMaxExposureOffset()).thenAnswer((_) async => 2.0);
      when(() => mockController.getMinExposureOffset()).thenAnswer((_) async => -2.0);
      when(() => mockController.getMaxZoomLevel()).thenAnswer((_) async => 8.0);
      when(() => mockController.getMinZoomLevel()).thenAnswer((_) async => 1.0);
    });

    testWidgets('Capture image and navigate to preview flow', (tester) async {
      final tempDir = Directory.systemTemp;
      final dummyFile = File('${tempDir.path}/test_image.jpg');
      await dummyFile.create(recursive: true);
      final bytes = base64Decode(
        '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',
      );
      await dummyFile.writeAsBytes(bytes);

      // 1. Start the app with the mock repository
      // await tester.pumpWidget(CameraApp(repository: mockRepo));
      await tester.pumpWidget(
        TestAppWrapper(repository: mockRepo, child: const CameraScreen()),
      );
      // await tester.pumpWidget(const CameraApp());

      // Wait for camera initialization to complete
      await tester.pumpAndSettle(const Duration(seconds: 2));

      // 2. Verify we are on the CameraScreen
      expect(find.byType(CaptureButton), findsOneWidget);

      // 3. Stub capture to return the path to our real dummy file
      final dummyPath = dummyFile.path;
      when(() => mockRepo.capture()).thenAnswer((_) async => dummyPath);

      // 4. Tap the capture button
      await tester.tap(find.byType(CaptureButton));
      await tester.pumpAndSettle();

      // 5. Verify the thumbnail button now shows the captured image
      expect(find.byType(CapturedImageButton), findsOneWidget);

      // 6. Tap the thumbnail button to go to the captured image screen
      await tester.tap(find.byType(CapturedImageButton));
      await tester.pumpAndSettle();

      // 7. Verify we are on the CapturedImageScreen
      expect(find.byType(CapturedImage), findsOneWidget);
    });
  });
}
