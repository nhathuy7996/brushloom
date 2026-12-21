import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mydraw/assist/assist_algorithms.dart';

const int w = 120, h = 70;

Uint8List blank() => Uint8List(w * h * 4);

void ink(Uint8List px, int x, int y, [int a = 255]) {
  final o = (y * w + x) * 4;
  px[o + 3] = a; // black ink
}

/// Square outline, 2 px thick, optionally with a gap in its top side.
void box(Uint8List px, int x0, int y0, int x1, int y1, {int gap = 0}) {
  for (var x = x0; x <= x1; x++) {
    for (var t = 0; t < 2; t++) {
      final mid = (x0 + x1) ~/ 2;
      if (gap == 0 || (x - mid).abs() > gap ~/ 2) ink(px, x, y0 + t);
      ink(px, x, y1 - t);
    }
  }
  for (var y = y0; y <= y1; y++) {
    for (var t = 0; t < 2; t++) {
      ink(px, x0 + t, y);
      ink(px, x1 - t, y);
    }
  }
}

int alphaAt(Uint8List px, int x, int y) => px[(y * w + x) * 4 + 3];
int colorAt(Uint8List px, int x, int y) {
  final o = (y * w + x) * 4;
  return (px[o] << 16) | (px[o + 1] << 8) | px[o + 2];
}

void main() {
  test('dilate grows a dot into a square', () {
    final m = Uint8List(w * h)..[30 * w + 40] = 1;
    final d = dilate(m, w, h, 2);
    var count = 0;
    for (final v in d) {
      count += v;
    }
    expect(count, 25);
    expect(d[28 * w + 38], 1);
    expect(d[27 * w + 40], 0);
  });

  test('flats: one colour per closed area, under the lines, gaps closed', () {
    final px = blank();
    box(px, 5, 5, 50, 60);
    box(px, 60, 5, 110, 60, gap: 3); // a small gap in the top line
    final r = flatColors(FlatRequest(rgba: px, width: w, height: h, colors: flatPalette(8), gap: 2));
    expect(r.regions, 2);
    expect(alphaAt(r.rgba, 25, 30), 255, reason: 'inside the first box');
    expect(alphaAt(r.rgba, 85, 30), 255, reason: 'the gap was closed, so the second box is filled');
    expect(colorAt(r.rgba, 25, 30), isNot(colorAt(r.rgba, 85, 30)));
    expect(alphaAt(r.rgba, 5, 30), 255, reason: 'under the line, no halo');
    expect(alphaAt(r.rgba, 55, 30), 0, reason: 'background stays clear');
    expect(alphaAt(r.rgba, 2, 66), 0);

    final none = flatColors(FlatRequest(rgba: px, width: w, height: h, colors: flatPalette(8), gap: 0));
    expect(none.regions, 1, reason: 'without gap closing the open box leaks into the background');

    final all = flatColors(
        FlatRequest(rgba: px, width: w, height: h, colors: flatPalette(8), gap: 2, fillBackground: true));
    expect(all.regions, 3);
    expect(alphaAt(all.rgba, 55, 30), 255);
  });

  test('cleanup removes specks and faint smudges, keeps the lines', () {
    final px = blank();
    for (var x = 10; x < 100; x++) {
      ink(px, x, 30);
      ink(px, x, 31);
    }
    ink(px, 50, 10); // single dots
    ink(px, 51, 10);
    ink(px, 80, 50);
    for (var x = 20; x < 40; x++) {
      ink(px, x, 60, 12); // a faint smudge
    }
    final r = cleanLines(CleanRequest(rgba: px, width: w, height: h, minSpeck: 6, faintAlpha: 30));
    expect(r.specks, 2);
    expect(alphaAt(r.rgba, 50, 10), 0);
    expect(alphaAt(r.rgba, 80, 50), 0);
    expect(alphaAt(r.rgba, 30, 60), 0, reason: 'faint smudge');
    expect(alphaAt(r.rgba, 60, 30), 255, reason: 'the line stays');
    expect(r.pixels, 3 + 20);
  });

  test('palette from a picture, and colour harmonies', () {
    final px = blank();
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        final o = (y * w + x) * 4;
        if (x < 40) {
          px[o] = 230; // red
          px[o + 1] = 30;
          px[o + 2] = 40;
        } else if (x < 80) {
          px[o] = 30; // blue
          px[o + 1] = 60;
          px[o + 2] = 220;
        } else {
          px[o] = px[o + 1] = px[o + 2] = 255; // paper
        }
        px[o + 3] = 255;
      }
    }
    final p = extractPalette(px, w, h, k: 4);
    bool near(int c, int r, int g, int b) =>
        ((c >> 16 & 0xFF) - r).abs() < 20 && ((c >> 8 & 0xFF) - g).abs() < 20 && ((c & 0xFF) - b).abs() < 20;
    expect(p.any((c) => near(c, 230, 30, 40)), isTrue);
    expect(p.any((c) => near(c, 30, 60, 220)), isTrue);
    expect(p.any((c) => near(c, 255, 255, 255)), isFalse, reason: 'paper is left out');

    final comp = harmony(0xFFFF0000, Harmony.complementary);
    expect(comp[1] & 0xFFFFFF, 0x00FFFF);
    expect(harmony(0xFF3366CC, Harmony.triadic).length, 3);
    final (hh, ss, ll) = argbToHsl(hslToArgb(200, 0.5, 0.4));
    expect(hh, closeTo(200, 1.5));
    expect(ss, closeTo(0.5, 0.02));
    expect(ll, closeTo(0.4, 0.01));
  });
}
