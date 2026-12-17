import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mydraw/engine/flood_fill.dart';
import 'package:mydraw/engine/stabilizer.dart';
import 'package:mydraw/models/stroke.dart';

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

  test('stabilizer lags behind and catches up on finish', () {
    final s = Stabilizer(0.8)..start(const StrokePoint(Offset.zero, 1));
    final p = s.add(const StrokePoint(Offset(100, 0), 1));
    expect(p.position.dx, greaterThan(0));
    expect(p.position.dx, lessThan(100));
    final tail = s.finish();
    expect(tail.last.position.dx, closeTo(100, 0.001));
  });

  test('stabilizer at 0 follows exactly', () {
    final s = Stabilizer(0)..start(const StrokePoint(Offset.zero, 1));
    expect(s.add(const StrokePoint(Offset(50, 20), 1)).position, const Offset(50, 20));
    expect(s.finish(), isEmpty);
  });
}
