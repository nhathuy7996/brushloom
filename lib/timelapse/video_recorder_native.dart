import 'dart:io';

import 'package:flutter/services.dart';

import 'video_recorder.dart';
import '../l10n/l10n.dart';

const MethodChannel _channel = MethodChannel('brushloom/native');

VideoRecorder? createVideoRecorder() => Platform.isIOS ? _NativeVideoRecorder() : null;

String get unsupportedReason => tr.videoUnsupportedNative;

/// H.264 MP4 through AVAssetWriter (ios/Runner/AppDelegate.swift). Frames are
/// timestamped by index, so the video is made as fast as the iPad can encode.
class _NativeVideoRecorder implements VideoRecorder {
  bool _started = false;

  @override
  bool get realtime => false;

  @override
  Future<void> start({required int width, required int height, required int fps}) async {
    await _channel.invokeMethod<void>('videoStart', <String, Object>{'width': width, 'height': height, 'fps': fps});
    _started = true;
  }

  @override
  Future<void> addFrame(Uint8List rgba) =>
      _channel.invokeMethod<void>('videoFrame', <String, Object>{'rgba': rgba});

  @override
  Future<RecordedVideo> finish() async {
    final path = await _channel.invokeMethod<String>('videoFinish');
    _started = false;
    if (path == null) throw StateError(tr.videoCreateFailed);
    final file = File(path);
    final bytes = await file.readAsBytes();
    try {
      await file.delete();
    } catch (_) {}
    return RecordedVideo(bytes, 'video/mp4');
  }

  @override
  void cancel() {
    if (_started) _channel.invokeMethod<void>('videoCancel');
    _started = false;
  }
}
