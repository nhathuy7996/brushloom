import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import '../models/brush.dart';
import '../models/stroke.dart';
import 'stabilizer.dart';

/// Draws a [Stroke] onto a canvas. Used both for the live preview and for
/// baking the finished stroke into the layer image, so both look identical.
class StrokeRenderer {
  StrokeRenderer._();

  static double _clamp01(double v) => v < 0 ? 0 : (v > 1 ? 1 : v);

  /// Brush diameter at a given pressure.
  static double widthAt(Stroke s, double pressure) {
    final p = _clamp01(pressure);
    return switch (s.brush) {
      BrushType.pen => s.size * (0.12 + 0.88 * p),
      BrushType.pencil => s.size * (0.45 + 0.55 * p),
      BrushType.marker || BrushType.airbrush => s.size,
      BrushType.calligraphy => s.size * (0.25 + 0.75 * p),
    };
  }

  static void draw(Canvas canvas, Stroke s) {
    if (s.points.isEmpty) return;
    final bounds = s.bounds;

    // The whole stroke is drawn opaque inside its own layer, then composited
    // once with the stroke opacity. This stops overlapping segments of the
    // same stroke from getting darker (like Procreate).
    final layerPaint = Paint()..color = Color.fromRGBO(0, 0, 0, _clamp01(s.opacity));
    if (s.erase) layerPaint.blendMode = BlendMode.dstOut;
    canvas.saveLayer(bounds, layerPaint);

    final ink = s.erase ? const Color(0xFF000000) : s.color.withValues(alpha: 1.0);
    switch (s.brush) {
      case BrushType.pen:
        _drawVariableRound(canvas, s, ink);
      case BrushType.marker:
        _drawSmoothPath(canvas, s, ink, s.size);
      case BrushType.airbrush:
        {
          final sigma = s.size * 0.3 + 0.5;
          canvas.saveLayer(
            bounds,
            Paint()..imageFilter = ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
          );
          _drawSmoothPath(canvas, s, ink, s.size * 0.6);
          canvas.restore();
        }
      case BrushType.pencil:
        _drawPencil(canvas, s, ink);
      case BrushType.calligraphy:
        _drawCalligraphy(canvas, s, ink);
    }

    canvas.restore();
  }

  /// Round brush whose width follows pressure (pen).
  static void _drawVariableRound(Canvas canvas, Stroke s, Color ink) {
    final pts = smoothStrokePoints(s.points);
    if (pts.length == 1) {
      canvas.drawCircle(
        pts.first.position,
        math.max(0.5, widthAt(s, pts.first.pressure) / 2),
        Paint()..color = ink,
      );
      return;
    }
    final paint = Paint()
      ..color = ink
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    for (var i = 1; i < pts.length; i++) {
      final a = pts[i - 1];
      final b = pts[i];
      paint.strokeWidth =
          math.max(0.5, (widthAt(s, a.pressure) + widthAt(s, b.pressure)) / 2);
      canvas.drawLine(a.position, b.position, paint);
    }
  }

  /// Constant width, smoothed with quadratic curves through midpoints.
  static void _drawSmoothPath(Canvas canvas, Stroke s, Color ink, double width) {
    final pts = s.points;
    if (pts.length == 1) {
      canvas.drawCircle(pts.first.position, math.max(0.5, width / 2), Paint()..color = ink);
      return;
    }
    final path = Path()..moveTo(pts[0].position.dx, pts[0].position.dy);
    if (pts.length == 2) {
      path.lineTo(pts[1].position.dx, pts[1].position.dy);
    } else {
      for (var i = 1; i < pts.length - 1; i++) {
        final c = pts[i].position;
        final n = pts[i + 1].position;
        path.quadraticBezierTo(c.dx, c.dy, (c.dx + n.dx) / 2, (c.dy + n.dy) / 2);
      }
      path.lineTo(pts.last.position.dx, pts.last.position.dy);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = ink
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(0.5, width)
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  /// Grainy pencil: random dots stamped along the path, batched by alpha.
  static void _drawPencil(Canvas canvas, Stroke s, Color ink) {
    final rnd = math.Random(s.seed);
    final buckets = <List<double>>[<double>[], <double>[], <double>[]];
    const alphas = <double>[0.3, 0.55, 0.9];

    void stamp(Offset c, double w) {
      final r = w / 2;
      final n = math.max(2, (w * 0.9).round());
      for (var k = 0; k < n; k++) {
        final ang = rnd.nextDouble() * math.pi * 2;
        final rr = r * math.sqrt(rnd.nextDouble());
        buckets[rnd.nextInt(3)]
          ..add(c.dx + math.cos(ang) * rr)
          ..add(c.dy + math.sin(ang) * rr);
      }
    }

    final pts = smoothStrokePoints(s.points);
    final w0 = widthAt(s, pts.first.pressure);
    stamp(pts.first.position, w0);
    var carry = math.max(0.6, w0 * 0.2);
    for (var i = 1; i < pts.length; i++) {
      final a = pts[i - 1];
      final b = pts[i];
      final seg = b.position - a.position;
      final len = seg.distance;
      if (len == 0) continue;
      final wa = widthAt(s, a.pressure);
      final wb = widthAt(s, b.pressure);
      var d = carry;
      while (d <= len) {
        final t = d / len;
        final w = wa + (wb - wa) * t;
        stamp(a.position + seg * t, w);
        d += math.max(0.6, w * 0.2);
      }
      carry = d - len;
    }

    final grain = math.min(2.5, math.max(0.8, s.size * 0.12));
    for (var j = 0; j < buckets.length; j++) {
      if (buckets[j].isEmpty) continue;
      canvas.drawRawPoints(
        ui.PointMode.points,
        Float32List.fromList(buckets[j]),
        Paint()
          ..color = ink.withValues(alpha: alphas[j])
          ..strokeWidth = grain
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  /// Flat nib held at 45°: width depends on stroke direction.
  static void _drawCalligraphy(Canvas canvas, Stroke s, Color ink) {
    const angle = -math.pi / 4;
    final nib = Offset(math.cos(angle), math.sin(angle));
    final pts = smoothStrokePoints(s.points);
    final thin = Paint()
      ..color = ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1.0, s.size * 0.08)
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    if (pts.length == 1) {
      final p = pts.first.position;
      final h = nib * (widthAt(s, pts.first.pressure) / 2);
      canvas.drawLine(p - h, p + h, thin);
      return;
    }

    final path = Path();
    final spine = Path()..moveTo(pts.first.position.dx, pts.first.position.dy);
    for (var i = 1; i < pts.length; i++) {
      final a = pts[i - 1].position;
      final b = pts[i].position;
      final ha = nib * (widthAt(s, pts[i - 1].pressure) / 2);
      final hb = nib * (widthAt(s, pts[i].pressure) / 2);
      var quad = <Offset>[a + ha, b + hb, b - hb, a - ha];
      // Keep every quad wound the same way so the non-zero fill unions them.
      if (_signedArea(quad) < 0) quad = quad.reversed.toList();
      path.addPolygon(quad, true);
      spine.lineTo(b.dx, b.dy);
    }
    canvas.drawPath(path, Paint()..color = ink);
    canvas.drawPath(spine, thin);
  }

  static double _signedArea(List<Offset> poly) {
    var sum = 0.0;
    for (var i = 0; i < poly.length; i++) {
      final p = poly[i];
      final q = poly[(i + 1) % poly.length];
      sum += p.dx * q.dy - q.dx * p.dy;
    }
    return sum / 2;
  }
}
