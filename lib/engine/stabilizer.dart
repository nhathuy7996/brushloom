import 'dart:math' as math;
import 'dart:ui';

import '../models/stroke.dart';

/// StreamLine-style stabilization: the drawn point is pulled towards the
/// finger / pencil instead of jumping to it, which smooths out shaky lines.
class Stabilizer {
  Stabilizer(double amount) : amount = amount < 0 ? 0 : (amount > 1 ? 1 : amount);

  /// 0 = off, 1 = maximum smoothing.
  final double amount;

  Offset? _pos;
  double _pressure = 1;
  StrokePoint? _lastRaw;

  StrokePoint start(StrokePoint p) {
    _pos = p.position;
    _pressure = p.pressure;
    _lastRaw = p;
    return p;
  }

  StrokePoint add(StrokePoint raw) {
    _lastRaw = raw;
    final pos = _pos;
    if (pos == null) return start(raw);
    final follow = 1.0 - amount * 0.94;
    final next = Offset.lerp(pos, raw.position, follow)!;
    _pos = next;
    _pressure += (raw.pressure - _pressure) * math.min(1.0, follow + 0.35);
    return StrokePoint(next, _pressure);
  }

  /// When the pencil lifts, let the line catch up to where it actually ended.
  List<StrokePoint> finish() {
    final pos = _pos;
    final last = _lastRaw;
    if (pos == null || last == null || amount <= 0) return const <StrokePoint>[];
    final dist = (last.position - pos).distance;
    if (dist < 0.5) return const <StrokePoint>[];
    final steps = math.min(64, (dist / 2).ceil());
    return <StrokePoint>[
      for (var i = 1; i <= steps; i++)
        StrokePoint(Offset.lerp(pos, last.position, i / steps)!, _pressure),
    ];
  }
}
