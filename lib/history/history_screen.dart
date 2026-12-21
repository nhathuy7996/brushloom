import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import '../models/brush.dart';
import '../state/document.dart';
import '../timelapse/timelapse_events.dart';
import '../widgets/common.dart';
import '../widgets/format.dart';
import 'history_replayer.dart';

/// What the studio does with a moment picked in the history.
abstract class HistoryActions {
  /// Puts the layers of [past] back into the open artwork.
  void restore(DrawingDocument past);

  /// Makes a new artwork from [past] and the first [steps] events.
  Future<String?> branch(DrawingDocument past, int steps);

  /// Copies one layer of the past into the open artwork.
  void recoverLayer(Layer layer);
}

/// Scrub through every recorded step of the artwork, across sessions: see
/// it as it was, restore it, branch it into a new artwork, or take back a
/// layer that was deleted since.
class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key, required this.doc, required this.actions});

  final DrawingDocument doc;
  final HistoryActions actions;

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  // A copy: recovering a layer adds events to the live document.
  late final List<TimelapseEvent> _events = List<TimelapseEvent>.of(widget.doc.timelapseEvents);
  late final HistoryReplayer _replayer = HistoryReplayer(
    _events,
    startWidth: widget.doc.timelapseStartWidth,
    startHeight: widget.doc.timelapseStartHeight,
  );

  /// Step the slider points at (may run ahead of the replayer).
  late int _target = _events.length;
  ui.Image? _preview;
  bool _seeking = false;
  int _shown = -1;
  bool _working = false;

  static const int _previewEdge = 1400;

  @override
  void initState() {
    super.initState();
    _seek();
  }

  @override
  void dispose() {
    _preview?.dispose();
    _replayer.dispose();
    super.dispose();
  }

  /// Follows the slider: one seek at a time, always towards the latest
  /// target, with progress shown while a long replay runs.
  Future<void> _seek() async {
    if (_seeking) return;
    _seeking = true;
    try {
      while (mounted && _shown != _target) {
        final goal = _target;
        final timer = Timer.periodic(const Duration(milliseconds: 200), (_) {
          if (mounted) setState(() {});
        });
        try {
          await _replayer.seek(goal);
        } finally {
          timer.cancel();
        }
        if (!mounted) return;
        final d = _replayer.doc;
        final s = math.min(1.0, _previewEdge / math.max(d.width, d.height));
        final image = d.renderVideoFrame(
          outWidth: math.max(1, (d.width * s).round()),
          outHeight: math.max(1, (d.height * s).round()),
          hiddenIds: const <int>{},
        );
        setState(() {
          _preview?.dispose();
          _preview = image;
          _shown = goal;
        });
      }
    } finally {
      _seeking = false;
    }
  }

  void _goTo(int step) {
    setState(() => _target = step.clamp(0, _events.length));
    _seek();
  }

  void _snack(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(m),
        behavior: SnackBarBehavior.floating,
        // Above the slider and buttons, which stay usable.
        margin: EdgeInsets.only(
          bottom: 150,
          left: math.max(16, (MediaQuery.sizeOf(context).width - 460) / 2),
          right: math.max(16, (MediaQuery.sizeOf(context).width - 460) / 2),
        ),
      ));
  }

  String _describe(AppLocalizations l, int step) {
    if (step == 0) return l.histStart;
    final e = _events[step - 1];
    return switch (e) {
      StrokeEvent() => e.stroke.erase ? l.histErase(e.stroke.brush.label) : l.histStroke(e.stroke.brush.label),
      FillEvent() => l.toolFill,
      UndoEvent() => l.undoDone,
      RedoEvent() => l.redoDone,
      LayerOpEvent() => switch (e.op) {
          LayerOp.select => l.histSelect,
          LayerOp.add => l.addLayer,
          LayerOp.duplicate => l.histDuplicate,
          LayerOp.delete => l.deleteLayer,
          LayerOp.clear => l.histClear,
          LayerOp.mergeDown => l.mergeDown,
          LayerOp.move => l.histMove,
          LayerOp.toggleVisibility => l.histVisibility,
          LayerOp.beginOpacity => l.histOpacityStart,
          LayerOp.opacity => l.histOpacity,
          LayerOp.blend => l.histBlend,
          LayerOp.addImage => l.histAddImage(e.name ?? l.imageDefaultName),
          LayerOp.load => l.histLoad,
          LayerOp.restore => l.histRestore,
          LayerOp.insertImage => l.histAssistFlats(e.name ?? ''),
          LayerOp.replaceImage => l.histAssistClean,
          LayerOp.translate => l.histTranslate,
        },
    };
  }

  String _when(AppLocalizations l, int step) {
    if (step == _events.length) return l.historyNow;
    // The time of the step itself, or of the next one for the blank canvas.
    final time = _events[step == 0 ? 0 : step - 1].time;
    return time == null ? l.historyTimeUnknown : formatWhen(l, time, timeOnOlderDays: true);
  }

  bool get _ready => !_seeking && _shown == _target;

  Future<void> _branch() async {
    setState(() => _working = true);
    try {
      final name = await widget.actions.branch(_replayer.doc, _shown);
      if (name != null) _snack(context.l10n.historyBranched(name));
    } catch (e) {
      _snack(context.l10n.historyBranchFailed('$e'));
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  void _restore() {
    final past = _replayer.doc;
    if (past.width != widget.doc.width || past.height != widget.doc.height) {
      _snack(context.l10n.historySizeChanged);
      return;
    }
    widget.actions.restore(past);
    Navigator.of(context).pop();
    _snack(context.l10n.historyRestored);
  }

  Future<void> _pickLayer() async {
    final layers = _replayer.doc.layers.reversed.toList(); // top first, like the layers panel
    final layer = await showModalBottomSheet<Layer>(
      context: context,
      backgroundColor: const Color(0xFF242427),
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
              child: Text(context.l10n.historyPickLayer, style: const TextStyle(fontWeight: FontWeight.w600)),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: <Widget>[
                  for (final l in layers)
                    ListTile(
                      leading: Container(
                        width: 64,
                        height: 48,
                        color: Colors.white,
                        child: RawImage(image: l.image, fit: BoxFit.contain),
                      ),
                      title: Text(l.name),
                      subtitle: Text('${blendModeLabel(l.blendMode)} · ${(l.opacity * 100).round()}%'),
                      trailing: const Icon(Icons.add),
                      onTap: () => Navigator.pop(context, l),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    if (layer == null || !mounted) return;
    widget.actions.recoverLayer(layer);
    _snack(context.l10n.layerRecovered(layer.name));
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final total = _events.length;
    final first = _events.isEmpty ? null : _events.first.time;
    final busyNote = _seeking && _shown != _target ? l.historyRebuilding(_replayer.position, _target) : null;
    return Scaffold(
      backgroundColor: const Color(0xFF1C1C1E),
      appBar: AppBar(
        backgroundColor: const Color(0xFF1C1C1E),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(l.historyTitle),
            Text(
              first == null ? l.historySteps(total) : '${l.historySteps(total)} · ${l.historySince(formatWhen(l, first))}',
              style: const TextStyle(fontSize: 12, color: Colors.white54),
            ),
          ],
        ),
      ),
      body: total == 0
          ? Center(child: Text(l.historyEmpty, style: const TextStyle(color: Colors.white70)))
          : Column(
              children: <Widget>[
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Center(
                      child: _preview == null
                          ? const CircularProgressIndicator()
                          : Stack(
                              alignment: Alignment.center,
                              children: <Widget>[
                                AspectRatio(
                                  aspectRatio: _preview!.width / _preview!.height,
                                  child: DecoratedBox(
                                    decoration: const BoxDecoration(
                                      boxShadow: <BoxShadow>[BoxShadow(blurRadius: 16, color: Colors.black54)],
                                    ),
                                    child: RawImage(image: _preview, fit: BoxFit.contain),
                                  ),
                                ),
                                if (busyNote != null)
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                                    decoration: BoxDecoration(
                                      color: const Color(0xCC000000),
                                      borderRadius: BorderRadius.circular(20),
                                    ),
                                    child: Text(busyNote),
                                  ),
                              ],
                            ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
                  child: Row(
                    children: <Widget>[
                      IconButton(
                        tooltip: l.histStart,
                        icon: const Icon(Icons.first_page),
                        onPressed: () => _goTo(0),
                      ),
                      IconButton(icon: const Icon(Icons.chevron_left), onPressed: () => _goTo(_target - 1)),
                      Expanded(
                        child: Slider(
                          value: _target.toDouble(),
                          max: total.toDouble(),
                          onChanged: (v) => _goTo(v.round()),
                        ),
                      ),
                      IconButton(icon: const Icon(Icons.chevron_right), onPressed: () => _goTo(_target + 1)),
                      IconButton(
                        tooltip: l.historyNow,
                        icon: const Icon(Icons.last_page),
                        onPressed: () => _goTo(total),
                      ),
                    ],
                  ),
                ),
                Text(
                  '${l.historyStepOf(_target, total)} · ${_describe(l, _target)} · ${_when(l, _target)}',
                  style: const TextStyle(color: Colors.white70),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
                  child: Wrap(
                    spacing: 12,
                    runSpacing: 8,
                    alignment: WrapAlignment.center,
                    children: <Widget>[
                      FilledButton.icon(
                        style: FilledButton.styleFrom(backgroundColor: kAccent, foregroundColor: Colors.black),
                        onPressed: _ready && !_working && _target < total ? _restore : null,
                        icon: const Icon(Icons.restore),
                        label: Text(l.historyRestore),
                      ),
                      FilledButton.tonalIcon(
                        onPressed: _ready && !_working ? _branch : null,
                        icon: _working
                            ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                            : const Icon(Icons.call_split),
                        label: Text(l.historyBranch),
                      ),
                      FilledButton.tonalIcon(
                        onPressed: _ready && !_working && _target > 0 ? _pickLayer : null,
                        icon: const Icon(Icons.layers_outlined),
                        label: Text(l.historyRecoverLayer),
                      ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }
}
