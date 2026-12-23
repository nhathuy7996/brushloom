import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../l10n/l10n.dart';
import '../services/app_settings.dart';
import '../services/exporter.dart';
import '../state/document.dart';
import '../widgets/common.dart';
import 'timelapse_renderer.dart';
import 'timelapse_style.dart';
import 'video_recorder.dart';

/// Preview, edit (frame, follow-cam, trim, speed, watermark) and export the
/// time-lapse of the current drawing.
class TimelapseScreen extends StatefulWidget {
  const TimelapseScreen({super.key, required this.doc, this.settings, this.name});

  final DrawingDocument doc;

  /// Remembers the watermark and frame between videos; defaults otherwise.
  final AppSettings? settings;

  /// Used for the exported file name.
  final String? name;

  @override
  State<TimelapseScreen> createState() => _TimelapseScreenState();
}

enum _Run { idle, playing, exporting, saving }

class _TimelapseScreenState extends State<TimelapseScreen> {
  late final AppSettings _settings = widget.settings ?? AppSettings.memory();
  TimelapseMode _mode = TimelapseMode.short30s;
  TimelapseEdit _edit = TimelapseEdit();
  _Run _run = _Run.idle;
  int _runId = 0;
  double _progress = 0;
  String? _note;

  /// Marker on the timeline (0..1): follows playback, or set by a tap.
  double _marker = 0;
  int _segment = 0;

  int? _signatureLayerId;
  ui.Image? _signature;
  late final TextEditingController _text = TextEditingController(text: _settings.watermarkText);

  ui.Image? _image;
  final List<ui.Image> _retired = <ui.Image>[];

  @override
  void dispose() {
    _runId++; // stops a running loop
    _image?.dispose();
    for (final i in _retired) {
      i.dispose();
    }
    _signature?.dispose();
    _text.dispose();
    super.dispose();
  }

  static String _fmt(Duration d) {
    final m = d.inMinutes;
    final s = d.inSeconds % 60;
    return '$m:${s.toString().padLeft(2, '0')}';
  }

  Watermark get _watermark => Watermark(
        text: _settings.watermarkText,
        signature: _signature,
        corner: _settings.watermarkCorner,
        opacity: _settings.watermarkOpacity,
      );

  TimelapseRenderer _renderer([TimelapseMode? mode]) => TimelapseRenderer(
        widget.doc,
        mode: mode ?? _mode,
        format: _settings.timelapseFormat,
        followCamera: _settings.followCamera,
        edit: _edit,
        watermark: _watermark,
      );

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

  /// Any change to the look stops the preview, which showed the old one.
  void _changed(VoidCallback f) {
    setState(() {
      if (_run == _Run.playing) {
        _runId++;
        _run = _Run.idle;
      }
      f();
    });
  }

  Future<void> _start({required bool export}) async {
    final renderer = _renderer();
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
          if (wait > 0) {
            await Future<void>.delayed(Duration(milliseconds: wait));
          } else {
            // Behind the clock (a 30-second cut packs many strokes into each
            // frame): still let a frame be drawn, so the GPU and the memory
            // of the images already shown keep up instead of piling up.
            await SchedulerBinding.instance.endOfFrame;
          }
        }
        if (id != _runId || !mounted) break;
        if (recorder != null && lastBytes != null) await recorder.addFrame(lastBytes);
        i++;
        if (paced || i % 3 == 0 || i == total) {
          setState(() {
            _progress = total == 0 ? 1 : i / total;
            _marker = frame.position;
          });
        }
      }

      if (recorder != null && id == _runId && mounted) {
        final planned = renderer.videoDuration.inMilliseconds;
        if (recorder.realtime && clock.elapsedMilliseconds > planned * 1.25) {
          _note = context.l10n.tlSlow;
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
          fileName: widget.name == null ? null : '${widget.name} time-lapse',
          origin: Rect.fromLTWH(size.width / 2 - 1, size.height - 80, 2, 2),
        );
        _snack(context.l10n.videoExported(
            video.extension.toUpperCase(), (video.bytes.length / 1024 / 1024).toStringAsFixed(1)));
      }
    } catch (e) {
      if (mounted) _snack(context.l10n.timelapseFailed('$e'));
    } finally {
      if (!finished) recorder?.cancel();
      if (mounted && id == _runId) setState(() => _run = _Run.idle);
    }
  }

  void _snack(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  /// Crops a layer to its drawn pixels, to stamp it as a signature.
  Future<void> _pickSignature(int? layerId) async {
    final old = _signature;
    if (layerId == null) {
      _changed(() {
        _signatureLayerId = null;
        _signature = null;
      });
      old?.dispose();
      return;
    }
    final layer = widget.doc.layers.firstWhere((l) => l.id == layerId);
    final cropped = await cropToContent(layer.image);
    if (!mounted) {
      cropped?.dispose();
      return;
    }
    if (cropped == null) {
      _snack(context.l10n.signatureEmpty);
      return;
    }
    _changed(() {
      _signatureLayerId = layerId;
      _signature = cropped;
    });
    old?.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final short = _renderer(TimelapseMode.short30s);
    final full = _renderer(TimelapseMode.full);
    final current = _mode == TimelapseMode.full ? full : short;
    final hiddenCount = widget.doc.layers.where((x) => widget.doc.isHiddenInTimelapse(x)).length;
    final busy = _run != _Run.idle;
    final probe = VideoRecorder.create();
    final canExport = probe != null;

    final preview = Column(
      children: <Widget>[
        Expanded(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Center(
              child: current.isEmpty
                  ? Text(l.noStrokesYet, style: const TextStyle(color: Colors.white70))
                  : AspectRatio(
                      aspectRatio: current.outWidth / current.outHeight,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: _settings.timelapseFormat == TimelapseFormat.original && !_settings.followCamera
                              ? Colors.white
                              : const Color(0xFF1C1C1E),
                          boxShadow: const <BoxShadow>[BoxShadow(blurRadius: 16, color: Colors.black54)],
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: _image == null
                            ? const Center(child: Icon(Icons.play_circle_outline, size: 72, color: Colors.black26))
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
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
          child: Text(
            l.timelapseInfo(current.strokeCount, current.outWidth, current.outHeight, _fmt(current.videoDuration)) +
                (hiddenCount > 0 ? ' · ${l.hiddenLayersInfo(hiddenCount)}' : ''),
            style: const TextStyle(color: Colors.white70, fontSize: 13),
            textAlign: TextAlign.center,
          ),
        ),
        if (_note != null)
          Text(_note!, style: const TextStyle(color: Colors.amberAccent, fontSize: 12)),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
          child: Wrap(
            spacing: 12,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: <Widget>[
              if (_run == _Run.playing || _run == _Run.exporting)
                FilledButton.tonalIcon(
                  onPressed: _stop,
                  icon: const Icon(Icons.stop),
                  label: Text(_run == _Run.exporting ? l.cancelExport : l.stop),
                )
              else
                FilledButton.tonalIcon(
                  onPressed: busy || current.isEmpty ? null : () => _start(export: false),
                  icon: const Icon(Icons.play_arrow),
                  label: Text(l.play),
                ),
              Tooltip(
                message: !canExport
                    ? VideoRecorder.unsupportedReason
                    : probe.realtime
                        ? l.exportRealtimeHint
                        : l.exportNativeHint,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: kAccent, foregroundColor: Colors.black),
                  onPressed: busy || current.isEmpty || !canExport ? null : () => _start(export: true),
                  icon: const Icon(Icons.movie_creation_outlined),
                  label: Text(_run == _Run.saving ? l.packaging : l.exportVideo),
                ),
              ),
            ],
          ),
        ),
      ],
    );

    final controls = _controls(l, short, full, busy && _run != _Run.playing);

    return Scaffold(
      backgroundColor: const Color(0xFF151517),
      appBar: AppBar(backgroundColor: const Color(0xFF151517), title: const Text('Time-lapse')),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, box) => box.maxWidth >= 760
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Expanded(child: preview),
                    SizedBox(
                      width: 380,
                      child: Material(
                        color: const Color(0xFF1C1C1E),
                        child: SingleChildScrollView(padding: const EdgeInsets.all(18), child: controls),
                      ),
                    ),
                  ],
                )
              : Column(
                  children: <Widget>[
                    SizedBox(height: box.maxHeight * 0.5, child: preview),
                    Expanded(
                      child: SingleChildScrollView(padding: const EdgeInsets.all(18), child: controls),
                    ),
                  ],
                ),
        ),
      ),
    );
  }

  Widget _section(String title) => Padding(
        padding: const EdgeInsets.only(top: 18, bottom: 8),
        child: Text(title, style: const TextStyle(fontWeight: FontWeight.w600, color: Colors.white)),
      );

  Widget _controls(AppLocalizations l, TimelapseRenderer short, TimelapseRenderer full, bool locked) {
    final format = _settings.timelapseFormat;
    final layers = widget.doc.layers.reversed.toList(); // top first
    if (_signatureLayerId != null && !layers.any((x) => x.id == _signatureLayerId)) _signatureLayerId = null;

    return AbsorbPointer(
      absorbing: locked,
      child: Opacity(
        opacity: locked ? 0.5 : 1,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            _section(l.tlLength),
            SegmentedButton<TimelapseMode>(
              segments: <ButtonSegment<TimelapseMode>>[
                ButtonSegment<TimelapseMode>(
                  value: TimelapseMode.short30s,
                  icon: const Icon(Icons.bolt),
                  label: Text(l.mode30s(_fmt(short.videoDuration))),
                ),
                ButtonSegment<TimelapseMode>(
                  value: TimelapseMode.full,
                  icon: const Icon(Icons.slow_motion_video),
                  label: Text(l.modeFull(_fmt(full.videoDuration))),
                ),
              ],
              selected: <TimelapseMode>{_mode},
              onSelectionChanged: (s) => _changed(() => _mode = s.first),
            ),
            _section(l.tlFormat),
            SegmentedButton<TimelapseFormat>(
              segments: <ButtonSegment<TimelapseFormat>>[
                ButtonSegment<TimelapseFormat>(value: TimelapseFormat.original, label: Text(l.fmtOriginal)),
                ButtonSegment<TimelapseFormat>(
                  value: TimelapseFormat.portrait,
                  icon: const Icon(Icons.stay_current_portrait, size: 18),
                  label: Text(l.fmtPortrait),
                  tooltip: l.fmtPortraitHint,
                ),
                ButtonSegment<TimelapseFormat>(value: TimelapseFormat.square, label: Text(l.fmtSquare)),
              ],
              selected: <TimelapseFormat>{format},
              onSelectionChanged: (s) => _changed(() => _settings.setTimelapseFormat(
                    s.first,
                    // A tall frame of a wide canvas is mostly empty without it.
                    followCamera: s.first == TimelapseFormat.original ? null : true,
                  )),
            ),
            const SizedBox(height: 6),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(l.followCam),
              subtitle: Text(l.followCamHint, style: const TextStyle(fontSize: 12, color: Colors.white54)),
              value: _settings.followCamera,
              onChanged: (v) => _changed(() => _settings.setFollowCamera(v)),
            ),
            _section(l.trimAndSpeed),
            _TimelineEditor(
              edit: _edit,
              marker: _marker,
              selected: _segment,
              contentMs: (_mode == TimelapseMode.full ? full : short).contentDuration.inMilliseconds.toDouble(),
              onTrim: (a, b) => _changed(() => _edit = _edit.trimmed(a, b)),
              onTap: (f) => setState(() {
                _marker = f;
                _segment = _edit.segmentAt(f);
              }),
            ),
            const SizedBox(height: 4),
            Text(l.trimHint, style: const TextStyle(fontSize: 12, color: Colors.white54)),
            const SizedBox(height: 10),
            Text(
              l.segmentInfo(_segment + 1, _edit.speeds.length),
              style: const TextStyle(color: Colors.white70, fontSize: 13),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: <Widget>[
                for (final s in TimelapseEdit.speedChoices)
                  ChoiceChip(
                    label: Text(_speedLabel(s)),
                    selected: _edit.speeds[_segment.clamp(0, _edit.speeds.length - 1)] == s,
                    onSelected: (_) => _changed(() => _edit = _edit.withSpeed(_segment, s)),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: <Widget>[
                OutlinedButton.icon(
                  onPressed: _edit.splitAt(_marker) == null
                      ? null
                      : () => _changed(() {
                            _edit = _edit.splitAt(_marker)!;
                            _segment = _edit.segmentAt(_marker);
                          }),
                  icon: const Icon(Icons.content_cut, size: 18),
                  label: Text(l.splitHere),
                ),
                OutlinedButton(
                  onPressed: _segment < _edit.splits.length
                      ? () => _changed(() => _edit = _edit.mergeWithNext(_segment))
                      : null,
                  child: Text(l.mergeNext),
                ),
                TextButton(
                  onPressed: _edit.isPlain && _edit.splits.isEmpty
                      ? null
                      : () => _changed(() {
                            _edit = TimelapseEdit();
                            _segment = 0;
                          }),
                  child: Text(l.resetEdit),
                ),
              ],
            ),
            _section(l.watermarkSection),
            TextField(
              controller: _text,
              decoration: InputDecoration(labelText: l.watermarkTextLabel, isDense: true),
              onChanged: (v) => _changed(() => _settings.setWatermark(text: v)),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<int?>(
              initialValue: _signatureLayerId,
              isExpanded: true,
              decoration: InputDecoration(labelText: l.signatureLayer, isDense: true),
              items: <DropdownMenuItem<int?>>[
                DropdownMenuItem<int?>(child: Text(l.signatureNone)),
                for (final x in layers) DropdownMenuItem<int?>(value: x.id, child: Text(x.name)),
              ],
              onChanged: _pickSignature,
            ),
            const SizedBox(height: 4),
            Text(l.signatureHint, style: const TextStyle(fontSize: 12, color: Colors.white54)),
            const SizedBox(height: 12),
            Row(
              children: <Widget>[
                Text(l.watermarkCorner, style: const TextStyle(color: Colors.white70)),
                const SizedBox(width: 12),
                for (final (corner, icon) in <(WatermarkCorner, IconData)>[
                  (WatermarkCorner.topLeft, Icons.north_west),
                  (WatermarkCorner.topRight, Icons.north_east),
                  (WatermarkCorner.bottomLeft, Icons.south_west),
                  (WatermarkCorner.bottomRight, Icons.south_east),
                ])
                  IconButton(
                    isSelected: _settings.watermarkCorner == corner,
                    icon: Icon(icon, size: 20),
                    selectedIcon: Icon(icon, size: 20, color: kAccent),
                    onPressed: () => _changed(() => _settings.setWatermark(corner: corner)),
                  ),
              ],
            ),
            Text(l.watermarkOpacity((_settings.watermarkOpacity * 100).round()),
                style: const TextStyle(color: Colors.white70)),
            Slider(
              value: _settings.watermarkOpacity,
              min: 0.1,
              onChanged: (v) => _changed(() => _settings.setWatermark(opacity: v)),
            ),
          ],
        ),
      ),
    );
  }

  static String _speedLabel(double s) => s < 1 ? '${s == 0.25 ? '¼' : '½'}×' : '${s.round()}×';
}

/// Crops [image] to its non-transparent pixels (padded); null when empty.
Future<ui.Image?> cropToContent(ui.Image image) async {
  final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
  if (data == null) return null;
  final px = data.buffer.asUint8List();
  final w = image.width;
  final h = image.height;
  var minX = w, minY = h, maxX = -1, maxY = -1;
  for (var y = 0; y < h; y++) {
    final row = y * w * 4;
    for (var x = 0; x < w; x++) {
      if (px[row + x * 4 + 3] > 10) {
        if (x < minX) minX = x;
        if (x > maxX) maxX = x;
        if (y < minY) minY = y;
        if (y > maxY) maxY = y;
      }
    }
  }
  if (maxX < 0) return null;
  const pad = 4;
  final src = Rect.fromLTRB(
    math.max(0, minX - pad).toDouble(),
    math.max(0, minY - pad).toDouble(),
    math.min(w, maxX + 1 + pad).toDouble(),
    math.min(h, maxY + 1 + pad).toDouble(),
  );
  final rec = ui.PictureRecorder();
  Canvas(rec).drawImageRect(image, src, Offset.zero & src.size, Paint());
  final pic = rec.endRecording();
  final out = pic.toImageSync(src.width.round(), src.height.round());
  pic.dispose();
  return out;
}

/// The drawing's timeline: speed segments, the kept range (handles) and the
/// marker.
class _TimelineEditor extends StatelessWidget {
  const _TimelineEditor({
    required this.edit,
    required this.marker,
    required this.selected,
    required this.contentMs,
    required this.onTrim,
    required this.onTap,
  });

  final TimelapseEdit edit;
  final double marker;
  final int selected;
  final double contentMs;
  final void Function(double start, double end) onTrim;
  final void Function(double position) onTap;

  static String _time(double ms) {
    final s = (ms / 1000).round();
    return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        LayoutBuilder(
          builder: (context, box) {
            // Same horizontal inset as the slider's track below.
            const inset = 24.0;
            final w = box.maxWidth - inset * 2;
            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapUp: (d) => onTap(((d.localPosition.dx - inset) / w).clamp(0.0, 1.0)),
              child: SizedBox(
                height: 40,
                child: Stack(
                  children: <Widget>[
                    for (var i = 0; i < edit.speeds.length; i++)
                      Positioned(
                        left: inset + edit.segmentStart(i) * w,
                        width: math.max(1, (edit.segmentEnd(i) - edit.segmentStart(i)) * w - 2),
                        top: 4,
                        bottom: 4,
                        child: Container(
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: _color(edit.speeds[i]),
                            borderRadius: BorderRadius.circular(5),
                            border: i == selected ? Border.all(color: Colors.white, width: 2) : null,
                          ),
                          child: FittedBox(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 4),
                              child: Text(
                                _TimelapseScreenState._speedLabel(edit.speeds[i]),
                                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                              ),
                            ),
                          ),
                        ),
                      ),
                    // Cut parts.
                    Positioned(
                      left: inset,
                      width: edit.trimStart * w,
                      top: 0,
                      bottom: 0,
                      child: const ColoredBox(color: Color(0xB0151517)),
                    ),
                    Positioned(
                      left: inset + edit.trimEnd * w,
                      right: inset,
                      top: 0,
                      bottom: 0,
                      child: const ColoredBox(color: Color(0xB0151517)),
                    ),
                    Positioned(
                      left: inset + marker * w - 1,
                      width: 2,
                      top: 0,
                      bottom: 0,
                      child: const ColoredBox(color: Colors.amberAccent),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
        RangeSlider(
          values: RangeValues(edit.trimStart, edit.trimEnd),
          onChanged: (v) => onTrim(v.start, v.end),
          labels: RangeLabels(_time(edit.trimStart * contentMs), _time(edit.trimEnd * contentMs)),
          divisions: 200,
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Row(
            children: <Widget>[
              Text(_time(edit.trimStart * contentMs), style: const TextStyle(fontSize: 12, color: Colors.white54)),
              const Spacer(),
              Text(_time(edit.trimEnd * contentMs), style: const TextStyle(fontSize: 12, color: Colors.white54)),
            ],
          ),
        ),
      ],
    );
  }

  static Color _color(double speed) {
    if (speed < 1) return const Color(0xFF2E6B8F);
    if (speed == 1) return const Color(0xFF3A3A3F);
    return Color.lerp(const Color(0xFF8F6A2E), const Color(0xFFB8452E), (math.log(speed) / math.log(8)).clamp(0, 1))!;
  }
}
