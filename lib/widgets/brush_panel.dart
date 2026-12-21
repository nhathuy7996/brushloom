import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../engine/stabilizer.dart';
import '../engine/stroke_renderer.dart';
import '../models/brush.dart';
import '../models/stroke.dart';
import '../state/document.dart';
import 'common.dart';
import '../l10n/l10n.dart';

/// Brush library + stabilization (or fill threshold when the fill tool is on).
class BrushPanel extends StatelessWidget {
  const BrushPanel({super.key, required this.doc});

  final DrawingDocument doc;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: doc,
      builder: (context, _) {
        if (doc.tool == Tool.fill) return _fillPanel(context);
        final current = doc.settings.brush;
        return PanelCard(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              PanelTitle(doc.tool == Tool.eraser ? context.l10n.eraserTitle : context.l10n.brushLibrary),
              for (final type in BrushType.values)
                _BrushTile(
                  type: type,
                  selected: type == current,
                  onTap: () => doc.setBrushType(type),
                ),
              const Divider(height: 24),
              _SmoothingControls(doc: doc),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: Text(context.l10n.fingerDrawing),
                subtitle: Text(context.l10n.fingerDrawingHint),
                value: doc.fingerDrawing,
                onChanged: doc.setFingerDrawing,
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _fillPanel(BuildContext context) {
    return PanelCard(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          PanelTitle(context.l10n.toolFill),
          Text(
            context.l10n.fillHint,
            style: const TextStyle(color: Colors.white70, fontSize: 13),
          ),
          const SizedBox(height: 12),
          Text(context.l10n.fillTolerance((doc.fillTolerance * 100).round())),
          Slider(value: doc.fillTolerance, onChanged: doc.setFillTolerance),
        ],
      ),
    );
  }
}

class _BrushTile extends StatelessWidget {
  const _BrushTile({required this.type, required this.selected, required this.onTap});

  final BrushType type;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? kAccent.withValues(alpha: 0.18) : Colors.transparent,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: Row(
            children: <Widget>[
              Icon(type.icon, size: 20, color: selected ? kAccent : Colors.white70),
              const SizedBox(width: 10),
              SizedBox(width: 90, child: Text(type.label)),
              Expanded(
                child: SizedBox(
                  height: 34,
                  child: CustomPaint(painter: _BrushPreviewPainter(type)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BrushPreviewPainter extends CustomPainter {
  _BrushPreviewPainter(this.type);

  final BrushType type;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = Stroke(
      brush: type,
      color: Colors.white,
      size: math.min(size.height * 0.32, 11),
      opacity: 1,
      erase: false,
      seed: 7,
    );
    const n = 60;
    for (var i = 0; i <= n; i++) {
      final t = i / n;
      stroke.add(StrokePoint(
        Offset(6 + t * (size.width - 12), size.height / 2 + math.sin(t * math.pi * 2) * size.height * 0.22),
        0.15 + 0.85 * math.sin(t * math.pi),
      ));
    }
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    StrokeRenderer.draw(canvas, stroke);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _BrushPreviewPainter old) => old.type != type;
}

/// Procreate's three smoothing controls, applied to every brush.
class _SmoothingControls extends StatelessWidget {
  const _SmoothingControls({required this.doc});

  final DrawingDocument doc;

  static List<(String, SmoothingSettings)> _presets(AppLocalizations l) => <(String, SmoothingSettings)>[
        (l.presetOff, const SmoothingSettings(streamLine: 0, stabilization: 0, motionFiltering: 0)),
        (l.presetLight, const SmoothingSettings(streamLine: 0.3)),
        (l.presetLineArt, const SmoothingSettings(streamLine: 0.6, stabilization: 0.25, motionFiltering: 0.15)),
        (l.presetVerySmooth,
            const SmoothingSettings(streamLine: 0.85, stabilization: 0.5, motionFiltering: 0.5, expression: 0.3)),
      ];

  @override
  Widget build(BuildContext context) {
    final s = doc.smoothing;
    Widget slider(String label, String hint, double value, ValueChanged<double> onChanged, {bool enabled = true}) {
      return Tooltip(
        message: hint,
        child: Row(
          children: <Widget>[
            SizedBox(
              width: 92,
              child: Text(label, style: TextStyle(fontSize: 13, color: enabled ? null : Colors.white38)),
            ),
            Expanded(child: Slider(value: value, onChanged: enabled ? onChanged : null)),
            SizedBox(
              width: 38,
              child: Text('${(value * 100).round()}%',
                  textAlign: TextAlign.right, style: const TextStyle(fontSize: 12, color: Colors.white70)),
            ),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(context.l10n.smoothingTitle, style: const TextStyle(fontWeight: FontWeight.w600)),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          children: <Widget>[
            for (final (label, preset) in _presets(context.l10n))
              ChoiceChip(
                label: Text(label),
                visualDensity: VisualDensity.compact,
                selected: _same(s, preset),
                // A preset sets the feel; how the line ends stays the user's choice.
                onSelected: (_) => doc.setSmoothing(preset.copyWith(finishToPen: s.finishToPen)),
              ),
          ],
        ),
        slider(context.l10n.streamLine, context.l10n.streamLineHint,
            s.streamLine, (v) => doc.setSmoothing(s.copyWith(streamLine: v))),
        slider(context.l10n.stabilization, context.l10n.stabilizationHint,
            s.stabilization, (v) => doc.setSmoothing(s.copyWith(stabilization: v))),
        slider(context.l10n.motionFiltering, context.l10n.motionFilteringHint, s.motionFiltering,
            (v) => doc.setSmoothing(s.copyWith(motionFiltering: v))),
        slider(context.l10n.expression, context.l10n.expressionHint, s.expression,
            (v) => doc.setSmoothing(s.copyWith(expression: v)),
            enabled: s.motionFiltering > 0),
        Tooltip(
          message: context.l10n.finishToPenHint,
          child: SwitchListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: Text(context.l10n.finishToPen, style: const TextStyle(fontSize: 13)),
            subtitle: Text(
              s.finishToPen ? context.l10n.finishToPenOn : context.l10n.finishToPenOff,
              style: const TextStyle(fontSize: 11, color: Colors.white54),
            ),
            value: s.finishToPen,
            onChanged: s.isOff ? null : (v) => doc.setSmoothing(s.copyWith(finishToPen: v)),
          ),
        ),
      ],
    );
  }

  static bool _same(SmoothingSettings a, SmoothingSettings b) =>
      (a.streamLine - b.streamLine).abs() < 0.005 &&
      (a.stabilization - b.stabilization).abs() < 0.005 &&
      (a.motionFiltering - b.motionFiltering).abs() < 0.005 &&
      (b.motionFiltering == 0 || (a.expression - b.expression).abs() < 0.005);
}
