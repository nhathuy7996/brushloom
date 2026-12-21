import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../engine/flood_fill.dart';
import '../l10n/l10n.dart';
import '../services/app_settings.dart';
import '../state/document.dart';
import '../widgets/common.dart';
import 'assist_algorithms.dart';

/// The opt-in assistant: auto flats, line cleanup and palette ideas. All
/// on-device.
class AssistSheet extends StatefulWidget {
  const AssistSheet({super.key, required this.doc, required this.settings});

  final DrawingDocument doc;
  final AppSettings settings;

  @override
  State<AssistSheet> createState() => _AssistSheetState();
}

class _AssistSheetState extends State<AssistSheet> {
  DrawingDocument get doc => widget.doc;

  int _gap = 3;
  bool _fillBackground = false;
  bool _usePalette = false;
  int _speck = 12;
  bool _faint = true;
  String? _busy;
  String? _result;
  List<int> _picture = const <int>[];
  int _seed = 0;

  @override
  void initState() {
    super.initState();
    if (widget.settings.assistEnabled) _loadPicturePalette();
  }

  Future<void> _loadPicturePalette() async {
    final pic = await doc.pictureRgba();
    if (pic == null || !mounted) return;
    final (px, w, h) = pic;
    final colors = await compute(_extract, (px, w, h));
    if (mounted) setState(() => _picture = colors);
  }

  static List<int> _extract((Uint8List, int, int) a) => extractPalette(a.$1, a.$2, a.$3, k: 8);

  Future<void> _run(String label, Future<String> Function() job) async {
    setState(() {
      _busy = label;
      _result = null;
    });
    try {
      final msg = await job();
      if (mounted) setState(() => _result = msg);
    } catch (e) {
      if (mounted) setState(() => _result = context.l10n.assistFailed('$e'));
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Future<String> _makeFlats() async {
    final l = context.l10n;
    final index = doc.activeIndex;
    final line = doc.activeLayer;
    final rgba = await doc.layerRgba(index);
    if (rgba == null) throw StateError(l.renderFailed);
    final colors = _usePalette && _picture.length >= 3
        ? <int>[for (final c in _picture) ...harmony(c, Harmony.shades).skip(3).take(2)]
        : flatPalette(24, seed: _seed++);
    final result = await compute(
      flatColors,
      FlatRequest(
        rgba: rgba,
        width: doc.width,
        height: doc.height,
        colors: colors,
        gap: _gap,
        fillBackground: _fillBackground,
      ),
    );
    if (result.regions == 0) return l.assistFlatsNone;
    final image = await imageFromRgba(result.rgba, doc.width, doc.height);
    // Below the line art, so the lines stay on top.
    doc.insertImageLayer(index, image, name: l.assistFlatsLayer);
    return l.assistFlatsDone(result.regions, line.name);
  }

  Future<String> _clean() async {
    final l = context.l10n;
    final index = doc.activeIndex;
    final rgba = await doc.layerRgba(index);
    if (rgba == null) throw StateError(l.renderFailed);
    final result = await compute(
      cleanLines,
      CleanRequest(rgba: rgba, width: doc.width, height: doc.height, minSpeck: _speck, faintAlpha: _faint ? 28 : 0),
    );
    if (result.pixels == 0) return l.assistCleanNothing;
    final image = await imageFromRgba(result.rgba, doc.width, doc.height);
    doc.replaceLayerImage(index, image);
    return l.assistCleanDone(result.specks, result.pixels);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final on = widget.settings.assistEnabled;
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.85),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  const Icon(Icons.auto_awesome, color: kAccent),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(l.assistTitle, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600)),
                  ),
                  if (on)
                    Switch(
                      value: true,
                      onChanged: (_) => setState(() => widget.settings.setAssistEnabled(false)),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Text(l.assistIntro, style: const TextStyle(color: Colors.white70)),
              if (!on) ...<Widget>[
                const SizedBox(height: 16),
                FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: kAccent, foregroundColor: Colors.black),
                  onPressed: () {
                    setState(() => widget.settings.setAssistEnabled(true));
                    _loadPicturePalette();
                  },
                  icon: const Icon(Icons.auto_awesome),
                  label: Text(l.assistEnable),
                ),
              ] else
                ..._tools(l),
            ],
          ),
        ),
      ),
    );
  }

  Widget _title(String t) => Padding(
        padding: const EdgeInsets.only(top: 22, bottom: 4),
        child: Text(t, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
      );

  Widget _hint(String t) => Text(t, style: const TextStyle(fontSize: 12, color: Colors.white54));

  List<Widget> _tools(AppLocalizations l) {
    final busy = _busy != null;
    final base = doc.color.toARGB32();
    return <Widget>[
      if (_busy != null || _result != null)
        Padding(
          padding: const EdgeInsets.only(top: 14),
          child: Row(
            children: <Widget>[
              if (busy) const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
              if (busy) const SizedBox(width: 10),
              Expanded(
                child: Text(_busy ?? _result!, style: const TextStyle(color: Colors.amberAccent)),
              ),
            ],
          ),
        ),
      _title(l.assistFlatsTitle),
      _hint(l.assistFlatsHint),
      Text(l.assistGap(_gap), style: const TextStyle(color: Colors.white70)),
      Slider(value: _gap.toDouble(), max: 8, divisions: 8, onChanged: (v) => setState(() => _gap = v.round())),
      SwitchListTile(
        dense: true,
        contentPadding: EdgeInsets.zero,
        title: Text(l.assistFillBackground),
        value: _fillBackground,
        onChanged: (v) => setState(() => _fillBackground = v),
      ),
      SwitchListTile(
        dense: true,
        contentPadding: EdgeInsets.zero,
        title: Text(l.assistUsePalette),
        value: _usePalette,
        onChanged: _picture.length < 3 ? null : (v) => setState(() => _usePalette = v),
      ),
      Align(
        alignment: Alignment.centerLeft,
        child: FilledButton.tonalIcon(
          onPressed: busy ? null : () => _run(l.assistWorking, _makeFlats),
          icon: const Icon(Icons.format_color_fill),
          label: Text(l.assistMakeFlats),
        ),
      ),
      _title(l.assistCleanTitle),
      _hint(l.assistCleanHint),
      Text(l.assistSpeck(_speck), style: const TextStyle(color: Colors.white70)),
      Slider(value: _speck.toDouble(), min: 2, max: 200, onChanged: (v) => setState(() => _speck = v.round())),
      SwitchListTile(
        dense: true,
        contentPadding: EdgeInsets.zero,
        title: Text(l.assistFaint),
        value: _faint,
        onChanged: (v) => setState(() => _faint = v),
      ),
      Align(
        alignment: Alignment.centerLeft,
        child: FilledButton.tonalIcon(
          onPressed: busy ? null : () => _run(l.assistWorking, _clean),
          icon: const Icon(Icons.cleaning_services_outlined),
          label: Text(l.assistClean),
        ),
      ),
      _title(l.assistPaletteTitle),
      _hint(l.assistPaletteHint),
      const SizedBox(height: 8),
      if (_picture.isNotEmpty) _swatches(l.assistFromPicture, _picture),
      _swatches(l.assistComplementary, harmony(base, Harmony.complementary)),
      _swatches(l.assistAnalogous, harmony(base, Harmony.analogous)),
      _swatches(l.assistTriadic, harmony(base, Harmony.triadic)),
      _swatches(l.assistSplit, harmony(base, Harmony.splitComplementary)),
      _swatches(l.assistShades, harmony(base, Harmony.shades)),
    ];
  }

  Widget _swatches(String label, List<int> colors) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: <Widget>[
            SizedBox(width: 150, child: Text(label, style: const TextStyle(color: Colors.white70, fontSize: 13))),
            for (final c in colors)
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () => setState(() {
                    doc.setColor(Color(c));
                    _result = context.l10n.assistColorPicked;
                  }),
                  child: Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: Color(c),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: doc.color.toARGB32() == c ? Colors.white : Colors.white24,
                        width: doc.color.toARGB32() == c ? 3 : 1,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      );
}
