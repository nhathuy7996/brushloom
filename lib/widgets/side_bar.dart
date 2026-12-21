import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/brush.dart';
import '../state/document.dart';
import 'common.dart';
import '../l10n/l10n.dart';

/// Left bar like Procreate: brush size, opacity, undo, redo.
class SideBar extends StatelessWidget {
  const SideBar({super.key, required this.doc});

  final DrawingDocument doc;

  // Non-linear mapping so small sizes get more slider room.
  static double _sizeToSlider(double size) =>
      math.sqrt((size - kMinBrushSize) / (kMaxBrushSize - kMinBrushSize)).clamp(0.0, 1.0).toDouble();

  static double _sliderToSize(double t) => kMinBrushSize + (kMaxBrushSize - kMinBrushSize) * t * t;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: doc,
      builder: (context, _) {
        final s = doc.settings;
        final isFill = doc.tool == Tool.fill || doc.tool == Tool.eyedropper || doc.tool == Tool.move;
        final picking = doc.tool == Tool.eyedropper;
        const label = TextStyle(fontSize: 11, color: Colors.white70);
        return Container(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
          decoration: BoxDecoration(color: kPanelColor, borderRadius: BorderRadius.circular(22)),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              _VerticalSlider(
                value: _sizeToSlider(s.size),
                onChanged: isFill ? null : (t) => doc.setSize(_sliderToSize(t)),
              ),
              Text('${s.size.round()}px', style: label),
              const SizedBox(height: 14),
              _VerticalSlider(
                value: s.opacity,
                min: 0.02,
                onChanged: isFill ? null : doc.setOpacity,
              ),
              Text('${(s.opacity * 100).round()}%', style: label),
              const SizedBox(height: 10),
              IconButton(
                tooltip: context.l10n.eyedropperHint,
                isSelected: picking,
                color: picking ? kAccent : null,
                icon: const Icon(Icons.colorize),
                onPressed: () => picking ? doc.leaveEyedropper() : doc.setTool(Tool.eyedropper),
              ),
              IconButton(
                tooltip: context.l10n.undoHint,
                icon: const Icon(Icons.undo),
                onPressed: doc.canUndo ? doc.undo : null,
              ),
              IconButton(
                tooltip: context.l10n.redoHint,
                icon: const Icon(Icons.redo),
                onPressed: doc.canRedo ? doc.redo : null,
              ),
            ],
          ),
        );
      },
    );
  }
}

class _VerticalSlider extends StatelessWidget {
  const _VerticalSlider({required this.value, required this.onChanged, this.min = 0});

  final double value;
  final double min;
  final ValueChanged<double>? onChanged;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 170,
      width: 36,
      child: RotatedBox(
        quarterTurns: 3,
        child: SliderTheme(
          data: SliderTheme.of(context).copyWith(
            trackHeight: 6,
            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 9),
            overlayShape: SliderComponentShape.noOverlay,
            activeTrackColor: kAccent,
            thumbColor: Colors.white,
          ),
          child: Slider(value: value.clamp(min, 1.0).toDouble(), min: min, onChanged: onChanged),
        ),
      ),
    );
  }
}
