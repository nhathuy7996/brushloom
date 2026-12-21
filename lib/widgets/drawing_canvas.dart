import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../engine/stroke_renderer.dart';
import '../models/brush.dart';
import '../models/stroke.dart';
import '../state/document.dart';
import '../state/view_transform.dart';

/// The drawing surface.
///
/// Input rules (similar to Procreate):
/// * Apple Pencil (stylus) always draws. While it draws, touches are ignored
///   (palm rejection).
/// * One finger draws if "finger drawing" is on, otherwise it pans.
/// * Two fingers: pinch to zoom, rotate, move. A quick two-finger tap = undo.
/// * Three-finger quick tap = redo.
/// * Mouse (desktop testing): left button draws, wheel zooms.
/// * Touch and hold one finger still = eyedropper (or use the eyedropper tool
///   and tap/drag with anything).
/// * Move tool: pencil, mouse or one finger drags the active layer's pixels.
class DrawingCanvas extends StatefulWidget {
  const DrawingCanvas({super.key, required this.document, required this.view});

  final DrawingDocument document;
  final ViewTransform view;

  @override
  State<DrawingCanvas> createState() => _DrawingCanvasState();
}

class _DrawingCanvasState extends State<DrawingCanvas> {
  /// A finger stroke younger than this is cancelled if a second finger lands
  /// (so a two-finger tap for undo does not leave a dot).
  static const Duration _cancelWindow = Duration(milliseconds: 250);
  static const Duration _tapMaxDuration = Duration(milliseconds: 350);

  final Map<int, Offset> _touches = <int, Offset>{};
  final Set<int> _ignored = <int>{};

  int? _drawPointer;
  bool _drawIsTouch = false;

  /// Canvas point where a layer move started (move tool), else null.
  Offset? _moveFrom;
  DateTime _drawStart = DateTime.now();

  bool _gesture = false;
  int _maxTouches = 0;
  DateTime _touchStart = DateTime.now();
  double _travel = 0;
  ({double scale, double rotation, Offset offset})? _viewAtTouchStart;

  Offset _bFocal = Offset.zero;
  double _bDist = 1;
  double _bAngle = 0;
  double _bScale = 1;
  double _bRot = 0;
  Offset _bCanvasFocal = Offset.zero;

  int? _tapPointer;
  Offset _tapPos = Offset.zero;
  DateTime _tapTime = DateTime.now();

  // ---- eyedropper
  static const Duration _holdDelay = Duration(milliseconds: 450);
  Timer? _holdTimer;
  int? _eyePointer;
  ColorSampler? _sampler;
  Future<ColorSampler?>? _samplerFuture;
  final _Loupe _loupe = _Loupe();

  DrawingDocument get doc => widget.document;
  ViewTransform get view => widget.view;

  @override
  void dispose() {
    _holdTimer?.cancel();
    _loupe.dispose();
    super.dispose();
  }

  void _startEyedrop(int pointer, Offset screenPos) {
    _holdTimer?.cancel();
    _eyePointer = pointer;
    _sampler = null;
    final future = doc.createColorSampler();
    _samplerFuture = future;
    future.then((s) {
      if (!mounted || _samplerFuture != future) return;
      _sampler = s;
      _sampleAt(_loupe.position);
    });
    _loupe.update(screenPos, null);
  }

  void _sampleAt(Offset? screenPos) {
    if (screenPos == null) return;
    final c = _sampler?.colorAt(view.toCanvas(screenPos));
    _loupe.update(screenPos, c ?? _loupe.color);
  }

  void _finishEyedrop({required bool commit}) {
    final color = _loupe.color;
    final pos = _loupe.position;
    final future = _samplerFuture;
    _eyePointer = null;
    _sampler = null;
    _samplerFuture = null;
    _loupe.update(null, null);
    if (!commit) return;
    void apply(Color c) {
      doc.setColor(c);
      doc.leaveEyedropper();
    }

    if (color != null) {
      apply(color);
    } else if (future != null && pos != null) {
      // Released before the picture was read: sample once it is ready.
      final canvasPos = view.toCanvas(pos);
      future.then((s) {
        final c = s?.colorAt(canvasPos);
        if (c != null) apply(c);
      });
    }
  }

  bool _isStylus(PointerEvent e) => e.kind == PointerDeviceKind.stylus || e.kind == PointerDeviceKind.invertedStylus;

  bool _isTouch(PointerEvent e) => e.kind == PointerDeviceKind.touch;

  double _pressure(PointerEvent e) {
    if (!_isStylus(e)) return 1.0;
    final range = e.pressureMax - e.pressureMin;
    if (range <= 0) return 1.0;
    final p = ((e.pressure - e.pressureMin) / range).clamp(0.0, 1.0).toDouble();
    return math.pow(p, 0.8).toDouble();
  }

  /// Hardware time of the event; events delivered in one frame keep their
  /// real spacing (important at Apple Pencil's 120–240 Hz).
  static double _ms(PointerEvent e) => e.timeStamp.inMicroseconds / 1000;

  StrokePoint _point(PointerEvent e) => StrokePoint(view.toCanvas(e.localPosition), _pressure(e));

  void _startDraw(PointerEvent e, {required bool touch}) {
    _drawPointer = e.pointer;
    _drawIsTouch = touch;
    _drawStart = DateTime.now();
    if (doc.tool == Tool.move) {
      if (doc.beginMove()) {
        _moveFrom = view.toCanvas(e.localPosition);
      } else {
        _drawPointer = null;
      }
      return;
    }
    doc.beginStroke(_point(e), timeMs: _ms(e), screenScale: view.scale);
  }

  /// Drops the stroke or layer move in progress.
  void _dropDraw() {
    doc.cancelStroke();
    _drawPointer = null;
    _moveFrom = null;
  }

  // ------------------------------------------------------------ pointer down

  void _onDown(PointerDownEvent e) {
    if (!_isTouch(e)) {
      if (e.kind == PointerDeviceKind.mouse && (e.buttons & kPrimaryButton) == 0) return;
      if (_isStylus(e)) doc.notifyStylusSeen();
      if (_eyePointer != null) return;
      if (_drawPointer != null) {
        if (!_drawIsTouch) return; // already drawing with a pencil
        _dropDraw(); // the pencil wins over a finger
      }
      if (doc.tool == Tool.eyedropper) {
        _startEyedrop(e.pointer, e.localPosition);
        return;
      }
      if (doc.tool == Tool.fill) {
        _tapPointer = e.pointer;
        _tapPos = e.localPosition;
        _tapTime = DateTime.now();
        return;
      }
      _startDraw(e, touch: false);
      return;
    }

    // ---- touch
    if (_eyePointer != null && !_touches.containsKey(_eyePointer)) {
      _ignored.add(e.pointer); // pencil/mouse eyedropper in progress
      return;
    }
    if (_drawPointer != null) {
      final young = DateTime.now().difference(_drawStart) < _cancelWindow;
      if (!_drawIsTouch || !young) {
        _ignored.add(e.pointer); // palm / stray finger while drawing
        return;
      }
      _dropDraw(); // it was the start of a gesture, not a stroke
    }

    _touches[e.pointer] = e.localPosition;
    if (_touches.length == 1) {
      _touchStart = DateTime.now();
      _maxTouches = 1;
      _travel = 0;
      _gesture = false;
      _viewAtTouchStart = (scale: view.scale, rotation: view.rotation, offset: view.offset);
      _tapPointer = e.pointer;
      _tapPos = e.localPosition;
      _tapTime = DateTime.now();
      if (doc.tool == Tool.eyedropper) {
        _startEyedrop(e.pointer, e.localPosition);
        return;
      }
      // The move tool takes one finger even when fingers don't draw.
      final moving = doc.tool == Tool.move;
      if (moving || (doc.tool != Tool.fill && doc.fingerDrawing)) _startDraw(e, touch: true);
      final pointer = e.pointer;
      _holdTimer?.cancel();
      if (!moving) _holdTimer = Timer(_holdDelay, () => _onHold(pointer));
    } else {
      _holdTimer?.cancel();
      if (_eyePointer != null) _finishEyedrop(commit: false);
      _tapPointer = null;
      _gesture = true;
      _maxTouches = math.max(_maxTouches, _touches.length);
      _resetBaseline();
    }
  }

  /// One finger held still long enough: switch to the eyedropper.
  void _onHold(int pointer) {
    final pos = _touches[pointer];
    if (!mounted || pos == null || _touches.length != 1 || _gesture || _travel > 10) return;
    if (_drawPointer == pointer) _dropDraw();
    _tapPointer = null;
    _startEyedrop(pointer, pos);
  }

  // ------------------------------------------------------------ pointer move

  void _onMove(PointerMoveEvent e) {
    if (e.pointer == _eyePointer) {
      if (_touches.containsKey(e.pointer)) _touches[e.pointer] = e.localPosition;
      _sampleAt(e.localPosition);
      return;
    }
    if (e.pointer == _drawPointer) {
      final prev = _touches[e.pointer];
      if (prev != null) {
        _touches[e.pointer] = e.localPosition;
        _travel += (e.localPosition - prev).distance;
        if (_travel > 10) _holdTimer?.cancel();
      }
      final from = _moveFrom;
      if (from != null) {
        doc.updateMove(view.toCanvas(e.localPosition) - from);
      } else {
        doc.extendStroke(_point(e), timeMs: _ms(e));
      }
      return;
    }
    if (_ignored.contains(e.pointer)) return;
    final prev = _touches[e.pointer];
    if (prev == null) return;
    _touches[e.pointer] = e.localPosition;
    _travel += (e.localPosition - prev).distance;
    if (_travel > 10) _holdTimer?.cancel();

    if (_gesture && _touches.length >= 2) {
      _applyGesture();
    } else if (!_gesture && _touches.length == 1 && _drawPointer == null) {
      view.panBy(e.localPosition - prev); // one-finger pan when not drawing
    }
  }

  // -------------------------------------------------------------- pointer up

  void _onUp(PointerUpEvent e) => _release(e, cancelled: false);

  void _onCancel(PointerCancelEvent e) => _release(e, cancelled: true);

  void _release(PointerEvent e, {required bool cancelled}) {
    _holdTimer?.cancel();
    if (e.pointer == _eyePointer) {
      _finishEyedrop(commit: !cancelled);
      _touches.remove(e.pointer);
      _tapPointer = null;
      if (_touches.isEmpty) _gesture = false;
      return;
    }
    if (e.pointer == _drawPointer) {
      if (_moveFrom != null) {
        cancelled ? doc.cancelStroke() : doc.endMove();
        _moveFrom = null;
      } else {
        cancelled ? doc.cancelStroke() : doc.endStroke();
      }
      _drawPointer = null;
    }
    if (_ignored.remove(e.pointer)) return;

    if (e.pointer == _tapPointer) {
      _tapPointer = null;
      final quick = DateTime.now().difference(_tapTime) < const Duration(milliseconds: 500);
      final still = (e.localPosition - _tapPos).distance < 12;
      if (!cancelled && quick && still && doc.tool == Tool.fill) {
        doc.fillAt(view.toCanvas(e.localPosition));
      }
    }

    if (_touches.remove(e.pointer) == null) return;
    if (_touches.isEmpty) {
      if (_gesture && !cancelled) {
        final quick = DateTime.now().difference(_touchStart) < _tapMaxDuration;
        final still = _travel < 30.0 * _maxTouches;
        if (quick && still && _maxTouches >= 2) {
          final v = _viewAtTouchStart;
          if (v != null) view.setTransform(scale: v.scale, rotation: v.rotation, offset: v.offset);
          _maxTouches == 2 ? doc.undo() : doc.redo();
        }
      }
      _gesture = false;
    } else if (_gesture && _touches.length >= 2) {
      _resetBaseline();
    }
  }

  // ------------------------------------------------------- pinch/rotate/pan

  void _resetBaseline() {
    final pts = _touches.values.take(2).toList();
    final a = pts[0];
    final b = pts[1];
    _bFocal = (a + b) / 2;
    _bDist = math.max(1.0, (b - a).distance);
    _bAngle = math.atan2(b.dy - a.dy, b.dx - a.dx);
    _bScale = view.scale;
    _bRot = view.rotation;
    _bCanvasFocal = view.toCanvas(_bFocal);
  }

  void _applyGesture() {
    final pts = _touches.values.take(2).toList();
    final a = pts[0];
    final b = pts[1];
    final focal = (a + b) / 2;
    final dist = math.max(1.0, (b - a).distance);
    final angle = math.atan2(b.dy - a.dy, b.dx - a.dx);

    final scale = (_bScale * dist / _bDist).clamp(0.05, 30.0).toDouble();
    var rotation = _bRot + (angle - _bAngle);
    // Snap to 0/90/180/270 degrees when close.
    const quarter = math.pi / 2;
    final nearest = (rotation / quarter).round() * quarter;
    if ((rotation - nearest).abs() < 0.07) rotation = nearest;

    view.setTransform(
      scale: scale,
      rotation: rotation,
      offset: focal - ViewTransform.rotate(_bCanvasFocal * scale, rotation),
    );
  }

  void _onSignal(PointerSignalEvent e) {
    if (e is PointerScrollEvent) {
      view.zoomAt(e.localPosition, math.exp(-e.scrollDelta.dy / 400));
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final viewport = constraints.biggest;
        if (view.viewport != viewport) {
          view.viewport = viewport;
          if (!view.initialized) view.fit(doc.size, notify: false);
        }
        return Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: _onDown,
          onPointerMove: _onMove,
          onPointerUp: _onUp,
          onPointerCancel: _onCancel,
          onPointerSignal: _onSignal,
          child: ClipRect(
            child: CustomPaint(
              size: viewport,
              painter: _CanvasPainter(doc, view),
              foregroundPainter: _LoupePainter(_loupe, doc),
            ),
          ),
        );
      },
    );
  }
}

class _CanvasPainter extends CustomPainter {
  _CanvasPainter(this.doc, this.view) : super(repaint: Listenable.merge(<Listenable>[doc, doc.strokeRepaint, view]));

  final DrawingDocument doc;
  final ViewTransform view;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xFF2B2B2E));
    if (!view.initialized) return;

    canvas.save();
    canvas.translate(view.offset.dx, view.offset.dy);
    canvas.rotate(view.rotation);
    canvas.scale(view.scale);

    final rect = Offset.zero & doc.size;
    canvas.drawRect(
      rect.shift(Offset(0, 6 / view.scale)),
      Paint()
        ..color = Colors.black54
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, 10 / view.scale),
    );
    canvas.drawRect(rect, Paint()..color = Colors.white);

    canvas.save();
    canvas.clipRect(rect);
    final quality = view.scale < 1 ? FilterQuality.medium : FilterQuality.low;
    final stroke = doc.currentStroke;
    final move = doc.moveOffset;
    final layers = doc.layers;
    for (var i = 0; i < layers.length; i++) {
      final layer = layers[i];
      if (!layer.visible) continue;
      final layerPaint = layer.compositePaint(quality);
      if (i == doc.activeIndex && move != null) {
        canvas.drawImage(layer.image, move, layerPaint);
      } else if (i == doc.activeIndex && stroke != null) {
        // Draw the live stroke inside the layer group so the eraser only
        // erases this layer and the layer opacity applies to the stroke.
        canvas.saveLayer(rect, layerPaint);
        canvas.drawImage(layer.image, Offset.zero, Paint()..filterQuality = quality);
        StrokeRenderer.draw(canvas, stroke);
        canvas.restore();
      } else {
        canvas.drawImage(layer.image, Offset.zero, layerPaint);
      }
    }
    canvas.restore();
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _CanvasPainter old) => old.doc != doc || old.view != view;
}

/// Where the eyedropper is and what colour it sees.
class _Loupe extends ChangeNotifier {
  Offset? position;
  Color? color;

  void update(Offset? position, Color? color) {
    this.position = position;
    this.color = color;
    notifyListeners();
  }
}

/// Procreate-style ring around the finger: top half = colour under the
/// finger, bottom half = current colour.
class _LoupePainter extends CustomPainter {
  _LoupePainter(this.loupe, this.doc) : super(repaint: loupe);

  final _Loupe loupe;
  final DrawingDocument doc;

  @override
  void paint(Canvas canvas, Size size) {
    final pos = loupe.position;
    if (pos == null) return;
    const radius = 56.0;
    const width = 18.0;
    final rect = Rect.fromCircle(center: pos, radius: radius);
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width;
    canvas.drawArc(rect, math.pi, math.pi, false, ring..color = loupe.color ?? const Color(0xFF808080));
    canvas.drawArc(rect, 0, math.pi, false, ring..color = doc.color);
    final edge = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = Colors.white;
    canvas.drawCircle(pos, radius + width / 2, edge);
    canvas.drawCircle(pos, radius - width / 2, edge);
    edge
      ..color = Colors.black38
      ..strokeWidth = 1;
    canvas.drawCircle(pos, radius + width / 2 + 1.5, edge);
  }

  @override
  bool shouldRepaint(covariant _LoupePainter old) => old.loupe != loupe || old.doc != doc;
}
