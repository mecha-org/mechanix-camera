import 'package:equatable/equatable.dart';

/// A photo or video the camera saved.
class CapturedMedia extends Equatable {
  const CapturedMedia.photo(this.path) : thumbnailPath = path, isVideo = false;

  const CapturedMedia.video(this.path, {this.thumbnailPath}) : isVideo = true;

  final String path;
  final bool isVideo;

  /// Image to show for this item: the photo itself, or where the video's
  /// first frame is kept (the file may be missing, e.g. if the camera could
  /// not write it).
  final String? thumbnailPath;

  @override
  List<Object?> get props => [path, isVideo, thumbnailPath];
}
