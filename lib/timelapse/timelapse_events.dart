import 'dart:ui';

import '../models/stroke.dart';
import '../state/document.dart';

/// Everything that changed the picture, in order. Replaying these on a fresh
/// [DrawingDocument] rebuilds the drawing step by step for the time-lapse.
sealed class TimelapseEvent {
  const TimelapseEvent();
}

/// A finished stroke, with the time (ms since pen down) of every point so the
/// replay can draw it at the speed it was really drawn.
class StrokeEvent extends TimelapseEvent {
  const StrokeEvent({
    required this.layerIndex,
    required this.layerId,
    required this.stroke,
    required this.timesMs,
  });

  final int layerIndex;
  final int layerId;
  final Stroke stroke;
  final List<int> timesMs;

  int get durationMs => timesMs.isEmpty ? 0 : timesMs.last;
}

class FillEvent extends TimelapseEvent {
  const FillEvent({
    required this.layerIndex,
    required this.layerId,
    required this.point,
    required this.color,
    required this.tolerance,
  });

  final int layerIndex;
  final int layerId;
  final Offset point;
  final Color color;
  final double tolerance;
}

class UndoEvent extends TimelapseEvent {
  const UndoEvent();
}

class RedoEvent extends TimelapseEvent {
  const RedoEvent();
}

/// Layer operations (add, delete, move, opacity, blend mode, image import,
/// file load…), replayed by calling the same document method with the same
/// arguments. Plain data so the time-lapse can be saved with the artwork.
class LayerOpEvent extends TimelapseEvent {
  const LayerOpEvent(this.op, {this.args = const <num>[], this.name, this.image, this.layers});

  final LayerOp op;

  /// Indices, sizes, opacity, blend mode index… depending on [op].
  final List<num> args;

  /// Name of an imported image layer.
  final String? name;

  /// Picture of [LayerOp.addImage].
  final Image? image;

  /// Layers of [LayerOp.load], bottom first.
  final List<LoadedLayer>? layers;

  void apply(DrawingDocument doc) => doc.replayLayerOp(this);
}

/// Stored by index in saved time-lapses: only ever append new values.
enum LayerOp {
  select,
  add,
  duplicate,
  delete,
  clear,
  mergeDown,
  move,
  toggleVisibility,
  beginOpacity,
  opacity,
  blend,
  addImage,
  load,
}
