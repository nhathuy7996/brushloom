import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'dart:ui' show Rect;

import '../models/stroke.dart';
import '../state/document.dart';
import 'follow_camera.dart';
import 'timelapse_events.dart';
import 'timelapse_style.dart';

enum TimelapseMode {
  /// Whole drawing squeezed into about 30 seconds.
  short30s,

  /// Every stroke at the speed it was drawn; idle time between strokes cut.
  full,
}

/// One video frame. [image] is null when the picture did not change since the
/// previous frame (the consumer shows the previous image again).
class TimelapseFrame {
  const TimelapseFrame(this.image, this.timeMs, {this.position = 1});

  final ui.Image? image;

  /// Position of this frame in the video.
  final double timeMs;

  /// Where this frame is in the drawing's timeline (0..1), for the editor.
  final double position;
}

/// Turns the recorded events of a document into video frames. Unlike a plain
/// screen recording, strokes are drawn progressively, point by point, at the
/// speed they were really drawn (scaled to fit the chosen length).
class TimelapseRenderer {
  TimelapseRenderer(
    DrawingDocument source, {
    required TimelapseMode mode,
    TimelapseFormat format = TimelapseFormat.original,
    bool followCamera = false,
    TimelapseEdit? edit,
    Watermark watermark = const Watermark(),
  }) : this.fromEvents(
          source.timelapseEvents,
          width: source.width,
          height: source.height,
          startWidth: source.timelapseStartWidth,
          startHeight: source.timelapseStartHeight,
          hiddenIds: source.timelapseHiddenLayerIds,
          mode: mode,
          format: format,
          followCamera: followCamera,
          edit: edit,
          watermark: watermark,
        );

  TimelapseRenderer.fromEvents(
    List<TimelapseEvent> events, {
    required int width,
    required int height,
    int? startWidth,
    int? startHeight,
    required Set<int> hiddenIds,
    required this.mode,
    this.format = TimelapseFormat.original,
    this.followCamera = false,
    TimelapseEdit? edit,
    this.watermark = const Watermark(),
  })  : _events = events,
        _hidden = hiddenIds,
        _width = width,
        _height = height,
        _startWidth = startWidth ?? width,
        _startHeight = startHeight ?? height,
        edit = edit ?? TimelapseEdit() {
    final (w, h) = outputSize(format, _width, _height, maxEdge: maxEdge);
    outWidth = w;
    outHeight = h;
    _speed = _computeSpeed();
    _contentMs = _events.fold<double>(0, (sum, e) => sum + _realMs(e)) / _speed;
  }

  static const int fps = 30;
  static const double frameMs = 1000 / fps;
  static const int maxEdge = 1280;

  /// How long things that are not strokes stay on screen (real time).
  static const double fillHoldMs = 350;
  static const double undoHoldMs = 200;
  static const double endHoldMs = 2000;
  static const double shortTargetMs = 28000;

  final TimelapseMode mode;
  final TimelapseFormat format;
  final bool followCamera;
  final TimelapseEdit edit;
  final Watermark watermark;
  final List<TimelapseEvent> _events;
  final Set<int> _hidden;
  final int _width;
  final int _height;

  /// Canvas size the replay starts from (a loaded file may change it later).
  final int _startWidth;
  final int _startHeight;
  late final int outWidth;
  late final int outHeight;
  late final double _speed;

  /// Length of the drawing at the chosen mode, before trim and speed edits.
  late final double _contentMs;

  /// Whether the frame shows only part of the canvas or a different shape.
  bool get _framed => followCamera || format != TimelapseFormat.original;

  int get strokeCount => _events.whereType<StrokeEvent>().length;
  bool get isEmpty => _events.every((e) => e is LayerOpEvent);

  /// Real time an event takes in the video. Work on layers hidden from the
  /// time-lapse takes no time at all, so sketching on them leaves no pause.
  double _realMs(TimelapseEvent e) => switch (e) {
        StrokeEvent() => _hidden.contains(e.layerId) ? 0 : e.durationMs.toDouble(),
        FillEvent() => _hidden.contains(e.layerId) ? 0 : fillHoldMs,
        UndoEvent() || RedoEvent() => undoHoldMs,
        LayerOpEvent() => 0,
      };

  double _computeSpeed() {
    if (mode == TimelapseMode.full) return 1;
    final total = _events.fold<double>(0, (sum, e) => sum + _realMs(e));
    return math.max(1.0, total / shortTargetMs);
  }

  /// Drawing time to video frames: the base time of each frame advances by
  /// the segment speed; nothing before the trim start or after its end.
  double get _startMs => edit.trimStart * _contentMs;
  double get _endMs => edit.trimEnd * _contentMs;
  double _advance(double b) =>
      b + frameMs * edit.speedAt(_contentMs == 0 ? 0 : (b / _contentMs).clamp(0.0, 1.0));

  static final int _endHoldFrames = (endHoldMs / frameMs).ceil();

  int? _frameCount;

  /// Frames in the video, including the hold on the finished picture.
  int get frameCount {
    final cached = _frameCount;
    if (cached != null) return cached;
    var n = 0;
    for (var b = _startMs; b < _endMs; b = _advance(b)) {
      n++;
    }
    return _frameCount = n + _endHoldFrames;
  }

  /// The drawing's timeline at this mode, before trim and speed edits.
  Duration get contentDuration => Duration(milliseconds: _contentMs.round());

  Duration get videoDuration => Duration(milliseconds: (frameCount * frameMs).round());

  /// Stroke made of the points drawn within the first [ms] of [e].
  static Stroke _partial(StrokeEvent e, double ms) {
    final src = e.stroke;
    final s = Stroke(
      brush: src.brush,
      color: src.color,
      size: src.size,
      opacity: src.opacity,
      erase: src.erase,
      seed: src.seed,
    );
    for (var i = 0; i < src.points.length && i < e.timesMs.length; i++) {
      if (e.timesMs[i] > ms) break;
      s.add(src.points[i]);
    }
    return s;
  }

  /// Generates frames in order. Images are new each time; the consumer owns
  /// and disposes them. Stop listening to cancel.
  Stream<TimelapseFrame> frames() async* {
    final replay = DrawingDocument(
      width: _startWidth,
      height: _startHeight,
      recordTimelapse: false,
      freeDroppedImages: true,
    );
    final camera = FollowCamera(
      canvas: Rect.fromLTWH(0, 0, _width.toDouble(), _height.toDouble()),
      aspect: outWidth / outHeight,
      enabled: followCamera,
    );
    final overlay = watermark.isEmpty ? null : watermark.paint;
    try {
      var t = 0.0; // drawing time where the current event starts
      var b = _startMs; // drawing time of the next frame
      var out = 0.0; // video time of the next frame
      var dirty = true; // picture changed since the last emitted image
      final end = _endMs;

      double position(double time) => _contentMs == 0 ? 1 : (time / _contentMs).clamp(0.0, 1.0);

      // A loaded file may change the canvas size mid-way; the camera works
      // in the final size, so an earlier smaller canvas is framed in it.
      ui.Image render(Stroke? partial, Rect view) => replay.renderVideoFrame(
            outWidth: outWidth,
            outHeight: outHeight,
            hiddenIds: _hidden,
            partial: partial,
            view: _framed ? view : null,
            overlay: overlay,
          );

      TimelapseFrame frame(Stroke? partial, {bool endHold = false}) {
        final active = partial == null || partial.points.isEmpty ? null : partial.bounds;
        final moved = camera.step(camera.target(active, end: endHold), frameMs / 1000);
        final changed = dirty || moved || partial != null;
        dirty = false;
        final f = TimelapseFrame(
          changed ? render(partial != null && partial.points.isNotEmpty ? partial : null, camera.view) : null,
          out,
          position: position(b),
        );
        out += frameMs;
        b = _advance(b);
        return f;
      }

      // Untrimmed, everything is replayed (zero-length work at the very end
      // still belongs in the final picture).
      final trimmedEnd = edit.trimEnd < 1;
      for (final e in _events) {
        if (trimmedEnd && b >= end) break;
        switch (e) {
          case StrokeEvent():
            final d = _realMs(e) / _speed;
            if (b < t + d) replay.replaySelect(e.layerIndex);
            while (b < t + d && b < end) {
              yield frame(_partial(e, (b - t) * _speed));
            }
            replay.replayStroke(e);
            if (!_hidden.contains(e.layerId)) camera.strokeDone(e.stroke.bounds);
            t += d;
          case FillEvent():
            await replay.replayFill(e);
            if (!_hidden.contains(e.layerId)) camera.wholePicture();
            t += _realMs(e) / _speed;
          case UndoEvent():
            replay.undo();
            t += undoHoldMs / _speed;
          case RedoEvent():
            replay.redo();
            t += undoHoldMs / _speed;
          case LayerOpEvent():
            e.apply(replay);
            if (e.op == LayerOp.load || e.op == LayerOp.restore || e.op == LayerOp.addImage) camera.wholePicture();
        }
        dirty = true;
        // Frames that fall in a hold after a fill / undo show the new state.
        while (b < t && b < end) {
          yield frame(null);
        }
      }
      // Trim end inside a pause, or nothing left to draw: fill up to it.
      while (b < end) {
        yield frame(null);
      }

      for (var i = 0; i < _endHoldFrames; i++) {
        yield frame(null, endHold: true);
      }
    } finally {
      replay.dispose();
    }
  }
}
