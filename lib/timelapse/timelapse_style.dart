import 'dart:math' as math;
import 'dart:ui' as ui;

/// Shape of the exported video.
enum TimelapseFormat {
  /// Same shape as the canvas.
  original,

  /// 9:16 portrait, for TikTok, Reels and Shorts.
  portrait,

  /// 1:1.
  square,
}

enum WatermarkCorner { topLeft, topRight, bottomLeft, bottomRight }

/// Trim and speed of the time-lapse, as fractions (0..1) of the drawing's
/// timeline, so they stay put when switching between 30 s and full length.
class TimelapseEdit {
  TimelapseEdit({
    this.trimStart = 0,
    this.trimEnd = 1,
    List<double>? splits,
    List<double>? speeds,
  })  : splits = List<double>.unmodifiable(splits ?? const <double>[]),
        speeds = List<double>.unmodifiable(speeds ?? List<double>.filled((splits?.length ?? 0) + 1, 1)) {
    assert(this.speeds.length == this.splits.length + 1);
  }

  static const List<double> speedChoices = <double>[0.25, 0.5, 1, 2, 4, 8];

  /// Minimum length of a segment and of the kept part.
  static const double minGap = 0.01;

  final double trimStart;
  final double trimEnd;

  /// Segment boundaries, increasing, strictly inside 0..1.
  final List<double> splits;

  /// One speed per segment (splits.length + 1); 2 = twice as fast.
  final List<double> speeds;

  bool get isPlain => trimStart <= 0 && trimEnd >= 1 && speeds.every((s) => s == 1);

  int segmentAt(double f) {
    var i = 0;
    while (i < splits.length && f >= splits[i]) {
      i++;
    }
    return i;
  }

  double speedAt(double f) => speeds[segmentAt(f)];

  double segmentStart(int i) => i == 0 ? 0 : splits[i - 1];
  double segmentEnd(int i) => i == splits.length ? 1 : splits[i];

  TimelapseEdit trimmed(double start, double end) {
    start = start.clamp(0.0, 1.0);
    end = end.clamp(0.0, 1.0);
    if (end - start < minGap) {
      if (start + minGap <= 1) {
        end = start + minGap;
      } else {
        start = end - minGap;
      }
    }
    return TimelapseEdit(trimStart: start, trimEnd: end, splits: splits, speeds: speeds);
  }

  /// Splits the segment containing [f] there; null when too close to an edge.
  TimelapseEdit? splitAt(double f) {
    final i = segmentAt(f);
    if (f - segmentStart(i) < minGap || segmentEnd(i) - f < minGap) return null;
    return TimelapseEdit(
      trimStart: trimStart,
      trimEnd: trimEnd,
      splits: <double>[...splits.take(i), f, ...splits.skip(i)],
      speeds: <double>[...speeds.take(i + 1), speeds[i], ...speeds.skip(i + 1)],
    );
  }

  TimelapseEdit withSpeed(int segment, double speed) => TimelapseEdit(
        trimStart: trimStart,
        trimEnd: trimEnd,
        splits: splits,
        speeds: <double>[for (var i = 0; i < speeds.length; i++) i == segment ? speed : speeds[i]],
      );

  /// Joins [segment] with the next one (keeping its speed).
  TimelapseEdit mergeWithNext(int segment) {
    if (segment >= splits.length) return this;
    return TimelapseEdit(
      trimStart: trimStart,
      trimEnd: trimEnd,
      splits: <double>[...splits.take(segment), ...splits.skip(segment + 1)],
      speeds: <double>[...speeds.take(segment + 1), ...speeds.skip(segment + 2)],
    );
  }
}

/// Text and / or signature drawn over every frame.
class Watermark {
  const Watermark({this.text = '', this.signature, this.corner = WatermarkCorner.bottomRight, this.opacity = 0.85});

  final String text;

  /// Cropped image (e.g. a hand-drawn signature taken from a layer).
  final ui.Image? signature;
  final WatermarkCorner corner;
  final double opacity;

  bool get isEmpty => text.trim().isEmpty && signature == null;

  void paint(ui.Canvas c, ui.Size out) {
    if (isEmpty) return;
    final short = math.min(out.width, out.height);
    final margin = short * 0.04;
    final left = corner == WatermarkCorner.topLeft || corner == WatermarkCorner.bottomLeft;
    final top = corner == WatermarkCorner.topLeft || corner == WatermarkCorner.topRight;

    ui.Paragraph? para;
    var textH = 0.0;
    final t = text.trim();
    if (t.isNotEmpty) {
      final b = ui.ParagraphBuilder(ui.ParagraphStyle(
        textAlign: left ? ui.TextAlign.left : ui.TextAlign.right,
        maxLines: 1,
        ellipsis: '…',
      ))
        ..pushStyle(ui.TextStyle(
          color: ui.Color.fromARGB((255 * opacity).round(), 255, 255, 255),
          fontSize: short * 0.042,
          fontWeight: ui.FontWeight.w600,
          shadows: <ui.Shadow>[
            ui.Shadow(color: const ui.Color(0x99000000), blurRadius: short * 0.006, offset: ui.Offset(0, short * 0.002)),
          ],
        ))
        ..addText(t);
      para = b.build()..layout(ui.ParagraphConstraints(width: out.width - margin * 2));
      textH = para.height;
    }

    var sigW = 0.0;
    var sigH = 0.0;
    final sig = signature;
    if (sig != null) {
      sigH = short * 0.12;
      sigW = sig.width * sigH / sig.height;
      final maxW = out.width * 0.45;
      if (sigW > maxW) {
        sigH *= maxW / sigW;
        sigW = maxW;
      }
    }

    final gap = sig != null && para != null ? short * 0.01 : 0.0;
    final blockH = sigH + gap + textH;
    var y = top ? margin : out.height - margin - blockH;
    if (sig != null) {
      final x = left ? margin : out.width - margin - sigW;
      c.drawImageRect(
        sig,
        ui.Rect.fromLTWH(0, 0, sig.width.toDouble(), sig.height.toDouble()),
        ui.Rect.fromLTWH(x, y, sigW, sigH),
        ui.Paint()
          ..filterQuality = ui.FilterQuality.high
          ..color = ui.Color.fromARGB((255 * opacity).round(), 0, 0, 0),
      );
      y += sigH + gap;
    }
    // The paragraph spans the width between the margins and aligns itself.
    if (para != null) c.drawParagraph(para, ui.Offset(margin, y));
  }
}

/// Output size for [format], at most [maxEdge] on the long side.
(int, int) outputSize(TimelapseFormat format, int canvasW, int canvasH, {int maxEdge = 1280}) {
  int even(double v) => math.max(2, (v / 2).round() * 2);
  switch (format) {
    case TimelapseFormat.original:
      final s = math.min(1.0, maxEdge / math.max(canvasW, canvasH));
      return (even(canvasW * s), even(canvasH * s));
    case TimelapseFormat.portrait:
      return (even(maxEdge * 9 / 16), even(maxEdge.toDouble()));
    case TimelapseFormat.square:
      final e = math.min(maxEdge, 1080);
      return (e, e);
  }
}
