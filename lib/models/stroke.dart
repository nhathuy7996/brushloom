import 'dart:math' as math;
import 'dart:ui';

import 'brush.dart';

/// One sampled point of a stroke, in canvas coordinates.
class StrokePoint {
  const StrokePoint(this.position, this.pressure);

  final Offset position;

  /// Normalised pressure 0..1 (1.0 for finger / mouse).
  final double pressure;
}

/// A stroke being drawn (or about to be baked into a layer).
class Stroke {
  Stroke({
    required this.brush,
    required this.color,
    required this.size,
    required this.opacity,
    required this.erase,
    required this.seed,
  });

  final BrushType brush;
  final Color color;
  final double size;
  final double opacity;
  final bool erase;

  /// Seed for brushes with randomness (pencil grain) so redraws are stable.
  final int seed;

  final List<StrokePoint> points = <StrokePoint>[];

  double _minX = double.infinity;
  double _minY = double.infinity;
  double _maxX = -double.infinity;
  double _maxY = -double.infinity;

  void add(StrokePoint p) {
    points.add(p);
    _minX = math.min(_minX, p.position.dx);
    _minY = math.min(_minY, p.position.dy);
    _maxX = math.max(_maxX, p.position.dx);
    _maxY = math.max(_maxY, p.position.dy);
  }

  /// Area touched by the stroke, padded for brush width and blur.
  Rect get bounds {
    if (points.isEmpty) return Rect.zero;
    final pad = size * 2 + 4;
    return Rect.fromLTRB(_minX - pad, _minY - pad, _maxX + pad, _maxY + pad);
  }
}
