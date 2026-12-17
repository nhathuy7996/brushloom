import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import 'video_recorder.dart';

const List<String> _mimeCandidates = <String>[
  'video/mp4;codecs=avc1',
  'video/mp4',
  'video/webm;codecs=vp9',
  'video/webm;codecs=vp8',
  'video/webm',
];

String? _pickMime() {
  for (final m in _mimeCandidates) {
    if (web.MediaRecorder.isTypeSupported(m)) return m;
  }
  return null;
}

VideoRecorder? createVideoRecorder() {
  try {
    return _pickMime() == null ? null : _WebVideoRecorder();
  } catch (_) {
    return null; // MediaRecorder missing entirely
  }
}

const String unsupportedReason = 'Trình duyệt này không hỗ trợ ghi video (MediaRecorder).';

class _WebVideoRecorder implements VideoRecorder {
  web.HTMLCanvasElement? _canvas;
  web.CanvasRenderingContext2D? _ctx;
  web.MediaRecorder? _recorder;
  final List<web.Blob> _chunks = <web.Blob>[];
  final Completer<void> _stopped = Completer<void>();
  String _mime = 'video/mp4';
  int _width = 0;
  int _height = 0;

  @override
  Future<void> start({required int width, required int height, required int fps}) async {
    _width = width;
    _height = height;
    _mime = _pickMime() ?? _mime;

    final canvas = web.document.createElement('canvas') as web.HTMLCanvasElement
      ..width = width
      ..height = height;
    // Safari only captures canvases that are in the page; keep it invisible.
    canvas.style
      ..position = 'fixed'
      ..left = '0'
      ..top = '0'
      ..width = '2px'
      ..height = '2px'
      ..opacity = '0.01'
      ..pointerEvents = 'none';
    web.document.body!.append(canvas);
    _canvas = canvas;
    final ctx = canvas.getContext('2d') as web.CanvasRenderingContext2D;
    _ctx = ctx;
    ctx.fillStyle = 'white'.toJS;
    ctx.fillRect(0, 0, width, height);

    final stream = canvas.captureStream(fps);
    final recorder = web.MediaRecorder(
      stream,
      web.MediaRecorderOptions(mimeType: _mime, videoBitsPerSecond: 8000000),
    );
    recorder.ondataavailable = ((web.BlobEvent e) {
      if (e.data.size > 0) _chunks.add(e.data);
    }).toJS;
    recorder.onstop = ((web.Event _) {
      if (!_stopped.isCompleted) _stopped.complete();
    }).toJS;
    recorder.start(1000);
    _recorder = recorder;
  }

  @override
  bool get realtime => true;

  @override
  Future<void> addFrame(Uint8List rgba) async {
    final ctx = _ctx;
    if (ctx == null) return;
    final clamped = Uint8ClampedList.view(rgba.buffer, rgba.offsetInBytes, _width * _height * 4);
    ctx.putImageData(web.ImageData(clamped.toJS, _width, _height.toJS), 0, 0);
  }

  @override
  Future<RecordedVideo> finish() async {
    final recorder = _recorder;
    if (recorder == null) throw StateError('Recorder was not started');
    final mime = recorder.mimeType.isNotEmpty ? recorder.mimeType : _mime;
    recorder.stop();
    await _stopped.future.timeout(const Duration(seconds: 10), onTimeout: () {});
    final blob = web.Blob(_chunks.toJS, web.BlobPropertyBag(type: mime));
    final buffer = await blob.arrayBuffer().toDart;
    _cleanup();
    return RecordedVideo(buffer.toDart.asUint8List(), mime);
  }

  @override
  void cancel() {
    try {
      if (_recorder?.state == 'recording') _recorder?.stop();
    } catch (_) {}
    _cleanup();
  }

  void _cleanup() {
    _canvas?.remove();
    _canvas = null;
    _ctx = null;
    _recorder = null;
    _chunks.clear();
  }
}
