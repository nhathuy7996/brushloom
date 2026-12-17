import 'package:flutter/material.dart';

/// The active tool on the canvas.
enum Tool { brush, eraser, fill, eyedropper }

/// Layer blend modes offered in the layers panel, with Vietnamese labels.
const List<(BlendMode, String)> kLayerBlendModes = <(BlendMode, String)>[
  (BlendMode.srcOver, 'Bình thường'),
  (BlendMode.multiply, 'Nhân (Multiply)'),
  (BlendMode.darken, 'Tối hơn (Darken)'),
  (BlendMode.colorBurn, 'Đốt màu (Color Burn)'),
  (BlendMode.screen, 'Phủ sáng (Screen)'),
  (BlendMode.lighten, 'Sáng hơn (Lighten)'),
  (BlendMode.colorDodge, 'Né màu (Color Dodge)'),
  (BlendMode.plus, 'Cộng (Add)'),
  (BlendMode.overlay, 'Lớp phủ (Overlay)'),
  (BlendMode.softLight, 'Ánh sáng dịu (Soft Light)'),
  (BlendMode.hardLight, 'Ánh sáng gắt (Hard Light)'),
  (BlendMode.difference, 'Hiệu (Difference)'),
  (BlendMode.exclusion, 'Loại trừ (Exclusion)'),
  (BlendMode.hue, 'Sắc độ (Hue)'),
  (BlendMode.saturation, 'Bão hoà (Saturation)'),
  (BlendMode.color, 'Màu (Color)'),
  (BlendMode.luminosity, 'Độ sáng (Luminosity)'),
];

String blendModeLabel(BlendMode mode) {
  for (final (m, label) in kLayerBlendModes) {
    if (m == mode) return label;
  }
  return mode.name;
}

/// Brush shapes. Each one is rendered differently by `StrokeRenderer`.
enum BrushType {
  pen('Bút mực', Icons.edit),
  pencil('Bút chì', Icons.create_outlined),
  marker('Bút dạ', Icons.brush),
  airbrush('Phun sơn', Icons.blur_on),
  calligraphy('Thư pháp', Icons.history_edu);

  const BrushType(this.label, this.icon);
  final String label;
  final IconData icon;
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
