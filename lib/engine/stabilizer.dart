import 'dart:math' as math;
import 'dart:ui';

import '../models/stroke.dart';

/// The three smoothing controls Procreate has, each 0..1.
class SmoothingSettings {
  const SmoothingSettings({
    this.streamLine = 0.3,
    this.stabilization = 0,
    this.motionFiltering = 0,
    this.expression = 0.5,
    this.finishToPen = false,
  });

  /// The line trails the pencil on a short "string". Removes small wobbles,
  /// keeps the line flowing.
  final double streamLine;

  /// Averages the stroke, more the faster you draw: flattens fast lines.
  final double stabilization;

  /// Cuts jitter at any speed (hand tremor) without slowing fast strokes.
  final double motionFiltering;

  /// With [motionFiltering]: lets quick flicks through for a livelier line.
  final double expression;

  /// On lift, draw on to where the pencil left the glass. Off (as in
  /// Procreate) the line ends where it is: no flick to the lift point, so
  /// the end lands where the artist sees it.
  final bool finishToPen;

  bool get isOff => streamLine <= 0 && stabilization <= 0 && motionFiltering <= 0;

  SmoothingSettings copyWith({
    double? streamLine,
    double? stabilization,
    double? motionFiltering,
    double? expression,
    bool? finishToPen,
  }) =>
      SmoothingSettings(
        streamLine: _clamp(streamLine ?? this.streamLine),
        stabilization: _clamp(stabilization ?? this.stabilization),
        motionFiltering: _clamp(motionFiltering ?? this.motionFiltering),
        expression: _clamp(expression ?? this.expression),
        finishToPen: finishToPen ?? this.finishToPen,
      );

  static double _clamp(double v) => v < 0 ? 0 : (v > 1 ? 1 : v);

  Map<String, Object> toJson() => <String, Object>{
        'streamLine': streamLine,
        'stabilization': stabilization,
        'motionFiltering': motionFiltering,
        'expression': expression,
        'finishToPen': finishToPen,
      };

  static SmoothingSettings? fromJson(Object? json) {
    if (json is! Map) return null;
    double v(String k, double d) => json[k] is num ? _clamp((json[k] as num).toDouble()) : d;
    const d = SmoothingSettings();
    return SmoothingSettings(
      streamLine: v('streamLine', d.streamLine),
      stabilization: v('stabilization', d.stabilization),
      motionFiltering: v('motionFiltering', d.motionFiltering),
      expression: v('expression', d.expression),
      finishToPen: json['finishToPen'] == true,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is SmoothingSettings &&
      other.streamLine == streamLine &&
      other.stabilization == stabilization &&
      other.motionFiltering == motionFiltering &&
      other.expression == expression &&
      other.finishToPen == finishToPen;

  @override
  int get hashCode => Object.hash(streamLine, stabilization, motionFiltering, expression, finishToPen);
}

/// Smooths pencil input in three stages, in this order:
///
/// 1. motion filtering: a "1 euro" filter. Slow movement (tremor) is
///    filtered hard, fast movement passes with little lag;
/// 2. stabilization: averaging whose strength grows with drawing speed;
/// 3. StreamLine: a lazy string. The brush tip moves only when the pencil
///    is farther than the string length, then eases towards it.
///
/// Everything runs on real event time (not on the number of events, which
/// changes with the device) and in screen pixels, so the feel is the same
/// at every zoom level.
class Stabilizer {
  Stabilizer(this.settings, {double screenScale = 1}) : _scale = screenScale <= 0 ? 1 : screenScale;

  final SmoothingSettings settings;

  /// Screen pixels per canvas pixel when the stroke started.
  final double _scale;

  // Motion filter state (screen px).
  Offset? _mf;
  Offset _mfVelocity = Offset.zero;
  Offset? _mfRaw;

  // Stabilization state.
  Offset? _st;
  Offset? _stIn;
  double _speed = 0; // smoothed, screen px / s

  // StreamLine state: the brush tip.
  Offset? _tip;
  double _pressure = 1;

  double _lastPressure = 1;
  double _t = 0;
  Offset? _raw; // last raw pencil position (screen px)
  StrokePoint? _out;

  /// Filters advance in steps of at most this long, with the pencil position
  /// interpolated in between: 60 Hz and 240 Hz input then give the same line.
  static const double _substepMs = 2;

  static const double _defaultDtMs = 4;

  /// Length of the string at full StreamLine, in screen px.
  static const double _maxString = 26;

  double get _string => math.pow(settings.streamLine, 1.5) * _maxString;

  StrokePoint start(StrokePoint p, {double? timeMs}) {
    final q = p.position * _scale;
    _mf = q;
    _mfRaw = q;
    _st = q;
    _stIn = q;
    _tip = q;
    _raw = q;
    _pressure = p.pressure;
    _lastPressure = p.pressure;
    _t = timeMs ?? 0;
    _out = p;
    return p;
  }

  /// The next point of the line for raw input [raw] at [timeMs] (event time).
  StrokePoint add(StrokePoint raw, {double? timeMs}) {
    if (_tip == null) return start(raw, timeMs: timeMs);
    final t = timeMs ?? _t + _defaultDtMs;
    // Events can share a timestamp; very long gaps are pauses, not speed.
    final dtMs = (t - _t).clamp(1.0, 50.0).toDouble();
    _t = math.max(_t, t);

    final from = _raw!;
    final to = raw.position * _scale;
    final fromPressure = _lastPressure;
    _raw = to;
    final steps = math.max(1, (dtMs / _substepMs).ceil());
    final dt = dtMs / 1000 / steps;
    for (var i = 1; i <= steps; i++) {
      final u = i / steps;
      var q = Offset.lerp(from, to, u)!;
      final pressure = fromPressure + (raw.pressure - fromPressure) * u;
      q = _motionFilter(q, dt);
      q = _stabilize(q, dt);
      _out = _follow(q, pressure, dt, _string);
    }
    _lastPressure = raw.pressure;
    return _out!;
  }

  /// Points to add when the pencil lifts.
  ///
  /// By default none: the line ends where it is drawn, like Procreate. With
  /// [SmoothingSettings.finishToPen] the line eases on to where the pencil
  /// really stopped (the string shortening), even after a quick stroke whose
  /// filters are still far behind.
  List<StrokePoint> finish() {
    final target = _raw;
    final tip = _tip;
    if (target == null || tip == null || settings.isOff || !settings.finishToPen) return const <StrokePoint>[];
    final out = <StrokePoint>[];
    var string = _string;
    const dt = 0.008;
    for (var i = 0; i < 90; i++) {
      string *= 0.72;
      out.add(_follow(target, _lastPressure, dt, string, catchUp: true));
      if ((_tip! - target).distance < 0.3) break;
    }
    out.add(StrokePoint(target / _scale, _pressure));
    return out;
  }

  // ------------------------------------------------------------ stages

  /// Exact exponential smoothing factor for one step of [dt] seconds.
  static double _alpha(double cutoffHz, double dt) {
    final tau = 1 / (2 * math.pi * cutoffHz);
    return 1 - math.exp(-dt / tau);
  }

  Offset _motionFilter(Offset q, double dt) {
    final amount = settings.motionFiltering;
    final prev = _mf!;
    final prevRaw = _mfRaw!;
    _mfRaw = q;
    if (amount <= 0) {
      _mf = q;
      return q;
    }
    // Speed of the raw input, itself filtered. 1 Hz is the textbook value
    // but needs ~160 ms to notice a fast stroke; 5 Hz reacts in ~30 ms.
    final v = (q - prevRaw) / dt;
    _mfVelocity = Offset.lerp(_mfVelocity, v, _alpha(5.0, dt))!;
    final speed = _mfVelocity.distance;
    // Strong filtering at rest, opened up by speed. Expression opens it more,
    // and matters less as motion filtering goes up (as in Procreate).
    final minCutoff = 9.0 * math.pow(0.04, math.pow(amount, 0.8)).toDouble(); // 9 Hz → 0.36 Hz
    final beta = settings.expression * 0.012 * (1 - 0.75 * amount);
    final cutoff = minCutoff + beta * speed;
    final next = Offset.lerp(prev, q, _alpha(cutoff, dt))!;
    _mf = next;
    return next;
  }

  Offset _stabilize(Offset q, double dt) {
    final amount = settings.stabilization;
    final prev = _st!;
    final instant = (q - _stIn!).distance / dt;
    _stIn = q;
    _speed += (instant - _speed) * (1 - math.exp(-dt / 0.05));
    if (amount <= 0) {
      _st = q;
      return q;
    }
    // Faster drawing → longer averaging window (up to ~110 ms).
    final speedFactor = (_speed / 900).clamp(0.2, 2.2);
    final tau = math.pow(amount, 1.3) * 0.05 * speedFactor;
    final next = Offset.lerp(prev, q, 1 - math.exp(-dt / tau))!;
    _st = next;
    return next;
  }

  StrokePoint _follow(Offset q, double pressure, double dt, double string, {bool catchUp = false}) {
    final tip = _tip!;
    final amount = settings.streamLine;
    var target = tip;
    final d = q - tip;
    final dist = d.distance;
    if (dist > string) target = q - d * (string / dist);
    Offset next;
    if (amount <= 0) {
      next = q;
    } else {
      // Ease towards the end of the string rather than snapping to it.
      final tau = (catchUp ? 0.012 : 0.006) + amount * 0.03;
      next = Offset.lerp(tip, target, 1 - math.exp(-dt / tau))!;
    }
    _tip = next;
    // Pressure eases on a similar clock so width follows the trailing tip.
    if (amount <= 0) {
      _pressure = pressure;
    } else {
      final pTau = 0.012 + amount * 0.035;
      _pressure += (pressure - _pressure) * (1 - math.exp(-dt / pTau));
    }
    return StrokePoint(next / _scale, _pressure);
  }
}

/// Centripetal Catmull-Rom through the stroke points, so a fast stroke (few
/// points far apart) draws as a curve instead of straight pieces. Pressure is
/// interpolated linearly. [maxStep] is the longest straight piece, in canvas
/// pixels.
List<StrokePoint> smoothStrokePoints(List<StrokePoint> pts, {double maxStep = 2.0}) {
  if (pts.length < 3) return pts;
  final out = <StrokePoint>[pts.first];
  for (var i = 0; i < pts.length - 1; i++) {
    final p1 = pts[i].position;
    final p2 = pts[i + 1].position;
    // At the ends, mirror the neighbour instead of repeating the end point
    // (a repeated point distorts the curve's parameter).
    final p0 = i > 0 ? pts[i - 1].position : p1 * 2 - p2;
    final p3 = i + 2 < pts.length ? pts[i + 2].position : p2 * 2 - p1;
    final len = (p2 - p1).distance;
    // The curve is a little longer than the chord between the two points.
    final steps = math.min(64, (len * 1.25 / maxStep).ceil());
    if (steps <= 1) {
      out.add(pts[i + 1]);
      continue;
    }
    final a = pts[i].pressure;
    final b = pts[i + 1].pressure;
    for (var s = 1; s <= steps; s++) {
      final u = s / steps;
      final pos = s == steps ? p2 : _centripetal(p0, p1, p2, p3, u);
      out.add(StrokePoint(pos, a + (b - a) * u));
    }
  }
  return out;
}

Offset _centripetal(Offset p0, Offset p1, Offset p2, Offset p3, double u) {
  double knot(Offset a, Offset b) => math.max(1e-4, math.sqrt((b - a).distance));
  const t0 = 0.0;
  final t1 = t0 + knot(p0, p1);
  final t2 = t1 + knot(p1, p2);
  final t3 = t2 + knot(p2, p3);
  final t = t1 + (t2 - t1) * u;
  Offset mix(Offset a, Offset b, double ta, double tb) => a * ((tb - t) / (tb - ta)) + b * ((t - ta) / (tb - ta));
  final a1 = mix(p0, p1, t0, t1);
  final a2 = mix(p1, p2, t1, t2);
  final a3 = mix(p2, p3, t2, t3);
  final b1 = mix(a1, a2, t0, t2);
  final b2 = mix(a2, a3, t1, t3);
  return mix(b1, b2, t1, t2);
}
