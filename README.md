# Mechanix Camera

A camera application built for the Mechanix ecosystem using `flutter-elinux` and the `camera_elinux` plugin.

## Features

- Capture images
- Zoom control support
- Focus control support
- Exposure control support
- Captured image preview
- Save captured images locally
- Unit tests
- BLoC tests
- Integration tests

## Getting Started

### Prerequisites

Make sure the following are installed:

- flutter
- flutter-elinux
- eLinux compatible environment/device
- Camera device access

## Installation

Clone the repository:

```bash
git clone https://github.com/mecha-org/mechanix-camera.git
cd mechanix-camera
```

Install dependencies:

```bash
flutter-elinux pub get
```

## camera_elinux Dependency

This project uses the eLinux camera plugin from Git:

```yaml
camera_elinux:
  git:
    url: https://github.com/ojas-mecha/flutter-elinux-plugins.git
    path: packages/camera
    ref: main
```

## Run the Application

### Run on eLinux

```bash
flutter-elinux run
```

## Testing

### Run Unit & BLoC Tests

```bash
flutter-elinux test
```

### Run Integration Tests

```bash
flutter-elinux test integration_test/<test-file-name>
```

## Camera pipeline
IMX219 sensor (RAW10 Bayer)
   │ MIPI CSI-2
   ▼
ISP (rkisp1): debayer, AWB/AE, scale to 1280×960, output NV12
   │ DMA writes the frame into a DMA-BUF        ← the frame's only home in memory
   ▼
libcamera 0.8 + IPA (3A tuning)  ──►  libcamerasrc
   │ GstBuffer that wraps the DMA-BUF (a file descriptor, not pixels)
   ▼
tee ──► fakesink (handoff): keep a ref to the newest frame, tell Flutter "new frame"
 │                                  (CPU work: a pointer swap)
 └──► [only while recording] queue → valve → v4l2slh264enc → h264parse → mp4mux → file
   ▼
Flutter render thread, texture callback (Flutter's own EGL/GL context)
   1. DMA-BUF  → EGLImage (NV12)          ← zero copy, cached per libcamera buffer
   2. bind as GL_TEXTURE_EXTERNAL_OES     ← GPU reads camera memory directly
   3. draw 1 quad into an RGBA texture    ← GPU does NV12 → RGBA
   4. that texture as an EGLImage → Flutter
   ▼
Flutter composites it (RotatedBox, crop-to-fill) → Smithay compositor → panel