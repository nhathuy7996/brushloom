import 'dart:math' as math;
import 'dart:ui';

/// A virtual camera that follows where the artist is drawing: it frames the
/// stroke in progress together with the last few strokes, eases smoothly
/// (in video time) and pulls back to the whole picture at the end.
class FollowCamera {
  FollowCamera({required this.canvas, required this.aspect, this.enabled = true}) : _view = fitAll(canvas, aspect);

  /// Canvas bounds (0, 0, width, height).
  final Rect canvas;

  /// Output width / height.
  final double aspect;
  final bool enabled;

  /// Smallest view, as a part of the canvas's long side.
  static const double minFraction = 0.42;

  /// Extra room around the work, as a part of its size.
  static const double padding = 0.35;

  /// Easing time constant in video seconds.
  static const double tau = 0.55;

  /// How many finished strokes stay in the frame.
  static const int memory = 3;

  final List<Rect> _recent = <Rect>[];
  Rect _view;
  bool _wide = false;

  /// What the current frame shows, in canvas coordinates.
  Rect get view => enabled ? _view : fitAll(canvas, aspect);

  /// Smallest rect of [aspect] around the whole [canvas] (centered).
  static Rect fitAll(Rect canvas, double aspect) {
    var w = canvas.width;
    var h = w / aspect;
    if (h < canvas.height) {
      h = canvas.height;
      w = h * aspect;
    }
    return Rect.fromCenter(center: canvas.center, width: w, height: h);
  }

  void strokeDone(Rect bounds) {
    if (bounds.isEmpty) return;
    _recent.add(bounds);
    if (_recent.length > memory) _recent.removeAt(0);
    _wide = false;
  }

  /// Something that changes the whole picture (fill, undo, layer op…).
  void wholePicture() => _wide = true;

  /// Where the camera wants to be for this activity.
  Rect target(Rect? active, {bool end = false}) {
    final all = fitAll(canvas, aspect);
    if (end || _wide && active == null) return all;
    Rect? work = active;
    for (final r in _recent) {
      work = work == null ? r : work.expandToInclude(r);
    }
    if (work == null) return all;
    work = work.intersect(canvas.inflate(math.max(canvas.width, canvas.height) * 0.05));
    if (work.isEmpty) return all;

    final pad = math.max(work.width, work.height) * padding;
    var w = work.width + pad * 2;
    var h = work.height + pad * 2;
    if (w / h < aspect) {
      w = h * aspect;
    } else {
      h = w / aspect;
    }
    final minLong = math.max(canvas.width, canvas.height) * minFraction;
    if (math.max(w, h) < minLong) {
      final s = minLong / math.max(w, h);
      w *= s;
      h *= s;
    }
    if (w > all.width) {
      w = all.width;
      h = all.height;
    }
    // Stay over the canvas where the view is smaller than it, else center.
    double place(double c, double size, double lo, double hi) =>
        size >= hi - lo ? (lo + hi) / 2 : c.clamp(lo + size / 2, hi - size / 2);
    final cx = place(work.center.dx, w, canvas.left, canvas.right);
    final cy = place(work.center.dy, h, canvas.top, canvas.bottom);
    return Rect.fromCenter(center: Offset(cx, cy), width: w, height: h);
  }

  /// Moves the camera one frame of [dtSeconds] towards [target]. Returns
  /// whether the view changed visibly.
  bool step(Rect target, double dtSeconds) {
    if (!enabled) return false;
    final a = 1 - math.exp(-dtSeconds / tau);
    final c = Offset.lerp(_view.center, target.center, a)!;
    // Zoom in log space so zooming in and out feel the same.
    final w = math.exp(_lerp(math.log(_view.width), math.log(target.width), a));
    final next = Rect.fromCenter(center: c, width: w, height: w / aspect);
    final moved = (next.center - _view.center).distance > 0.05 || (next.width - _view.width).abs() > 0.05;
    _view = next;
    return moved;
  }

  static double _lerp(double a, double b, double t) => a + (b - a) * t;
}
