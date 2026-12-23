import 'dart:io';

import 'package:flutter/material.dart';
import 'package:mechanix_camera/l10n/app_localizations.dart';
import 'package:video_player/video_player.dart';

/// Plays the video at [path] when shown. Tap to pause or play; drag the bar
/// to seek.
class VideoPlayback extends StatefulWidget {
  const VideoPlayback({super.key, required this.path, this.bottomInset = 0});

  final String path;

  /// Space to keep free below the controls (e.g. for the gallery strip).
  final double bottomInset;

  @override
  State<VideoPlayback> createState() => _VideoPlaybackState();
}

class _VideoPlaybackState extends State<VideoPlayback> {
  late final VideoPlayerController _controller = VideoPlayerController.file(
    File(widget.path),
  );

  @override
  void initState() {
    super.initState();
    _controller.initialize().then(
      (_) {
        if (!mounted) return;
        setState(() {});
        _controller.play();
      },
      onError: (_) {
        if (mounted) setState(() {});
      },
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  bool _atEnd(VideoPlayerValue value) =>
      value.duration > Duration.zero && value.position >= value.duration;

  Future<void> _togglePlay() async {
    final value = _controller.value;
    if (value.isPlaying) {
      await _controller.pause();
      return;
    }
    if (_atEnd(value)) {
      await _controller.seekTo(Duration.zero);
    }
    await _controller.play();
  }

  static String _format(Duration duration) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(duration.inMinutes)}:${two(duration.inSeconds.remainder(60))}';
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<VideoPlayerValue>(
      valueListenable: _controller,
      builder: (context, value, _) {
        if (value.hasError) {
          return Center(
            child: Text(AppLocalizations.of(context)!.videoPlaybackFailed),
          );
        }
        if (!value.isInitialized) {
          return const Center(child: CircularProgressIndicator());
        }

        final textStyle = Theme.of(context).textTheme.bodyMedium?.copyWith(
          fontFeatures: const [FontFeature.tabularFigures()],
        );

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _togglePlay,
          child: Stack(
            children: [
              Center(
                child: AspectRatio(
                  aspectRatio: value.aspectRatio,
                  child: VideoPlayer(_controller),
                ),
              ),
              if (!value.isPlaying)
                const Center(
                  child: Icon(
                    Icons.play_circle_fill,
                    size: 72,
                    color: Colors.white70,
                  ),
                ),
              Positioned(
                left: 16,
                right: 16,
                bottom: widget.bottomInset + 8,
                child: Row(
                  children: [
                    Text(_format(value.position), style: textStyle),
                    const SizedBox(width: 12),
                    Expanded(
                      child: VideoProgressIndicator(
                        _controller,
                        allowScrubbing: true,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text(_format(value.duration), style: textStyle),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
