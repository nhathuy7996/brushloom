import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

/// Where the canvas sits on screen: screen = offset + rotate(canvas * scale).
class ViewTransform extends ChangeNotifier {
  double scale = 1;
  double rotation = 0;
  Offset offset = Offset.zero;
  Size viewport = Size.zero;
  bool initialized = false;

  static Offset rotate(Offset v, double angle) {
    final c = math.cos(angle);
    final s = math.sin(angle);
    return Offset(v.dx * c - v.dy * s, v.dx * s + v.dy * c);
  }

  Offset toScreen(Offset canvasPoint) => offset + rotate(canvasPoint * scale, rotation);

  Offset toCanvas(Offset screenPoint) => rotate(screenPoint - offset, -rotation) / scale;

  void setTransform({required double scale, required double rotation, required Offset offset}) {
    this.scale = scale;
    this.rotation = rotation;
    this.offset = offset;
    notifyListeners();
  }

  void panBy(Offset delta) {
    offset += delta;
    notifyListeners();
  }

  /// Zoom keeping [focal] (screen point) fixed.
  void zoomAt(Offset focal, double factor) {
    final c = toCanvas(focal);
    scale = (scale * factor).clamp(0.05, 30.0).toDouble();
    offset = focal - rotate(c * scale, rotation);
    notifyListeners();
  }

  void fit(Size canvasSize, {bool notify = true}) {
    if (viewport.isEmpty) return;
    scale = math.min(viewport.width / canvasSize.width, viewport.height / canvasSize.height) * 0.85;
    rotation = 0;
    offset = Offset(
      (viewport.width - canvasSize.width * scale) / 2,
      (viewport.height - canvasSize.height * scale) / 2,
    );
    initialized = true;
    if (notify) notifyListeners();
  }
}
