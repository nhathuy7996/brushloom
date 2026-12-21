import 'package:flutter/material.dart';
import '../l10n/l10n.dart';

/// The active tool on the canvas.
enum Tool { brush, eraser, fill, eyedropper, move }

/// Layer blend modes offered in the layers panel, in menu order.
const List<BlendMode> kLayerBlendModes = <BlendMode>[
  BlendMode.srcOver,
  BlendMode.multiply,
  BlendMode.darken,
  BlendMode.colorBurn,
  BlendMode.screen,
  BlendMode.lighten,
  BlendMode.colorDodge,
  BlendMode.plus,
  BlendMode.overlay,
  BlendMode.softLight,
  BlendMode.hardLight,
  BlendMode.difference,
  BlendMode.exclusion,
  BlendMode.hue,
  BlendMode.saturation,
  BlendMode.color,
  BlendMode.luminosity,
];

String blendModeLabel(BlendMode mode) => switch (mode) {
      BlendMode.srcOver => tr.blendNormal,
      BlendMode.multiply => tr.blendMultiply,
      BlendMode.darken => tr.blendDarken,
      BlendMode.colorBurn => tr.blendColorBurn,
      BlendMode.screen => tr.blendScreen,
      BlendMode.lighten => tr.blendLighten,
      BlendMode.colorDodge => tr.blendColorDodge,
      BlendMode.plus => tr.blendAdd,
      BlendMode.overlay => tr.blendOverlay,
      BlendMode.softLight => tr.blendSoftLight,
      BlendMode.hardLight => tr.blendHardLight,
      BlendMode.difference => tr.blendDifference,
      BlendMode.exclusion => tr.blendExclusion,
      BlendMode.hue => tr.blendHue,
      BlendMode.saturation => tr.blendSaturation,
      BlendMode.color => tr.blendColor,
      BlendMode.luminosity => tr.blendLuminosity,
      _ => mode.name,
    };

/// Brush shapes. Each one is rendered differently by `StrokeRenderer`.
enum BrushType {
  pen(Icons.edit),
  pencil(Icons.create_outlined),
  marker(Icons.brush),
  airbrush(Icons.blur_on),
  calligraphy(Icons.history_edu);

  const BrushType(this.icon);
  final IconData icon;

  String get label => switch (this) {
        pen => tr.brushPen,
        pencil => tr.brushPencil,
        marker => tr.brushMarker,
        airbrush => tr.brushAirbrush,
        calligraphy => tr.brushCalligraphy,
      };
}

/// Per-tool settings (the brush and the eraser each keep their own).
class ToolSettings {
  ToolSettings({required this.brush, required this.size, required this.opacity});

  BrushType brush;
  double size;
  double opacity;
}

const double kMinBrushSize = 1;
const double kMaxBrushSize = 200;
