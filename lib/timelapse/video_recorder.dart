import 'dart:typed_data';

import 'video_recorder_stub.dart'
    if (dart.library.js_interop) 'video_recorder_web.dart'
    if (dart.library.io) 'video_recorder_native.dart' as impl;

/// The encoded video.
class RecordedVideo {
  const RecordedVideo(this.bytes, this.mimeType);

  final Uint8List bytes;
  final String mimeType;

  String get extension => mimeType.contains('mp4') ? 'mp4' : 'webm';
}

/// Encodes RGBA frames into a video file.
///
/// * iPad app: AVAssetWriter, H.264 MP4, as fast as the device encodes.
/// * Web: the browser's MediaRecorder on a canvas (Safari makes an MP4). That
///   is real time: the caller must feed frames at the video frame rate.
abstract class VideoRecorder {
  /// Null when this platform cannot encode video (yet).
  static VideoRecorder? create() => impl.createVideoRecorder();

  /// Human readable reason when [create] returns null.
  static String get unsupportedReason => impl.unsupportedReason;

  /// True when frames must be fed at the video frame rate (web).
  bool get realtime;

  Future<void> start({required int width, required int height, required int fps});

  /// RGBA pixels of exactly width x height.
  Future<void> addFrame(Uint8List rgba);

  Future<RecordedVideo> finish();

  /// Abort and free resources.
  void cancel();
}
