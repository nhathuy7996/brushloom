import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mydraw/engine/flood_fill.dart';
import 'package:mydraw/engine/stabilizer.dart';
import 'package:mydraw/models/stroke.dart';
import 'package:mydraw/state/document.dart';
import 'package:mydraw/timelapse/timelapse_events.dart';

void main() {
  test('flood fill stays inside a closed box', () {
    const w = 10, h = 10;
    final px = Uint8List(w * h * 4);
    // White background, black box outline from (2,2) to (7,7).
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        final o = (y * w + x) * 4;
        final border = (x == 2 || x == 7) && y >= 2 && y <= 7 || (y == 2 || y == 7) && x >= 2 && x <= 7;
        final v = border ? 0 : 255;
        px[o] = v;
        px[o + 1] = v;
        px[o + 2] = v;
        px[o + 3] = 255;
      }
    }
    final out = floodFill(FillRequest(
      pixels: px, width: w, height: h, x: 4, y: 4, tolerance: 10, color: 0xFFFF0000,
    ))!;
    int alphaAt(int x, int y) => out[(y * w + x) * 4 + 3];
    expect(alphaAt(4, 4), 255); // inside
    expect(alphaAt(2, 4), 255); // border pixel covered by the 1px grow
    expect(alphaAt(0, 0), 0); // outside untouched
    expect(alphaAt(9, 9), 0);
  });

  test('flood fill rejects seeds outside the image', () {
    final px = Uint8List(4 * 4 * 4);
    expect(
      floodFill(FillRequest(pixels: px, width: 4, height: 4, x: 5, y: 0, tolerance: 0, color: 0)),
      isNull,
    );
  });

  StrokePoint pt(double x, double y) => StrokePoint(Offset(x, y), 1);

  /// Runs [stab] over points sampled from [path] (t in seconds → screen px)
  /// at [hz] for [seconds]; returns output keyed by time in ms.
  Map<int, Offset> run(Stabilizer stab, Offset Function(double t) path, {required int hz, double seconds = 0.5, double scale = 1}) {
    final out = <int, Offset>{};
    stab.start(StrokePoint(path(0) / scale, 1), timeMs: 0);
    final n = (seconds * hz).round();
    for (var i = 1; i <= n; i++) {
      final t = i / hz;
      final p = stab.add(StrokePoint(path(t) / scale, 1), timeMs: t * 1000);
      out[(t * 1000).round()] = p.position * scale;
    }
    return out;
  }

  test('all smoothing off follows the pencil exactly', () {
    final s = Stabilizer(const SmoothingSettings(streamLine: 0, stabilization: 0, motionFiltering: 0))
      ..start(pt(0, 0), timeMs: 0);
    expect(s.add(pt(50, 20), timeMs: 4).position, const Offset(50, 20));
    expect(s.finish(), isEmpty);
  });

  test('by default lifting ends the line where it is drawn: no flick to the pencil', () {
    final s = Stabilizer(const SmoothingSettings(streamLine: 0.8));
    final out = run(s, (t) => Offset(t * 600, 0), hz: 240, seconds: 0.25);
    expect(out[250]!.dx, lessThan(150 - 5), reason: 'the line trails the pencil while drawing');
    expect(s.finish(), isEmpty, reason: 'nothing is added on lift');

    // Through the document: the committed stroke ends at the last drawn point.
    final doc = DrawingDocument(width: 400, height: 100)
      ..setSmoothing(const SmoothingSettings(streamLine: 0.8, stabilization: 0.4, motionFiltering: 0.3));
    doc.beginStroke(pt(10, 50), timeMs: 0, screenScale: 1);
    for (var i = 1; i <= 60; i++) {
      doc.extendStroke(pt(10 + i * 5.0, 50), timeMs: i * 4.0);
    }
    final drawn = doc.currentStroke!.points.last.position;
    doc.endStroke();
    final stroke = (doc.timelapseEvents.last as StrokeEvent).stroke;
    expect(stroke.points.last.position, drawn);
    expect(drawn.dx, lessThan(310), reason: 'it stopped short of the pencil (x = 310)');
  });

  test('finish to the pencil: StreamLine catches up exactly on lift', () {
    final s = Stabilizer(const SmoothingSettings(streamLine: 0.8, finishToPen: true));
    final out = run(s, (t) => Offset(t * 600, 0), hz: 240, seconds: 0.25);
    final last = out[250]!;
    expect(last.dx, lessThan(150 - 5), reason: 'lags behind the pencil');
    expect(last.dx, greaterThan(100));
    final tail = s.finish();
    expect(tail.last.position, const Offset(150, 0));
    for (var i = 1; i < tail.length; i++) {
      expect(tail[i].position.dx, greaterThanOrEqualTo(tail[i - 1].position.dx - 1e-6), reason: 'no overshoot');
    }
  });

  test('finish to the pencil: a quick flick with strong smoothing ends where the pencil stopped', () {
    const strong = SmoothingSettings(
        streamLine: 0.85, stabilization: 0.5, motionFiltering: 0.5, expression: 0.3, finishToPen: true);
    final s = Stabilizer(strong, screenScale: 0.22)..start(pt(200, 600), timeMs: 1000);
    for (var i = 1; i <= 5; i++) {
      s.add(pt(200 + i * 300, 600 + i * 10), timeMs: 1000 + i * 6.0);
    }
    expect(s.finish().last.position, const Offset(1700, 650));
  });

  test('the feel does not depend on how often the device sends points', () {
    const settings = SmoothingSettings(streamLine: 0.7, stabilization: 0.5, motionFiltering: 0.4);
    Offset circle(double t) => Offset(math.cos(t * 6) * 200, math.sin(t * 6) * 200);
    final slow = run(Stabilizer(settings), circle, hz: 60);
    final fast = run(Stabilizer(settings), circle, hz: 240);
    var worst = 0.0;
    for (final e in slow.entries) {
      if (e.key < 100) continue; // both still settling in
      worst = math.max(worst, (e.value - fast[e.key]!).distance);
    }
    expect(worst, lessThan(3.0), reason: '60 Hz and 240 Hz draw the same line');
  });

  test('the feel does not depend on zoom', () {
    const settings = SmoothingSettings(streamLine: 0.6, stabilization: 0.4, motionFiltering: 0.3);
    Offset wave(double t) => Offset(t * 500, math.sin(t * 20) * 30);
    final zoom1 = run(Stabilizer(settings), wave, hz: 120);
    final zoom3 = run(Stabilizer(settings, screenScale: 3), wave, hz: 120, scale: 3);
    for (final e in zoom1.entries) {
      expect((e.value - zoom3[e.key]!).distance, lessThan(1e-6));
    }
  });

  test('motion filtering removes hand tremor from a slow line', () {
    final rnd = math.Random(7);
    final noise = List<double>.generate(400, (_) => (rnd.nextDouble() - 0.5) * 6);
    Offset shaky(double t) => Offset(t * 150, noise[(t * 240).round() % noise.length]);
    double spread(Iterable<Offset> pts) {
      final ys = pts.map((p) => p.dy).toList();
      final mean = ys.reduce((a, b) => a + b) / ys.length;
      return math.sqrt(ys.map((y) => (y - mean) * (y - mean)).reduce((a, b) => a + b) / ys.length);
    }

    final raw = run(Stabilizer(const SmoothingSettings(streamLine: 0)), shaky, hz: 240, seconds: 1.5);
    final filtered = run(Stabilizer(const SmoothingSettings(streamLine: 0, motionFiltering: 0.6)), shaky, hz: 240, seconds: 1.5);
    final rawSpread = spread(raw.values.skip(30));
    final filteredSpread = spread(filtered.values.skip(30));
    expect(filteredSpread, lessThan(rawSpread * 0.35));
  });

  test('expression lets a fast flick through with less lag', () {
    Offset flick(double t) => Offset(t * 3000, 0);
    final flat = run(Stabilizer(const SmoothingSettings(streamLine: 0, motionFiltering: 0.4, expression: 0)), flick,
        hz: 240, seconds: 0.1);
    final lively = run(Stabilizer(const SmoothingSettings(streamLine: 0, motionFiltering: 0.4, expression: 1)), flick,
        hz: 240, seconds: 0.1);
    expect(300 - lively[100]!.dx, lessThan((300 - flat[100]!.dx) * 0.7));
  });

  test('sparse points are drawn as a smooth curve', () {
    final coarse = <StrokePoint>[
      for (var i = 0; i <= 8; i++) StrokePoint(Offset(math.cos(i * math.pi / 4) * 100, math.sin(i * math.pi / 4) * 100), i / 8),
    ];
    final dense = smoothStrokePoints(coarse);
    expect(dense.first.position, coarse.first.position);
    expect(dense.last.position, coarse.last.position);
    for (var i = 1; i < dense.length; i++) {
      expect((dense[i].position - dense[i - 1].position).distance, lessThanOrEqualTo(2.5), reason: "short pieces");
      // Inner pieces have neighbours on both sides to bend towards; the two
      // end pieces of an open stroke cannot know the curvature beyond them.
      final angle = (math.atan2(dense[i].position.dy, dense[i].position.dx) + 2 * math.pi) % (2 * math.pi);
      if (angle > math.pi / 4 + 0.01 && angle < 7 * math.pi / 4 - 0.01) {
        expect(dense[i].position.distance, closeTo(100, 1.5), reason: 'stays on the circle, not on the octagon');
      }
      expect(dense[i].pressure, greaterThanOrEqualTo(dense[i - 1].pressure - 1e-9));
    }
  });
}
