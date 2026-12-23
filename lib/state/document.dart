import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../engine/flood_fill.dart';
import '../engine/stabilizer.dart';
import '../engine/stroke_renderer.dart';
import '../models/brush.dart';
import '../models/stroke.dart';
import '../timelapse/timelapse_events.dart';
import '../l10n/l10n.dart';

/// A raster layer. Immutable: every edit makes a new [Layer] with a new image,
/// so undo history can share unchanged layers for free.
class Layer {
  const Layer({
    required this.id,
    required this.name,
    required this.image,
    this.opacity = 1.0,
    this.visible = true,
    this.blendMode = BlendMode.srcOver,
  });

  final int id;
  final String name;
  final ui.Image image;
  final double opacity;
  final bool visible;
  final BlendMode blendMode;

  /// Paint used to composite this layer onto what is below it.
  Paint compositePaint([FilterQuality quality = FilterQuality.none]) => Paint()
    ..color = Color.fromRGBO(0, 0, 0, opacity)
    ..blendMode = blendMode
    ..filterQuality = quality;

  Layer copyWith({
    int? id,
    String? name,
    ui.Image? image,
    double? opacity,
    bool? visible,
    BlendMode? blendMode,
  }) {
    return Layer(
      id: id ?? this.id,
      name: name ?? this.name,
      image: image ?? this.image,
      opacity: opacity ?? this.opacity,
      visible: visible ?? this.visible,
      blendMode: blendMode ?? this.blendMode,
    );
  }
}

/// Snapshot of the flattened picture for the eyedropper: sampling is a plain
/// array lookup, so it can follow the finger without any async work.
class ColorSampler {
  ColorSampler(this._rgba, this.width, this.height);

  final Uint8List _rgba;
  final int width;
  final int height;

  Color? colorAt(Offset canvasPoint) {
    final x = canvasPoint.dx.floor();
    final y = canvasPoint.dy.floor();
    if (x < 0 || y < 0 || x >= width || y >= height) return null;
    final o = (y * width + x) * 4;
    // The sampled picture sits on opaque white paper, so alpha is always 255
    // and premultiplied RGB equals straight RGB.
    return Color.fromARGB(255, _rgba[o], _rgba[o + 1], _rgba[o + 2]);
  }
}

/// A layer read from a file, before it gets an id in a document.
class LoadedLayer {
  const LoadedLayer({
    required this.name,
    required this.image,
    this.opacity = 1.0,
    this.visible = true,
    this.blendMode = BlendMode.srcOver,
    this.hiddenInTimelapse = false,
    this.id,
  });

  final String name;
  final ui.Image image;
  final double opacity;
  final bool visible;
  final BlendMode blendMode;
  final bool hiddenInTimelapse;

  /// Id of the layer when it was saved (Brushloom files only).
  final int? id;
}

/// Everything replaying events can change, for fast seeking in the history
/// (layer images are immutable and shared, so this is cheap).
class DocState {
  DocState._(
      this._width, this._height, this._layers, this._active, this._nextId, this._layerNumber, this._undo, this._redo);

  final int _width;
  final int _height;
  final List<Layer> _layers;
  final int _active;
  final int _nextId;
  final int _layerNumber;
  final List<_Snapshot> _undo;
  final List<_Snapshot> _redo;
}

class _Snapshot {
  _Snapshot(this.layers, this.activeIndex);
  final List<Layer> layers;
  final int activeIndex;
}

/// All drawing state: layers, history, tools, colour and the live stroke.
class DrawingDocument extends ChangeNotifier {
  DrawingDocument({
    int width = 2048,
    int height = 1536,
    this.recordTimelapse = true,
    this.freeDroppedImages = false,
  })  : _width = width,
        _height = height {
    _layers = <Layer>[_createLayer()];
    _timelapseWidth = width;
    _timelapseHeight = height;
  }

  /// False for the hidden document used to replay a time-lapse.
  final bool recordTimelapse;

  /// Frees the canvas-sized images this document made as soon as nothing
  /// (layers, undo, redo) uses them any more, and all of them on [dispose].
  /// For a hidden replay document, whose images nobody else holds: without
  /// it a fast replay makes images (22 MB each on a 13" canvas) much faster
  /// than the garbage collector frees them, and iOS ends the app.
  final bool freeDroppedImages;
  final Set<ui.Image> _owned = <ui.Image>{};

  /// Images made by this document and not freed yet (tests).
  @visibleForTesting
  int get debugOwnedImageCount => _owned.length;

  int _width;
  int _height;
  int get width => _width;
  int get height => _height;
  Size get size => Size(width.toDouble(), height.toDouble());

  // ---------------------------------------------------------------- layers
  late List<Layer> _layers;
  int _active = 0;
  int _nextId = 1;
  int _layerNumber = 1;

  List<Layer> get layers => List<Layer>.unmodifiable(_layers);
  int get activeIndex => _active;
  Layer get activeLayer => _layers[_active];

  // --------------------------------------------------------------- history
  static const int maxHistory = 40;
  final List<_Snapshot> _undo = <_Snapshot>[];
  final List<_Snapshot> _redo = <_Snapshot>[];
  bool get canUndo => _undo.isNotEmpty;
  bool get canRedo => _redo.isNotEmpty;

  // ----------------------------------------------------------------- tools
  Tool _tool = Tool.brush;
  Tool get tool => _tool;
  final ToolSettings _brush = ToolSettings(brush: BrushType.pen, size: 10, opacity: 1);
  final ToolSettings _eraser = ToolSettings(brush: BrushType.pen, size: 40, opacity: 1);

  /// Settings of the brush or eraser (fill uses the brush settings for display).
  ToolSettings get settings => _tool == Tool.eraser ? _eraser : _brush;

  Color _color = const Color(0xFF222222);
  Color get color => _color;
  final List<Color> _recent = <Color>[];
  List<Color> get recentColors => List<Color>.unmodifiable(_recent);

  SmoothingSettings _smoothing = const SmoothingSettings();
  SmoothingSettings get smoothing => _smoothing;

  /// StreamLine amount (kept for callers that only know one slider).
  double get stabilization => _smoothing.streamLine;
  double _fillTolerance = 0.25;
  double get fillTolerance => _fillTolerance;

  bool _fingerDrawing = true;
  bool get fingerDrawing => _fingerDrawing;
  bool _stylusSeen = false;

  bool _fillBusy = false;
  bool get fillBusy => _fillBusy;

  // ----------------------------------------------------------- live stroke
  Stroke? _stroke;
  Stabilizer? _stabilizer;
  Stroke? get currentStroke => _stroke;

  /// Ticks on every stroke point so the canvas repaints without rebuilding UI.
  final ValueNotifier<int> _strokeTick = ValueNotifier<int>(0);
  Listenable get strokeRepaint => _strokeTick;

  final StreamController<String> _messages = StreamController<String>.broadcast();

  /// Short messages for the UI to show (snackbars).
  Stream<String> get messages => _messages.stream;

  final math.Random _random = math.Random();

  // ------------------------------------------------------------- time-lapse
  final List<TimelapseEvent> _events = <TimelapseEvent>[];
  final Set<int> _hiddenInTimelapse = <int>{};
  final Stopwatch _strokeClock = Stopwatch();
  List<int> _strokeTimes = <int>[];
  double? _strokeT0;

  List<TimelapseEvent> get timelapseEvents => List<TimelapseEvent>.unmodifiable(_events);

  /// Canvas size when the time-lapse began (the replay starts from it).
  int _timelapseWidth = 0;
  int _timelapseHeight = 0;
  int get timelapseStartWidth => _timelapseWidth;
  int get timelapseStartHeight => _timelapseHeight;

  /// Next layer id and layer number, saved with the artwork so that layers
  /// keep their ids (the time-lapse refers to layers by id).
  int get nextLayerId => _nextId;
  int get nextLayerNumber => _layerNumber;

  /// Ids of layers that never appear in the time-lapse video.
  Set<int> get timelapseHiddenLayerIds => Set<int>.unmodifiable(_hiddenInTimelapse);

  bool isHiddenInTimelapse(Layer layer) => _hiddenInTimelapse.contains(layer.id);

  /// Not an undo step: it only decides what the video shows.
  void setHiddenInTimelapse(int index, bool hidden) {
    final id = _layers[index].id;
    hidden ? _hiddenInTimelapse.add(id) : _hiddenInTimelapse.remove(id);
    notifyListeners();
  }

  void _record(TimelapseEvent e) {
    if (recordTimelapse) _events.add(e);
  }

  void _recordOp(LayerOp op, [List<num> args = const <num>[]]) => _record(LayerOpEvent(op, args: args, at: _now()));

  static int _now() => DateTime.now().millisecondsSinceEpoch;

  @override
  void dispose() {
    for (final image in _owned) {
      image.dispose();
    }
    _owned.clear();
    _strokeTick.dispose();
    _messages.close();
    super.dispose();
  }

  // ================================================================ helpers

  ui.Image _render(void Function(Canvas canvas) draw) {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    draw(canvas);
    final picture = recorder.endRecording();
    final image = picture.toImageSync(width, height);
    picture.dispose();
    if (freeDroppedImages) _owned.add(image);
    return image;
  }

  /// Disposes images of [dropped] layers that this document made and that
  /// are no longer in its layers or history.
  void _freeLayers(Iterable<Layer> dropped) {
    if (!freeDroppedImages) return;
    final live = <ui.Image>{
      for (final l in _layers) l.image,
      for (final s in _undo) ...s.layers.map((l) => l.image),
      for (final s in _redo) ...s.layers.map((l) => l.image),
    };
    for (final l in dropped) {
      final image = l.image;
      if (!live.contains(image) && _owned.remove(image)) image.dispose();
    }
  }

  ui.Image _blankImage() => _render((_) {});

  /// Draws all visible layers with their opacity and blend mode, optionally on
  /// white paper. Used by fill, eyedropper and export so they match the screen.
  void _drawComposite(Canvas c, {required bool paper}) {
    if (paper) c.drawRect(Offset.zero & size, Paint()..color = Colors.white);
    for (final l in _layers) {
      if (!l.visible) continue;
      c.drawImage(l.image, Offset.zero, l.compositePaint());
    }
  }

  Future<Uint8List?> _compositeRgba() async {
    final composite = _render((c) => _drawComposite(c, paper: true));
    final data = await composite.toByteData(format: ui.ImageByteFormat.rawRgba);
    // A replay document may have been disposed meanwhile (and freed it).
    if (!freeDroppedImages || _owned.remove(composite)) composite.dispose();
    return data?.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  }

  /// Flattened picture as PNG bytes.
  Future<Uint8List?> exportPng({bool transparent = false}) async {
    cancelStroke();
    return compositePng(transparent: transparent);
  }

  /// Flattened picture as PNG, at most [maxEdge] px on the long side. Unlike
  /// [exportPng] it leaves a stroke in progress alone (used by autosave).
  Future<Uint8List?> compositePng({bool transparent = false, int? maxEdge}) async {
    final s = maxEdge == null ? 1.0 : math.min(1.0, maxEdge / math.max(width, height));
    final w = math.max(1, (width * s).round());
    final h = math.max(1, (height * s).round());
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..scale(s);
    _drawComposite(canvas, paper: !transparent);
    final picture = recorder.endRecording();
    final image = picture.toImageSync(w, h);
    picture.dispose();
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    return data?.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  }

  /// Changes whenever anything a saved file holds changes: layer pixels,
  /// names, order, opacity, visibility, blend modes, time-lapse flags, size.
  int get contentSignature => Object.hashAll(<Object?>[
        width,
        height,
        _active,
        _events.length,
        for (final l in _layers) ...<Object?>[
          identityHashCode(l.image),
          l.name,
          l.opacity,
          l.visible,
          l.blendMode,
          _hiddenInTimelapse.contains(l.id),
        ],
      ]);

  /// Reads the flattened picture once for the eyedropper.
  Future<ColorSampler?> createColorSampler() async {
    final rgba = await _compositeRgba();
    return rgba == null ? null : ColorSampler(rgba, width, height);
  }

  Layer _createLayer({String? name}) {
    return Layer(id: _nextId++, name: name ?? tr.layerNumber(_layerNumber++), image: _blankImage());
  }

  void _say(String message) {
    if (!_messages.isClosed) _messages.add(message);
  }

  void _pushUndo() {
    _undo.add(_Snapshot(List<Layer>.of(_layers), _active));
    final dropped = <Layer>[
      if (_undo.length > maxHistory) ..._undo.removeAt(0).layers,
      for (final s in _redo) ...s.layers,
    ];
    _redo.clear();
    _freeLayers(dropped);
  }

  void _restore(_Snapshot s) {
    _layers = List<Layer>.of(s.layers);
    _active = s.activeIndex.clamp(0, _layers.length - 1);
  }

  void _tick() => _strokeTick.value++;

  void _addRecent(Color c) {
    _recent.remove(c);
    _recent.insert(0, c);
    if (_recent.length > 12) _recent.removeLast();
  }

  // ================================================================ history

  void undo() {
    cancelStroke();
    if (_undo.isEmpty) return;
    _record(UndoEvent(at: _now()));
    _redo.add(_Snapshot(List<Layer>.of(_layers), _active));
    _restore(_undo.removeLast());
    _say(tr.undoDone);
    notifyListeners();
  }

  void redo() {
    cancelStroke();
    if (_redo.isEmpty) return;
    _record(RedoEvent(at: _now()));
    _undo.add(_Snapshot(List<Layer>.of(_layers), _active));
    _restore(_redo.removeLast());
    _say(tr.redoDone);
    notifyListeners();
  }

  // ================================================================ strokes

  /// [timeMs] is the input event's own time (pointer timestamps): smoothing
  /// and the time-lapse use it. [screenScale] is the zoom (screen px per
  /// canvas px), so smoothing feels the same at every zoom.
  void beginStroke(StrokePoint p, {double? timeMs, double screenScale = 1}) {
    if (_tool == Tool.fill || _tool == Tool.move) return;
    if (!activeLayer.visible) {
      _say(tr.layerHiddenDraw);
      return;
    }
    final s = settings;
    _stabilizer = Stabilizer(_smoothing, screenScale: screenScale);
    _strokeT0 = timeMs;
    _stroke = Stroke(
      brush: s.brush,
      color: _color,
      size: s.size,
      opacity: s.opacity,
      erase: _tool == Tool.eraser,
      seed: _random.nextInt(1 << 31),
    )..add(_stabilizer!.start(p, timeMs: timeMs));
    _strokeClock
      ..reset()
      ..start();
    _strokeTimes = <int>[0];
    _tick();
  }

  void extendStroke(StrokePoint p, {double? timeMs}) {
    final stroke = _stroke;
    final stab = _stabilizer;
    if (stroke == null || stab == null) return;
    final q = stab.add(p, timeMs: timeMs);
    if ((q.position - stroke.points.last.position).distance < 0.35) return;
    stroke.add(q);
    final t0 = _strokeT0;
    _strokeTimes.add(t0 != null && timeMs != null
        ? math.max(_strokeTimes.last, (timeMs - t0).round())
        : _strokeClock.elapsedMilliseconds);
    _tick();
  }

  void endStroke() {
    final stroke = _stroke;
    if (stroke == null) return;
    // With event times the last point already is the end of the stroke.
    final end = _strokeT0 == null ? _strokeClock.elapsedMilliseconds : _strokeTimes.last;
    for (final p in _stabilizer?.finish() ?? const <StrokePoint>[]) {
      stroke.add(p);
      _strokeTimes.add(end);
    }
    _strokeClock.stop();
    _record(StrokeEvent(
      layerIndex: _active,
      layerId: activeLayer.id,
      stroke: stroke,
      timesMs: List<int>.unmodifiable(_strokeTimes),
      at: _now(),
    ));
    _commitStroke(stroke);
    if (!stroke.erase) _addRecent(stroke.color);
    _stroke = null;
    _stabilizer = null;
    _tick();
    notifyListeners();
  }

  void _commitStroke(Stroke stroke) {
    final layer = activeLayer;
    final baked = _render((c) {
      c.drawImage(layer.image, Offset.zero, Paint());
      StrokeRenderer.draw(c, stroke);
    });
    _pushUndo();
    _layers[_active] = layer.copyWith(image: baked);
  }

  /// Drops a stroke or a layer move that is in progress.
  void cancelStroke() {
    if (_stroke == null && _move == null) return;
    _stroke = null;
    _stabilizer = null;
    _move = null;
    _tick();
  }

  // ============================================================= move tool

  Offset? _move;

  /// How far the active layer is being dragged (canvas px), or null.
  Offset? get moveOffset => _move;

  /// Starts dragging the active layer's pixels. False if it can't move.
  bool beginMove() {
    cancelStroke();
    if (!activeLayer.visible) {
      _say(tr.layerHiddenMove);
      return false;
    }
    _move = Offset.zero;
    _tick();
    return true;
  }

  void updateMove(Offset by) {
    if (_move == null) return;
    _move = by;
    _tick();
  }

  /// Bakes the drag into the layer: one undo step. The offset is rounded to
  /// whole pixels so the art stays sharp; what leaves the canvas is cut off.
  void endMove() {
    final by = _move;
    if (by == null) return;
    _move = null;
    final d = Offset(by.dx.roundToDouble(), by.dy.roundToDouble());
    if (d == Offset.zero) {
      _tick();
      return;
    }
    translateLayer(_active, d);
  }

  /// Moves the pixels of the layer at [index] by [by] canvas px.
  void translateLayer(int index, Offset by) {
    if (index < 0 || index >= _layers.length || by == Offset.zero) return;
    cancelStroke();
    final layer = _layers[index];
    final moved = _render((c) => c.drawImage(layer.image, by, Paint()));
    _pushUndo();
    _layers[index] = layer.copyWith(image: moved);
    _recordOp(LayerOp.translate, <num>[index, by.dx, by.dy]);
    _tick();
    notifyListeners();
  }

  // =================================================================== fill

  Future<void> fillAt(Offset p) async {
    if (_fillBusy) return;
    final x = p.dx.floor();
    final y = p.dy.floor();
    if (x < 0 || y < 0 || x >= width || y >= height) return;
    if (!activeLayer.visible) {
      _say(tr.layerHiddenFill);
      return;
    }
    _fillBusy = true;
    notifyListeners();
    try {
      final fillColor = _color.withValues(alpha: 1.0);
      final tolerance = _fillTolerance;
      if (await _applyFill(p, fillColor, tolerance)) {
        _record(FillEvent(
          layerIndex: _active,
          layerId: activeLayer.id,
          point: p,
          color: fillColor,
          tolerance: tolerance,
          at: _now(),
        ));
        _addRecent(fillColor);
      }
    } finally {
      _fillBusy = false;
      notifyListeners();
    }
  }

  /// Flood-fills into the active layer. Returns false if nothing was filled.
  Future<bool> _applyFill(Offset p, Color fillColor, double tolerance) async {
    final x = p.dx.floor();
    final y = p.dy.floor();
    // The region is found on everything that is visible (like Procreate's
    // reference behaviour), but the colour goes into the active layer.
    final rgba = await _compositeRgba();
    if (rgba == null) return false;
    final pixels = await compute(
      floodFill,
      FillRequest(
        pixels: rgba,
        width: width,
        height: height,
        x: x,
        y: y,
        tolerance: (tolerance * 255).round(),
        color: fillColor.toARGB32(),
      ),
    );
    if (pixels == null) return false;
    final fillImage = await imageFromRgba(pixels, width, height);
    final target = activeLayer;
    final merged = _render((c) {
      c.drawImage(target.image, Offset.zero, Paint());
      c.drawImage(fillImage, Offset.zero, Paint());
    });
    fillImage.dispose();
    cancelStroke();
    _pushUndo();
    _layers[_active] = target.copyWith(image: merged);
    return true;
  }

  // ================================================================= layers

  void selectLayer(int index) {
    if (index < 0 || index >= _layers.length || index == _active) return;
    cancelStroke();
    _active = index;
    _recordOp(LayerOp.select, <num>[index]);
    notifyListeners();
  }

  void addLayer() {
    cancelStroke();
    _pushUndo();
    _layers.insert(_active + 1, _createLayer());
    _active++;
    _recordOp(LayerOp.add);
    notifyListeners();
  }

  void duplicateLayer(int index) {
    cancelStroke();
    _pushUndo();
    final src = _layers[index];
    _layers.insert(index + 1, src.copyWith(id: _nextId++, name: tr.copyOf(src.name)));
    _active = index + 1;
    _recordOp(LayerOp.duplicate, <num>[index]);
    notifyListeners();
  }

  void deleteLayer(int index) {
    cancelStroke();
    _pushUndo();
    _recordOp(LayerOp.delete, <num>[index]);
    if (_layers.length == 1) {
      _layers[index] = _layers[index].copyWith(image: _blankImage());
      notifyListeners();
      return;
    }
    _layers.removeAt(index);
    if (_active > index || _active >= _layers.length) _active--;
    _active = _active.clamp(0, _layers.length - 1);
    notifyListeners();
  }

  void clearLayer(int index) {
    cancelStroke();
    _pushUndo();
    _layers[index] = _layers[index].copyWith(image: _blankImage());
    _recordOp(LayerOp.clear, <num>[index]);
    notifyListeners();
  }

  void mergeDown(int index) {
    if (index <= 0 || index >= _layers.length) return;
    cancelStroke();
    _pushUndo();
    final upper = _layers[index];
    final lower = _layers[index - 1];
    // The lower layer's own blend mode is kept; its opacity is baked in.
    final merged = _render((c) {
      if (lower.visible) {
        c.drawImage(lower.image, Offset.zero, Paint()..color = Color.fromRGBO(0, 0, 0, lower.opacity));
      }
      if (upper.visible) c.drawImage(upper.image, Offset.zero, upper.compositePaint());
    });
    _layers[index - 1] = lower.copyWith(image: merged, opacity: 1.0, visible: true);
    _layers.removeAt(index);
    _active = index - 1;
    _recordOp(LayerOp.mergeDown, <num>[index]);
    notifyListeners();
  }

  /// Moves a layer in the stack (index 0 = bottom).
  void moveLayer(int from, int to) {
    if (from == to || from < 0 || to < 0 || from >= _layers.length || to >= _layers.length) {
      return;
    }
    cancelStroke();
    _pushUndo();
    final activeId = activeLayer.id;
    final layer = _layers.removeAt(from);
    _layers.insert(to, layer);
    _active = _layers.indexWhere((l) => l.id == activeId);
    _recordOp(LayerOp.move, <num>[from, to]);
    notifyListeners();
  }

  void toggleVisibility(int index) {
    _layers[index] = _layers[index].copyWith(visible: !_layers[index].visible);
    _recordOp(LayerOp.toggleVisibility, <num>[index]);
    notifyListeners();
  }

  /// Call once when an opacity slider drag starts, so the drag is one undo step.
  void beginLayerOpacityChange() {
    _pushUndo();
    _recordOp(LayerOp.beginOpacity);
  }

  void setLayerOpacity(int index, double opacity) {
    _layers[index] = _layers[index].copyWith(opacity: opacity.clamp(0.0, 1.0).toDouble());
    _recordOp(LayerOp.opacity, <num>[index, opacity]);
    notifyListeners();
  }

  void setLayerBlendMode(int index, BlendMode mode) {
    if (_layers[index].blendMode == mode) return;
    _pushUndo();
    _layers[index] = _layers[index].copyWith(blendMode: mode);
    _recordOp(LayerOp.blend, <num>[index, mode.index]);
    notifyListeners();
  }

  /// Empty document with one layer; [width] / [height] change the size.
  void newCanvas({int? width, int? height}) {
    cancelStroke();
    if (width != null) _width = width;
    if (height != null) _height = height;
    _timelapseWidth = _width;
    _timelapseHeight = _height;
    _nextId = 1;
    _layerNumber = 1;
    _layers = <Layer>[_createLayer()];
    _active = 0;
    _undo.clear();
    _redo.clear();
    _events.clear();
    _hiddenInTimelapse.clear();
    notifyListeners();
  }

  // ================================================================ imports

  /// Adds [image] as a new layer above the active one, scaled down (never up)
  /// to fit the canvas and centred. The image now belongs to the document.
  void addImageLayer(ui.Image image, {String? name}) {
    name ??= tr.imageDefaultName;
    cancelStroke();
    final scale = math.min(1.0, math.min(width / image.width, height / image.height));
    final w = image.width * scale;
    final h = image.height * scale;
    final dst = Rect.fromLTWH((width - w) / 2, (height - h) / 2, w, h);
    final baked = _render((c) => c.drawImageRect(
          image,
          Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
          dst,
          Paint()..filterQuality = FilterQuality.high,
        ));
    _pushUndo();
    _layers.insert(_active + 1, Layer(id: _nextId++, name: name, image: baked));
    _active++;
    _record(LayerOpEvent(LayerOp.addImage, name: name, image: image, at: _now()));
    _say(tr.imageAddedAsLayer);
    notifyListeners();
  }

  /// Inserts [image] (canvas sized) as a new layer at [index] and selects
  /// it; one undo step.
  void insertImageLayer(int index, ui.Image image, {required String name}) {
    cancelStroke();
    index = index.clamp(0, _layers.length);
    _pushUndo();
    _layers.insert(index, Layer(id: _nextId++, name: name, image: image));
    _active = index;
    _record(LayerOpEvent(LayerOp.insertImage, args: <num>[index], name: name, image: image, at: _now()));
    notifyListeners();
  }

  /// New pixels (canvas sized) for the layer at [index]; one undo step.
  void replaceLayerImage(int index, ui.Image image) {
    if (index < 0 || index >= _layers.length) return;
    cancelStroke();
    _pushUndo();
    _layers[index] = _layers[index].copyWith(image: image);
    _record(LayerOpEvent(LayerOp.replaceImage, args: <num>[index], image: image, at: _now()));
    notifyListeners();
  }

  /// RGBA pixels of a layer, premultiplied: the form [imageFromRgba] takes
  /// back, so edits that only clear pixels keep the rest exactly.
  Future<Uint8List?> layerRgba(int index) async {
    final data = await _layers[index].image.toByteData(format: ui.ImageByteFormat.rawRgba);
    return data?.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  }

  /// Unpremultiplied RGBA pixels of the visible picture, at most [maxEdge]
  /// on the long side (for palette extraction).
  Future<(Uint8List, int, int)?> pictureRgba({int maxEdge = 96}) async {
    final s = math.min(1.0, maxEdge / math.max(width, height));
    final w = math.max(1, (width * s).round());
    final h = math.max(1, (height * s).round());
    final image = renderVideoFrame(outWidth: w, outHeight: h, hiddenIds: const <int>{});
    final data = await image.toByteData(format: ui.ImageByteFormat.rawStraightRgba);
    image.dispose();
    if (data == null) return null;
    return (data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes), w, h);
  }

  /// Replaces the whole document with layers from a file (bottom first).
  /// Each image must already be [width] x [height]. Clears history and the
  /// time-lapse; the time-lapse then starts from this picture.
  void loadLayers(int width, int height, List<LoadedLayer> layers, {int? activeIndex}) {
    cancelStroke();
    final dropped = <Layer>[
      ..._layers,
      for (final s in _undo) ...s.layers,
      for (final s in _redo) ...s.layers,
    ];
    _width = width;
    _height = height;
    _nextId = 1;
    _layerNumber = 1;
    _layers = <Layer>[
      for (final l in layers)
        Layer(
          id: _nextId++,
          name: l.name,
          image: l.image,
          opacity: l.opacity,
          visible: l.visible,
          blendMode: l.blendMode,
        ),
    ];
    if (_layers.isEmpty) _layers.add(_createLayer());
    _layerNumber = _layers.length + 1;
    _active = (activeIndex ?? _layers.length - 1).clamp(0, _layers.length - 1);
    _undo.clear();
    _redo.clear();
    _events.clear();
    _timelapseWidth = width;
    _timelapseHeight = height;
    _hiddenInTimelapse.clear();
    for (var i = 0; i < layers.length && i < _layers.length; i++) {
      if (layers[i].hiddenInTimelapse) _hiddenInTimelapse.add(_layers[i].id);
    }
    _freeLayers(dropped);
    _record(LayerOpEvent(LayerOp.load, args: <num>[width, height, activeIndex ?? -1], layers: layers, at: _now()));
    notifyListeners();
  }

  /// Reopens a saved artwork exactly as it was: layers keep their ids and
  /// the saved time-lapse continues. [layers] must carry ids.
  void restore({
    required int width,
    required int height,
    required List<LoadedLayer> layers,
    required int? activeIndex,
    required int nextLayerId,
    required int nextLayerNumber,
    required int timelapseStartWidth,
    required int timelapseStartHeight,
    required List<TimelapseEvent> events,
  }) {
    cancelStroke();
    _width = width;
    _height = height;
    _layers = <Layer>[
      for (final l in layers)
        Layer(
          id: l.id!,
          name: l.name,
          image: l.image,
          opacity: l.opacity,
          visible: l.visible,
          blendMode: l.blendMode,
        ),
    ];
    final maxId = _layers.fold<int>(0, (m, l) => math.max(m, l.id));
    _nextId = math.max(nextLayerId, maxId + 1);
    if (_layers.isEmpty) _layers.add(_createLayer());
    _layerNumber = nextLayerNumber;
    _active = (activeIndex ?? _layers.length - 1).clamp(0, _layers.length - 1);
    _undo.clear();
    _redo.clear();
    _hiddenInTimelapse
      ..clear()
      ..addAll(<int>[
        for (var i = 0; i < layers.length; i++)
          if (layers[i].hiddenInTimelapse) layers[i].id!,
      ]);
    _events
      ..clear()
      ..addAll(events);
    _timelapseWidth = timelapseStartWidth;
    _timelapseHeight = timelapseStartHeight;
    notifyListeners();
  }

  /// Layer pixels never change in place (every edit makes a new image), so
  /// an encoded PNG stays valid for as long as its image is used.
  static final Expando<Uint8List> _pngCache = Expando<Uint8List>('png');

  /// PNG bytes of one layer, full canvas size.
  Future<Uint8List?> layerPng(int index) => pngOf(_layers[index].image);

  /// PNG bytes of [image], encoded once.
  static Future<Uint8List?> pngOf(ui.Image image) async {
    final cached = _pngCache[image];
    if (cached != null) return cached;
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    if (data == null) return null;
    final png = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
    _pngCache[image] = png;
    return png;
  }

  // ============================================================== history

  DocState captureState() => DocState._(_width, _height, List<Layer>.of(_layers), _active, _nextId, _layerNumber,
      List<_Snapshot>.of(_undo), List<_Snapshot>.of(_redo));

  void restoreState(DocState s) {
    _width = s._width;
    _height = s._height;
    _layers = List<Layer>.of(s._layers);
    _active = s._active;
    _nextId = s._nextId;
    _layerNumber = s._layerNumber;
    _undo
      ..clear()
      ..addAll(s._undo);
    _redo
      ..clear()
      ..addAll(s._redo);
  }

  /// Applies one recorded event (replay only, nothing is recorded).
  Future<void> replayEvent(TimelapseEvent e) async {
    switch (e) {
      case StrokeEvent():
        replayStroke(e);
      case FillEvent():
        await replayFill(e);
      case UndoEvent():
        undo();
      case RedoEvent():
        redo();
      case LayerOpEvent():
        replayLayerOp(e);
    }
  }

  /// Puts back the layers of an earlier moment (same canvas size), as one
  /// undo step. The layers get new ids; the history keeps everything.
  void restoreLayers(List<LoadedLayer> layers, {int? activeIndex}) {
    if (layers.isEmpty) return;
    cancelStroke();
    _pushUndo();
    _layers = <Layer>[
      for (final l in layers)
        Layer(
          id: _nextId++,
          name: l.name,
          image: l.image,
          opacity: l.opacity,
          visible: l.visible,
          blendMode: l.blendMode,
        ),
    ];
    _active = (activeIndex ?? _layers.length - 1).clamp(0, _layers.length - 1);
    _hiddenInTimelapse.clear();
    for (var i = 0; i < layers.length; i++) {
      if (layers[i].hiddenInTimelapse) _hiddenInTimelapse.add(_layers[i].id);
    }
    _record(LayerOpEvent(LayerOp.restore, args: <num>[activeIndex ?? -1], layers: layers, at: _now()));
    notifyListeners();
  }

  // ========================================================= time-lapse replay

  /// Makes [index] the active layer without recording (replay only).
  void replaySelect(int index) => _active = index.clamp(0, _layers.length - 1);

  /// Redoes a recorded layer operation (replay only, nothing is recorded).
  void replayLayerOp(LayerOpEvent e) {
    final a = e.args;
    int i(int n) => a[n].toInt();
    switch (e.op) {
      case LayerOp.select:
        selectLayer(i(0));
      case LayerOp.add:
        addLayer();
      case LayerOp.duplicate:
        duplicateLayer(i(0));
      case LayerOp.delete:
        deleteLayer(i(0));
      case LayerOp.clear:
        clearLayer(i(0));
      case LayerOp.mergeDown:
        mergeDown(i(0));
      case LayerOp.move:
        moveLayer(i(0), i(1));
      case LayerOp.toggleVisibility:
        toggleVisibility(i(0));
      case LayerOp.beginOpacity:
        beginLayerOpacityChange();
      case LayerOp.opacity:
        setLayerOpacity(i(0), a[1].toDouble());
      case LayerOp.blend:
        setLayerBlendMode(i(0), BlendMode.values[i(1)]);
      case LayerOp.addImage:
        final image = e.image;
        if (image != null) addImageLayer(image, name: e.name);
      case LayerOp.load:
        loadLayers(i(0), i(1), e.layers ?? const <LoadedLayer>[], activeIndex: i(2) < 0 ? null : i(2));
      case LayerOp.restore:
        restoreLayers(e.layers ?? const <LoadedLayer>[], activeIndex: i(0) < 0 ? null : i(0));
      case LayerOp.insertImage:
        final image = e.image;
        if (image != null) insertImageLayer(i(0), image, name: e.name ?? '');
      case LayerOp.replaceImage:
        final image = e.image;
        if (image != null) replaceLayerImage(i(0), image);
      case LayerOp.translate:
        translateLayer(i(0), Offset(a[1].toDouble(), a[2].toDouble()));
    }
  }

  void replayStroke(StrokeEvent e) {
    replaySelect(e.layerIndex);
    _commitStroke(e.stroke);
  }

  Future<void> replayFill(FillEvent e) async {
    replaySelect(e.layerIndex);
    await _applyFill(e.point, e.color, e.tolerance);
  }

  /// One video frame: visible layers except [hiddenIds], on white paper,
  /// scaled to [outWidth] x [outHeight]. [partial] is drawn into the active
  /// layer (a stroke that is still being drawn in the video).
  ///
  /// [view] (canvas coordinates, same shape as the output) is the part of
  /// the canvas to show, for a zooming camera; around the paper is
  /// [background]. [overlay] then draws in output pixels (a watermark).
  ui.Image renderVideoFrame({
    required int outWidth,
    required int outHeight,
    required Set<int> hiddenIds,
    Stroke? partial,
    Rect? view,
    Color background = const Color(0xFF1C1C1E),
    void Function(Canvas canvas, Size out)? overlay,
  }) {
    final recorder = ui.PictureRecorder();
    final c = Canvas(recorder);
    final rect = Offset.zero & size;
    c.save();
    if (view == null) {
      c.scale(outWidth / width, outHeight / height);
    } else {
      c.drawPaint(Paint()..color = background);
      c.scale(outWidth / view.width, outHeight / view.height);
      c.translate(-view.left, -view.top);
      c.clipRect(rect);
    }
    c.drawRect(rect, Paint()..color = Colors.white);
    for (var i = 0; i < _layers.length; i++) {
      final l = _layers[i];
      if (!l.visible || hiddenIds.contains(l.id)) continue;
      final paint = l.compositePaint(FilterQuality.medium);
      if (partial != null && i == _active) {
        c.saveLayer(rect, paint);
        c.drawImage(l.image, Offset.zero, Paint()..filterQuality = FilterQuality.medium);
        StrokeRenderer.draw(c, partial);
        c.restore();
      } else {
        c.drawImage(l.image, Offset.zero, paint);
      }
    }
    c.restore();
    overlay?.call(c, Size(outWidth.toDouble(), outHeight.toDouble()));
    final picture = recorder.endRecording();
    final image = picture.toImageSync(outWidth, outHeight);
    picture.dispose();
    return image;
  }

  // =============================================================== settings

  Tool _toolBeforeEyedropper = Tool.brush;

  void setTool(Tool t) {
    if (t == _tool) return;
    cancelStroke();
    if (t == Tool.eyedropper) _toolBeforeEyedropper = _tool;
    _tool = t;
    notifyListeners();
  }

  /// After picking a colour with the eyedropper tool, go back to the last tool.
  void leaveEyedropper() {
    if (_tool == Tool.eyedropper) setTool(_toolBeforeEyedropper);
  }

  void setBrushType(BrushType type) {
    settings.brush = type;
    notifyListeners();
  }

  void setSize(double size) {
    settings.size = size.clamp(kMinBrushSize, kMaxBrushSize).toDouble();
    notifyListeners();
  }

  void setOpacity(double opacity) {
    settings.opacity = opacity.clamp(0.02, 1.0).toDouble();
    notifyListeners();
  }

  void setColor(Color c) {
    _color = c;
    notifyListeners();
  }

  void setStabilization(double v) => setSmoothing(_smoothing.copyWith(streamLine: v));

  void setSmoothing(SmoothingSettings s) {
    _smoothing = s;
    notifyListeners();
  }

  void setFillTolerance(double v) {
    _fillTolerance = v.clamp(0.0, 1.0).toDouble();
    notifyListeners();
  }

  void setFingerDrawing(bool v) {
    _fingerDrawing = v;
    notifyListeners();
  }

  /// The first time an Apple Pencil touches the screen, fingers switch to
  /// gestures only (palm rejection). The user can turn finger drawing back on.
  void notifyStylusSeen() {
    if (_stylusSeen) return;
    _stylusSeen = true;
    if (_fingerDrawing) {
      _fingerDrawing = false;
      _say(tr.pencilDetected);
      notifyListeners();
    }
  }
}
