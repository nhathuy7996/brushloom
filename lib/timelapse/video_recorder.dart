import 'dart:typed_data';

import 'video_recorder_stub.dart' if (dart.library.js_interop) 'video_recorder_web.dart' as impl;

/// The encoded video.
class RecordedVideo {
  const RecordedVideo(this.bytes, this.mimeType);

  final Uint8List bytes;
  final String mimeType;

  String get extension => mimeType.contains('mp4') ? 'mp4' : 'webm';
}

/// Encodes RGBA frames into a video file.
///
/// The web version records a canvas with the browser's MediaRecorder (Safari
/// on iPad makes an H.264 MP4). Recording is real time: the caller must feed
/// frames at the video frame rate.
abstract class VideoRecorder {
  /// Null when this platform cannot encode video (yet).
  static VideoRecorder? create() => impl.createVideoRecorder();

  /// Human readable reason when [create] returns null.
  static String get unsupportedReason => impl.unsupportedReason;

  Future<void> start({required int width, required int height, required int fps});

  /// RGBA pixels of exactly width x height.
  void addFrame(Uint8List rgba);

  Future<RecordedVideo> finish();

  /// Abort and free resources.
  void cancel();
}
