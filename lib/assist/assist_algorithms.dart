import 'dart:math' as math;
import 'dart:typed_data';

// On-device "assistant" algorithms. Pure Dart on RGBA bytes, so they run
// in a background isolate via `compute` and nothing leaves the device.
// Layer pixels come premultiplied (see DrawingDocument.layerRgba); the
// algorithms only test alpha / darkness and clear pixels, which works the
// same either way.

// ============================================================ flat colours

class FlatRequest {
  const FlatRequest({
    required this.rgba,
    required this.width,
    required this.height,
    required this.colors,
    this.gap = 2,
    this.fillBackground = false,
  });

  /// The line art layer.
  final Uint8List rgba;
  final int width;
  final int height;

  /// ARGB32 colours given to the regions in turn.
  final List<int> colors;

  /// Gaps in the lines up to about 2 x [gap] px are treated as closed.
  final int gap;

  /// Also colour the area outside the drawing (touching the edges).
  final bool fillBackground;
}

class FlatResult {
  const FlatResult(this.rgba, this.regions);

  /// Flat colours, opaque inside regions (and under the lines), clear
  /// elsewhere.
  final Uint8List rgba;
  final int regions;
}

/// Ink pixels of a line layer. A transparent layer: drawn pixels. A layer
/// painted on white (e.g. a scan): dark pixels.
Uint8List inkMask(Uint8List rgba, int width, int height) {
  final n = width * height;
  var opaque = 0;
  for (var i = 0; i < n; i += 7) {
    if (rgba[i * 4 + 3] > 200) opaque++;
  }
  final onPaper = opaque > (n / 7) * 0.9;
  final mask = Uint8List(n);
  for (var i = 0; i < n; i++) {
    final o = i * 4;
    final a = rgba[o + 3];
    if (onPaper) {
      final luma = (rgba[o] * 299 + rgba[o + 1] * 587 + rgba[o + 2] * 114) ~/ 1000;
      if (a > 96 && luma < 170) mask[i] = 1;
    } else if (a >= 96) {
      mask[i] = 1;
    }
  }
  return mask;
}

/// "No ink seen yet". Not `-1 << 30`: on the web shifts give unsigned
/// 32-bit results, which made that a huge positive number.
const int _never = -1000000000;

/// Square dilation of a 0/1 mask by [r] px (separable max filter).
Uint8List dilate(Uint8List mask, int width, int height, int r) {
  if (r <= 0) return Uint8List.fromList(mask);
  // Scanning ahead by r: `last` is the last ink at or before t + r, so
  // there is ink in [t - r, t + r] exactly when t - last <= r.
  final tmp = Uint8List(mask.length);
  for (var y = 0; y < height; y++) {
    final row = y * width;
    var last = _never;
    for (var x = 0; x < width + r; x++) {
      if (x < width && mask[row + x] == 1) last = x;
      final t = x - r;
      if (t >= 0 && t - last <= r) tmp[row + t] = 1;
    }
  }
  final out = Uint8List(mask.length);
  for (var x = 0; x < width; x++) {
    var last = _never;
    for (var y = 0; y < height + r; y++) {
      if (y < height && tmp[y * width + x] == 1) last = y;
      final t = y - r;
      if (t >= 0 && t - last <= r) out[t * width + x] = 1;
    }
  }
  return out;
}

/// Splits the picture into the areas enclosed by the line art and gives
/// each a flat colour, extended under the lines so no halo shows.
FlatResult flatColors(FlatRequest r) {
  final w = r.width;
  final h = r.height;
  final n = w * h;
  final ink = dilate(inkMask(r.rgba, w, h), w, h, r.gap);

  // Label the open areas (4-connected). -1: background, 0: ink or tiny.
  final labels = Int32List(n);
  final stack = Int32List(n);
  final minArea = math.max(24, (n * 0.00004).round());
  var next = 0;
  for (var start = 0; start < n; start++) {
    if (ink[start] == 1 || labels[start] != 0) continue;
    final id = ++next;
    var sp = 0;
    stack[sp++] = start;
    labels[start] = id;
    var area = 0;
    var edge = false;
    final members = <int>[];
    while (sp > 0) {
      final p = stack[--sp];
      members.add(p);
      area++;
      final x = p % w;
      final y = p ~/ w;
      if (x == 0 || y == 0 || x == w - 1 || y == h - 1) edge = true;
      void visit(int q) {
        if (ink[q] == 0 && labels[q] == 0) {
          labels[q] = id;
          stack[sp++] = q;
        }
      }

      if (x > 0) visit(p - 1);
      if (x < w - 1) visit(p + 1);
      if (y > 0) visit(p - w);
      if (y < h - 1) visit(p + w);
    }
    if (edge && !r.fillBackground) {
      for (final p in members) {
        labels[p] = -1;
      }
      next--;
    } else if (area < minArea) {
      // Specks inside the lines: let a neighbouring area take them.
      for (final p in members) {
        labels[p] = 0;
      }
      next--;
    }
  }

  // Grow the areas into ink and tiny pixels, breadth first so each pixel
  // joins the nearest area.
  final queue = Int32List(n);
  var qh = 0;
  var qt = 0;
  for (var p = 0; p < n; p++) {
    if (labels[p] > 0) {
      final x = p % w;
      final y = p ~/ w;
      if ((x > 0 && labels[p - 1] == 0) ||
          (x < w - 1 && labels[p + 1] == 0) ||
          (y > 0 && labels[p - w] == 0) ||
          (y < h - 1 && labels[p + w] == 0)) {
        queue[qt++] = p;
      }
    }
  }
  while (qh < qt) {
    final p = queue[qh++];
    final id = labels[p];
    final x = p % w;
    final y = p ~/ w;
    void grow(int q) {
      if (labels[q] == 0) {
        labels[q] = id;
        queue[qt++] = q;
      }
    }

    if (x > 0) grow(p - 1);
    if (x < w - 1) grow(p + 1);
    if (y > 0) grow(p - w);
    if (y < h - 1) grow(p + w);
  }

  // Colours: by first appearance, so neighbours tend to differ.
  final colorOf = <int, int>{};
  final out = Uint8List(n * 4);
  for (var p = 0; p < n; p++) {
    final id = labels[p];
    if (id <= 0) continue;
    final c = colorOf.putIfAbsent(id, () => r.colors[colorOf.length % r.colors.length]);
    final o = p * 4;
    out[o] = (c >> 16) & 0xFF;
    out[o + 1] = (c >> 8) & 0xFF;
    out[o + 2] = c & 0xFF;
    out[o + 3] = 255;
  }
  return FlatResult(out, colorOf.length);
}

/// Soft, clearly different colours for flats (golden-angle hues).
List<int> flatPalette(int count, {int seed = 0}) {
  return <int>[
    for (var i = 0; i < count; i++)
      hslToArgb(((seed * 47 + i * 137.508) % 360), 0.42 + (i % 3) * 0.08, i.isEven ? 0.74 : 0.64),
  ];
}

// ============================================================ line cleanup

class CleanRequest {
  const CleanRequest({
    required this.rgba,
    required this.width,
    required this.height,
    this.minSpeck = 12,
    this.faintAlpha = 0,
  });

  final Uint8List rgba;
  final int width;
  final int height;

  /// Blobs of ink smaller than this (px) are removed.
  final int minSpeck;

  /// Pixels fainter than this alpha are removed (0: keep all).
  final int faintAlpha;
}

class CleanResult {
  const CleanResult(this.rgba, this.specks, this.pixels);

  final Uint8List rgba;

  /// Blobs removed.
  final int specks;

  /// Pixels cleared in all.
  final int pixels;
}

/// Removes stray dots and faint smudges from a line layer. Lines are not
/// touched otherwise, so nothing the artist meant is redrawn.
CleanResult cleanLines(CleanRequest r) {
  final w = r.width;
  final h = r.height;
  final n = w * h;
  final out = Uint8List.fromList(r.rgba);
  var cleared = 0;
  if (r.faintAlpha > 0) {
    for (var p = 0; p < n; p++) {
      final a = out[p * 4 + 3];
      if (a != 0 && a < r.faintAlpha) {
        out[p * 4] = out[p * 4 + 1] = out[p * 4 + 2] = out[p * 4 + 3] = 0;
        cleared++;
      }
    }
  }
  // 8-connected blobs of visible ink (soft edges count as part of a blob).
  final seen = Uint8List(n);
  final stack = Int32List(n);
  var specks = 0;
  for (var start = 0; start < n; start++) {
    if (seen[start] == 1 || out[start * 4 + 3] < 8) continue;
    var sp = 0;
    stack[sp++] = start;
    seen[start] = 1;
    final members = <int>[];
    while (sp > 0) {
      final p = stack[--sp];
      members.add(p);
      final x = p % w;
      final y = p ~/ w;
      for (var dy = -1; dy <= 1; dy++) {
        final yy = y + dy;
        if (yy < 0 || yy >= h) continue;
        for (var dx = -1; dx <= 1; dx++) {
          final xx = x + dx;
          if (xx < 0 || xx >= w || (dx == 0 && dy == 0)) continue;
          final q = yy * w + xx;
          if (seen[q] == 0 && out[q * 4 + 3] >= 8) {
            seen[q] = 1;
            stack[sp++] = q;
          }
        }
      }
    }
    if (members.length <= r.minSpeck) {
      for (final p in members) {
        out[p * 4] = out[p * 4 + 1] = out[p * 4 + 2] = out[p * 4 + 3] = 0;
      }
      specks++;
      cleared += members.length;
    }
  }
  return CleanResult(out, specks, cleared);
}

// ================================================================ palettes

/// Main colours of a picture (k-means on a sample), most common first.
/// Transparent pixels and the white paper are left out.
List<int> extractPalette(Uint8List rgba, int width, int height, {int k = 6}) {
  final samples = <List<double>>[];
  final n = width * height;
  final step = math.max(1, n ~/ 6000);
  for (var p = 0; p < n; p += step) {
    final o = p * 4;
    if (rgba[o + 3] < 128) continue;
    final r = rgba[o], g = rgba[o + 1], b = rgba[o + 2];
    if (r > 242 && g > 242 && b > 242) continue;
    samples.add(<double>[r.toDouble(), g.toDouble(), b.toDouble()]);
  }
  if (samples.isEmpty) return const <int>[];
  k = math.min(k, samples.length);

  // k-means++ start, deterministic.
  final rnd = math.Random(7);
  final centers = <List<double>>[samples[rnd.nextInt(samples.length)]];
  double d2(List<double> a, List<double> b) {
    final x = a[0] - b[0], y = a[1] - b[1], z = a[2] - b[2];
    return x * x + y * y + z * z;
  }

  while (centers.length < k) {
    final dist = <double>[for (final s in samples) centers.map((c) => d2(s, c)).reduce(math.min)];
    final total = dist.fold<double>(0, (a, b) => a + b);
    if (total == 0) break;
    var pick = rnd.nextDouble() * total;
    var i = 0;
    while (i < dist.length - 1 && pick > dist[i]) {
      pick -= dist[i];
      i++;
    }
    centers.add(List<double>.of(samples[i]));
  }
  final assign = List<int>.filled(samples.length, 0);
  for (var iter = 0; iter < 12; iter++) {
    for (var i = 0; i < samples.length; i++) {
      var best = 0;
      var bestD = double.infinity;
      for (var c = 0; c < centers.length; c++) {
        final d = d2(samples[i], centers[c]);
        if (d < bestD) {
          bestD = d;
          best = c;
        }
      }
      assign[i] = best;
    }
    for (var c = 0; c < centers.length; c++) {
      var r = 0.0, g = 0.0, b = 0.0, m = 0;
      for (var i = 0; i < samples.length; i++) {
        if (assign[i] != c) continue;
        r += samples[i][0];
        g += samples[i][1];
        b += samples[i][2];
        m++;
      }
      if (m > 0) centers[c] = <double>[r / m, g / m, b / m];
    }
  }
  final counts = List<int>.filled(centers.length, 0);
  for (final a in assign) {
    counts[a]++;
  }
  final order = List<int>.generate(centers.length, (i) => i)..sort((a, b) => counts[b].compareTo(counts[a]));
  final out = <int>[];
  for (final i in order) {
    if (counts[i] == 0) continue;
    final c = centers[i];
    final argb = 0xFF000000 | (c[0].round() << 16) | (c[1].round() << 8) | c[2].round();
    // Skip near-duplicates.
    if (out.any((o) => _rgbDistance(o, argb) < 18)) continue;
    out.add(argb);
  }
  return out;
}

double _rgbDistance(int a, int b) {
  final dr = ((a >> 16) & 0xFF) - ((b >> 16) & 0xFF);
  final dg = ((a >> 8) & 0xFF) - ((b >> 8) & 0xFF);
  final db = (a & 0xFF) - (b & 0xFF);
  return math.sqrt((dr * dr + dg * dg + db * db).toDouble());
}

enum Harmony { complementary, analogous, triadic, splitComplementary, shades }

/// Colours that go with [argb] by colour theory.
List<int> harmony(int argb, Harmony kind) {
  final (h, s, l) = argbToHsl(argb);
  final sat = math.max(s, 0.25);
  switch (kind) {
    case Harmony.complementary:
      return <int>[argb, hslToArgb(h + 180, sat, l), hslToArgb(h, sat * 0.6, math.min(0.92, l + 0.25)), hslToArgb(h + 180, sat * 0.8, math.max(0.15, l - 0.2))];
    case Harmony.analogous:
      return <int>[hslToArgb(h - 30, sat, l), argb, hslToArgb(h + 30, sat, l), hslToArgb(h + 60, sat * 0.9, l)];
    case Harmony.triadic:
      return <int>[argb, hslToArgb(h + 120, sat, l), hslToArgb(h + 240, sat, l)];
    case Harmony.splitComplementary:
      return <int>[argb, hslToArgb(h + 150, sat, l), hslToArgb(h + 210, sat, l)];
    case Harmony.shades:
      return <int>[for (final ll in <double>[0.15, 0.3, 0.45, 0.6, 0.75, 0.88]) hslToArgb(h, s, ll)];
  }
}

(double, double, double) argbToHsl(int argb) {
  final r = ((argb >> 16) & 0xFF) / 255;
  final g = ((argb >> 8) & 0xFF) / 255;
  final b = (argb & 0xFF) / 255;
  final mx = math.max(r, math.max(g, b));
  final mn = math.min(r, math.min(g, b));
  final l = (mx + mn) / 2;
  if (mx == mn) return (0, 0, l);
  final d = mx - mn;
  final s = l > 0.5 ? d / (2 - mx - mn) : d / (mx + mn);
  double h;
  if (mx == r) {
    h = (g - b) / d + (g < b ? 6 : 0);
  } else if (mx == g) {
    h = (b - r) / d + 2;
  } else {
    h = (r - g) / d + 4;
  }
  return (h * 60, s, l);
}

int hslToArgb(double h, double s, double l) {
  h = ((h % 360) + 360) % 360 / 360;
  s = s.clamp(0.0, 1.0);
  l = l.clamp(0.0, 1.0);
  double hue(double p, double q, double t) {
    if (t < 0) t += 1;
    if (t > 1) t -= 1;
    if (t < 1 / 6) return p + (q - p) * 6 * t;
    if (t < 1 / 2) return q;
    if (t < 2 / 3) return p + (q - p) * (2 / 3 - t) * 6;
    return p;
  }

  double r, g, b;
  if (s == 0) {
    r = g = b = l;
  } else {
    final q = l < 0.5 ? l * (1 + s) : l + s - l * s;
    final p = 2 * l - q;
    r = hue(p, q, h + 1 / 3);
    g = hue(p, q, h);
    b = hue(p, q, h - 1 / 3);
  }
  return 0xFF000000 | ((r * 255).round() << 16) | ((g * 255).round() << 8) | (b * 255).round();
}
