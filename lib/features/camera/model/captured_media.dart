import 'package:equatable/equatable.dart';

/// A photo or video the camera saved.
class CapturedMedia extends Equatable {
  const CapturedMedia.photo(this.path) : thumbnailPath = path, isVideo = false;

  const CapturedMedia.video(this.path, {this.thumbnailPath}) : isVideo = true;

  final String path;
  final bool isVideo;

  /// Image to show for this item: the photo itself, or the video's first
  /// frame (null if the video has none).
  final String? thumbnailPath;

  @override
  List<Object?> get props => [path, isVideo, thumbnailPath];
}
