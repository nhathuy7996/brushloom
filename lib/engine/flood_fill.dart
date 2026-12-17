import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

/// Input for [floodFill]; sent to a background isolate via `compute`.
class FillRequest {
  const FillRequest({
    required this.pixels,
    required this.width,
    required this.height,
    required this.x,
    required this.y,
    required this.tolerance,
    required this.color,
  });

  /// RGBA bytes of the image used to find the region (all visible layers).
  final Uint8List pixels;
  final int width;
  final int height;
  final int x;
  final int y;

  /// Max per-channel difference, 0..255.
  final int tolerance;

  /// ARGB32 fill colour.
  final int color;
}

/// Scanline flood fill. Returns an RGBA image (same size) that is the fill
/// colour inside the region and transparent elsewhere, or null if the seed is
/// outside the image. The region is grown by 1px so it tucks under
/// anti-aliased line edges instead of leaving a halo.
Uint8List? floodFill(FillRequest r) {
  final w = r.width;
  final h = r.height;
  if (r.x < 0 || r.y < 0 || r.x >= w || r.y >= h) return null;
  final src = r.pixels;
  final seed = r.y * w + r.x;
  final so = seed * 4;
  final sr = src[so], sg = src[so + 1], sb = src[so + 2], sa = src[so + 3];
  final tol = r.tolerance;

  bool match(int i) {
    final o = i * 4;
    return (src[o] - sr).abs() <= tol &&
        (src[o + 1] - sg).abs() <= tol &&
        (src[o + 2] - sb).abs() <= tol &&
        (src[o + 3] - sa).abs() <= tol;
  }

  final mask = Uint8List(w * h);
  final stack = <int>[seed];

  void scan(int rowStart, int lx, int rx) {
    var inRun = false;
    for (var x = lx; x <= rx; x++) {
      final j = rowStart + x;
      if (mask[j] == 0 && match(j)) {
        if (!inRun) {
          stack.add(j);
          inRun = true;
        }
      } else {
        inRun = false;
      }
    }
  }

  while (stack.isNotEmpty) {
    final i = stack.removeLast();
    if (mask[i] != 0) continue;
    final y = i ~/ w;
    final row = y * w;
    var lx = i - row;
    var rx = lx;
    while (lx > 0 && mask[row + lx - 1] == 0 && match(row + lx - 1)) {
      lx--;
    }
    while (rx < w - 1 && mask[row + rx + 1] == 0 && match(row + rx + 1)) {
      rx++;
    }
    for (var x = lx; x <= rx; x++) {
      mask[row + x] = 1;
    }
    if (y > 0) scan(row - w, lx, rx);
    if (y < h - 1) scan(row + w, lx, rx);
  }

  final out = Uint8List(w * h * 4);
  final cr = (r.color >> 16) & 0xff;
  final cg = (r.color >> 8) & 0xff;
  final cb = r.color & 0xff;

  void put(int i) {
    final o = i * 4;
    out[o] = cr;
    out[o + 1] = cg;
    out[o + 2] = cb;
    out[o + 3] = 255;
  }

  for (var y = 0; y < h; y++) {
    final row = y * w;
    for (var x = 0; x < w; x++) {
      final i = row + x;
      if (mask[i] == 0) continue;
      put(i);
      if (x > 0) put(i - 1);
      if (x < w - 1) put(i + 1);
      if (y > 0) put(i - w);
      if (y < h - 1) put(i + w);
    }
  }
  return out;
}

Future<ui.Image> imageFromRgba(Uint8List pixels, int width, int height) {
  final completer = Completer<ui.Image>();
  ui.decodeImageFromPixels(pixels, width, height, ui.PixelFormat.rgba8888, completer.complete);
  return completer.future;
}
