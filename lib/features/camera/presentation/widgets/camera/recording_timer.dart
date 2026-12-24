import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:mechanix_camera/core/utils/app_colors.dart';
import 'package:mechanix_camera/features/camera/bloc/camera_bloc.dart';

/// How long the current recording has run, shown while recording.
class RecordingTimer extends StatelessWidget {
  const RecordingTimer({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocSelector<CameraBloc, CameraState, DateTime?>(
      selector: (state) => state is CameraRecording ? state.startedAt : null,
      builder: (context, startedAt) => startedAt == null
          ? const SizedBox.shrink()
          : _Elapsed(key: ValueKey(startedAt), startedAt: startedAt),
    );
  }
}

class _Elapsed extends StatefulWidget {
  const _Elapsed({super.key, required this.startedAt});

  final DateTime startedAt;

  @override
  State<_Elapsed> createState() => _ElapsedState();
}

class _ElapsedState extends State<_Elapsed> {
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    _scheduleTick();
  }

  /// Wakes up when the shown second changes, and not in between.
  void _scheduleTick() {
    final elapsed = DateTime.now().difference(widget.startedAt);
    final untilNextSecond = 1000 - elapsed.inMilliseconds.remainder(1000);
    _ticker = Timer(Duration(milliseconds: untilNextSecond), () {
      setState(() {});
      _scheduleTick();
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  static String _format(Duration elapsed) {
    String two(int n) => n.toString().padLeft(2, '0');
    final minutes = two(elapsed.inMinutes.remainder(60));
    final seconds = two(elapsed.inSeconds.remainder(60));
    return elapsed.inHours > 0
        ? '${elapsed.inHours}:$minutes:$seconds'
        : '$minutes:$seconds';
  }

  @override
  Widget build(BuildContext context) {
    final elapsed = DateTime.now().difference(widget.startedAt);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.recordingColor,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        _format(elapsed),
        style: Theme.of(context).textTheme.titleMedium?.copyWith(
          color: Colors.white,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}
