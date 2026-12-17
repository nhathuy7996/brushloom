import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../services/exporter.dart';
import '../state/document.dart';
import '../widgets/common.dart';
import 'timelapse_renderer.dart';
import 'video_recorder.dart';

/// Preview and export the time-lapse of the current drawing.
class TimelapseScreen extends StatefulWidget {
  const TimelapseScreen({super.key, required this.doc});

  final DrawingDocument doc;

  @override
  State<TimelapseScreen> createState() => _TimelapseScreenState();
}

enum _Run { idle, playing, exporting, saving }

class _TimelapseScreenState extends State<TimelapseScreen> {
  TimelapseMode _mode = TimelapseMode.short30s;
  _Run _run = _Run.idle;
  int _runId = 0;
  double _progress = 0;
  String? _note;

  ui.Image? _image;
  final List<ui.Image> _retired = <ui.Image>[];

  @override
  void dispose() {
    _runId++; // stops a running loop
    _image?.dispose();
    for (final i in _retired) {
      i.dispose();
    }
    super.dispose();
  }

  static String _fmt(Duration d) {
    final m = d.inMinutes;
    final s = d.inSeconds % 60;
    return '$m:${s.toString().padLeft(2, '0')}';
  }

  /// Shows a new frame. The previous images are disposed a little later, once
  /// nothing on screen can still be drawing them.
  void _show(ui.Image img) {
    final old = _image;
    if (old != null) _retired.add(old);
    while (_retired.length > 2) {
      _retired.removeAt(0).dispose();
    }
    _image = img;
  }

  void _stop() => setState(() {
        _runId++;
        _run = _Run.idle;
      });

  Future<void> _start({required bool export}) async {
    final renderer = TimelapseRenderer(widget.doc, mode: _mode);
    if (renderer.isEmpty) return;

    VideoRecorder? recorder;
    if (export) {
      recorder = VideoRecorder.create();
      if (recorder == null) {
        _snack(VideoRecorder.unsupportedReason);
        return;
      }
    }

    final id = ++_runId;
    setState(() {
      _run = export ? _Run.exporting : _Run.playing;
      _progress = 0;
      _note = null;
    });

    var finished = false;
    try {
      await recorder?.start(width: renderer.outWidth, height: renderer.outHeight, fps: TimelapseRenderer.fps);
      final total = renderer.frameCount;
      final clock = Stopwatch()..start();
      Uint8List? lastBytes;
      var i = 0;

      // The web recorder timestamps frames by the clock, so it (and preview)
      // runs in real time; the iPad encoder timestamps by index and runs
      // as fast as it can.
      final paced = recorder == null || recorder.realtime;
      await for (final frame in renderer.frames()) {
        if (id != _runId || !mounted) {
          frame.image?.dispose();
          break;
        }
        final img = frame.image;
        if (img != null) {
          if (recorder != null) {
            final data = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
            if (data != null) lastBytes = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
          }
          _show(img);
        }
        if (paced) {
          final wait = (i * TimelapseRenderer.frameMs).round() - clock.elapsedMilliseconds;
          if (wait > 0) await Future<void>.delayed(Duration(milliseconds: wait));
        }
        if (id != _runId || !mounted) break;
        if (recorder != null && lastBytes != null) await recorder.addFrame(lastBytes);
        i++;
        if (paced || i % 3 == 0 || i == total) {
          setState(() => _progress = total == 0 ? 1 : i / total);
        }
      }

      if (recorder != null && id == _runId && mounted) {
        final planned = renderer.videoDuration.inMilliseconds;
        if (recorder.realtime && clock.elapsedMilliseconds > planned * 1.25) {
          _note = 'Máy xử lý không kịp nên video có thể dài hơn dự kiến một chút.';
        }
        setState(() => _run = _Run.saving);
        final video = await recorder.finish();
        finished = true;
        if (!mounted) return;
        final size = MediaQuery.sizeOf(context);
        await shareFile(
          video.bytes,
          mimeType: video.mimeType,
          extension: video.extension,
          origin: Rect.fromLTWH(size.width / 2 - 1, size.height - 80, 2, 2),
        );
        _snack('Đã xuất video ${video.extension.toUpperCase()} '
            '(${(video.bytes.length / 1024 / 1024).toStringAsFixed(1)} MB)');
      }
    } catch (e) {
      _snack('Lỗi khi tạo time-lapse: $e');
    } finally {
      if (!finished) recorder?.cancel();
      if (mounted && id == _runId) setState(() => _run = _Run.idle);
    }
  }

  void _snack(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  @override
  Widget build(BuildContext context) {
    final short = TimelapseRenderer(widget.doc, mode: TimelapseMode.short30s);
    final full = TimelapseRenderer(widget.doc, mode: TimelapseMode.full);
    final current = _mode == TimelapseMode.full ? full : short;
    final hiddenCount =
        widget.doc.layers.where((l) => widget.doc.isHiddenInTimelapse(l)).length;
    final busy = _run != _Run.idle;
    final probe = VideoRecorder.create();
    final canExport = probe != null;

    return Scaffold(
      backgroundColor: const Color(0xFF151517),
      appBar: AppBar(
        backgroundColor: const Color(0xFF151517),
        title: const Text('Time-lapse'),
      ),
      body: SafeArea(
        child: Column(
          children: <Widget>[
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Center(
                  child: current.isEmpty
                      ? const Text('Chưa có nét vẽ nào để dựng time-lapse.',
                          style: TextStyle(color: Colors.white70))
                      : AspectRatio(
                          aspectRatio: current.outWidth / current.outHeight,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: Colors.white,
                              boxShadow: const <BoxShadow>[BoxShadow(blurRadius: 16, color: Colors.black54)],
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: _image == null
                                ? const Center(
                                    child: Icon(Icons.play_circle_outline, size: 72, color: Colors.black26),
                                  )
                                : RawImage(image: _image, fit: BoxFit.contain),
                          ),
                        ),
                ),
              ),
            ),
            if (busy)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: LinearProgressIndicator(value: _run == _Run.saving ? null : _progress),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 20),
              child: Column(
                children: <Widget>[
                  SegmentedButton<TimelapseMode>(
                    segments: <ButtonSegment<TimelapseMode>>[
                      ButtonSegment<TimelapseMode>(
                        value: TimelapseMode.short30s,
                        icon: const Icon(Icons.bolt),
                        label: Text('30 giây (${_fmt(short.videoDuration)})'),
                      ),
                      ButtonSegment<TimelapseMode>(
                        value: TimelapseMode.full,
                        icon: const Icon(Icons.slow_motion_video),
                        label: Text('Đầy đủ (${_fmt(full.videoDuration)})'),
                      ),
                    ],
                    selected: <TimelapseMode>{_mode},
                    onSelectionChanged: busy ? null : (s) => setState(() => _mode = s.first),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    '${current.strokeCount} nét · video ${current.outWidth}×${current.outHeight}, '
                    '30 fps, dài ${_fmt(current.videoDuration)}'
                    '${hiddenCount > 0 ? ' · $hiddenCount lớp ẩn khỏi time-lapse' : ''}',
                    style: const TextStyle(color: Colors.white70, fontSize: 13),
                    textAlign: TextAlign.center,
                  ),
                  if (_note != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(_note!, style: const TextStyle(color: Colors.amberAccent, fontSize: 12)),
                    ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 12,
                    runSpacing: 8,
                    alignment: WrapAlignment.center,
                    children: <Widget>[
                      if (_run == _Run.playing || _run == _Run.exporting)
                        FilledButton.tonalIcon(
                          onPressed: _stop,
                          icon: const Icon(Icons.stop),
                          label: Text(_run == _Run.exporting ? 'Huỷ xuất' : 'Dừng'),
                        )
                      else
                        FilledButton.tonalIcon(
                          onPressed: busy || current.isEmpty ? null : () => _start(export: false),
                          icon: const Icon(Icons.play_arrow),
                          label: const Text('Xem'),
                        ),
                      Tooltip(
                        message: !canExport
                            ? VideoRecorder.unsupportedReason
                            : probe.realtime
                                ? 'Ghi theo thời gian thực, mất khoảng bằng độ dài video'
                                : 'Mã hoá H.264 MP4 ngay trên iPad, nhanh hơn độ dài video',
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(backgroundColor: kAccent, foregroundColor: Colors.black),
                          onPressed: busy || current.isEmpty || !canExport ? null : () => _start(export: true),
                          icon: const Icon(Icons.movie_creation_outlined),
                          label: Text(_run == _Run.saving ? 'Đang đóng gói…' : 'Xuất video'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
