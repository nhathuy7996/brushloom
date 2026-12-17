import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import '../models/stroke.dart';
import '../state/document.dart';
import 'timelapse_events.dart';

enum TimelapseMode {
  /// Whole drawing squeezed into about 30 seconds.
  short30s,

  /// Every stroke at the speed it was drawn; idle time between strokes cut.
  full,
}

/// One video frame. [image] is null when the picture did not change since the
/// previous frame (the consumer shows the previous image again).
class TimelapseFrame {
  const TimelapseFrame(this.image, this.timeMs);

  final ui.Image? image;

  /// Position of this frame in the video.
  final double timeMs;
}

/// Turns the recorded events of a document into video frames. Unlike a plain
/// screen recording, strokes are drawn progressively, point by point, at the
/// speed they were really drawn (scaled to fit the chosen length).
class TimelapseRenderer {
  TimelapseRenderer(DrawingDocument source, {required TimelapseMode mode})
      : this.fromEvents(
          source.timelapseEvents,
          width: source.width,
          height: source.height,
          startWidth: source.timelapseStartWidth,
          startHeight: source.timelapseStartHeight,
          hiddenIds: source.timelapseHiddenLayerIds,
          mode: mode,
        );

  TimelapseRenderer.fromEvents(
    List<TimelapseEvent> events, {
    required int width,
    required int height,
    int? startWidth,
    int? startHeight,
    required Set<int> hiddenIds,
    required this.mode,
  })  : _events = events,
        _hidden = hiddenIds,
        _width = width,
        _height = height,
        _startWidth = startWidth ?? width,
        _startHeight = startHeight ?? height {
    final scale = math.min(1.0, maxEdge / math.max(_width, _height));
    outWidth = _even(_width * scale);
    outHeight = _even(_height * scale);
    _speed = _computeSpeed();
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

  static int _even(double v) => math.max(2, (v / 2).round() * 2);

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

  /// Video length, including the hold on the finished picture.
  Duration get videoDuration {
    final total = _events.fold<double>(0, (sum, e) => sum + _realMs(e)) / _speed;
    return Duration(milliseconds: (total + endHoldMs).round());
  }

  int get frameCount => (videoDuration.inMilliseconds / frameMs).ceil();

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
    final replay = DrawingDocument(width: _startWidth, height: _startHeight, recordTimelapse: false);
    try {
      var t = 0.0; // video time where the current event starts
      var next = 0.0; // video time of the next frame to emit
      var dirty = true; // picture changed since the last emitted image

      ui.Image render([Stroke? partial]) => replay.renderVideoFrame(
            outWidth: outWidth,
            outHeight: outHeight,
            hiddenIds: _hidden,
            partial: partial,
          );

      for (final e in _events) {
        switch (e) {
          case StrokeEvent():
            final d = _realMs(e) / _speed;
            if (next < t + d) replay.replaySelect(e.layerIndex);
            while (next < t + d) {
              final p = _partial(e, (next - t) * _speed);
              yield TimelapseFrame(render(p.points.isEmpty ? null : p), next);
              next += frameMs;
            }
            replay.replayStroke(e);
            t += d;
          case FillEvent():
            await replay.replayFill(e);
            t += _realMs(e) / _speed;
          case UndoEvent():
            replay.undo();
            t += undoHoldMs / _speed;
          case RedoEvent():
            replay.redo();
            t += undoHoldMs / _speed;
          case LayerOpEvent():
            e.apply(replay);
        }
        dirty = true;
        // Frames that fall in a hold after a fill / undo show the new state.
        while (next < t) {
          yield TimelapseFrame(dirty ? render() : null, next);
          dirty = false;
          next += frameMs;
        }
      }

      final end = t + endHoldMs;
      while (next < end) {
        yield TimelapseFrame(dirty ? render() : null, next);
        dirty = false;
        next += frameMs;
      }
    } finally {
      replay.dispose();
    }
  }
}
