import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import '../models/brush.dart';
import '../models/stroke.dart';
import '../services/openraster.dart' show decodeImageFile;
import '../state/document.dart';
import 'timelapse_events.dart';
import '../l10n/l10n.dart';

/// A time-lapse read back from disk.
class SavedTimelapse {
  const SavedTimelapse({required this.startWidth, required this.startHeight, required this.events});

  final int startWidth;
  final int startHeight;
  final List<TimelapseEvent> events;
}

class TimelapseFormatException implements Exception {
  const TimelapseFormatException(this.message);
  final String message;
  @override
  String toString() => tr.timelapseBroken(message);
}

/// Binary file of a document's time-lapse, saved next to the artwork:
///
///     "BLTL" u32 version, u32 startWidth, u32 startHeight, u32 count, events…
///
/// Little endian. Each event starts with a tag byte; strokes keep every point
/// with its pressure and time, image imports and file loads keep their PNGs.
/// Events never change once recorded, so each is encoded once and cached:
/// an autosave only encodes what was drawn since the last one.
class TimelapseCodec {
  /// 2: every event carries its wall-clock time (f64 ms, NaN = unknown).
  static const int _version = 2;
  static const List<int> _magic = <int>[0x42, 0x4C, 0x54, 0x4C]; // BLTL

  static const int _tagStroke = 0;
  static const int _tagFill = 1;
  static const int _tagUndo = 2;
  static const int _tagRedo = 3;
  static const int _tagLayerOp = 4;

  static const int _none = 0xFFFFFFFF;

  static final Expando<Uint8List> _cache = Expando<Uint8List>('timelapse');

  static Future<Uint8List> encode(DrawingDocument doc) =>
      encodeEvents(doc.timelapseEvents, startWidth: doc.timelapseStartWidth, startHeight: doc.timelapseStartHeight);

  /// [events] from a canvas of [startWidth] x [startHeight] (e.g. the first
  /// part of a history, for a branch).
  static Future<Uint8List> encodeEvents(List<TimelapseEvent> events,
      {required int startWidth, required int startHeight}) async {
    final out = BytesBuilder(copy: false);
    final head = _Writer()
      ..bytes(_magic)
      ..u32(_version)
      ..u32(startWidth)
      ..u32(startHeight)
      ..u32(events.length);
    out.add(head.take());
    for (final e in events) {
      final cached = _cache[e];
      if (cached != null) {
        out.add(cached);
        continue;
      }
      final bytes = await _encodeEvent(e);
      _cache[e] = bytes;
      out.add(bytes);
    }
    return out.takeBytes();
  }

  static Future<Uint8List> _encodeEvent(TimelapseEvent e) async {
    final w = _Writer();
    void head(int tag) => w
      ..u8(tag)
      ..f64(e.at?.toDouble() ?? double.nan);
    switch (e) {
      case StrokeEvent():
        final s = e.stroke;
        head(_tagStroke);
        w
          ..u32(e.layerIndex)
          ..u32(e.layerId)
          ..u8(s.brush.index)
          ..u32(s.color.toARGB32())
          ..f32(s.size)
          ..f32(s.opacity)
          ..u8(s.erase ? 1 : 0)
          ..u32(s.seed)
          ..u32(s.points.length);
        for (var i = 0; i < s.points.length; i++) {
          final p = s.points[i];
          w
            ..f32(p.position.dx)
            ..f32(p.position.dy)
            ..f32(p.pressure)
            ..u32(i < e.timesMs.length ? e.timesMs[i] : (e.timesMs.isEmpty ? 0 : e.timesMs.last));
        }
      case FillEvent():
        head(_tagFill);
        w
          ..u32(e.layerIndex)
          ..u32(e.layerId)
          ..f32(e.point.dx)
          ..f32(e.point.dy)
          ..u32(e.color.toARGB32())
          ..f32(e.tolerance);
      case UndoEvent():
        head(_tagUndo);
      case RedoEvent():
        head(_tagRedo);
      case LayerOpEvent():
        head(_tagLayerOp);
        w
          ..u8(e.op.index)
          ..u8(e.args.length);
        for (final a in e.args) {
          w.f64(a.toDouble());
        }
        w.string(e.name);
        w.blob(e.image == null ? null : await DrawingDocument.pngOf(e.image!));
        final layers = e.layers;
        if (layers == null) {
          w.u32(_none);
        } else {
          w.u32(layers.length);
          for (final l in layers) {
            w
              ..string(l.name)
              ..f32(l.opacity)
              ..u8(l.visible ? 1 : 0)
              ..u8(l.blendMode.index)
              ..u8(l.hiddenInTimelapse ? 1 : 0)
              ..blob(await DrawingDocument.pngOf(l.image));
          }
        }
    }
    return w.take();
  }

  static Future<SavedTimelapse> decode(Uint8List bytes) async {
    final r = _Reader(bytes);
    for (final m in _magic) {
      if (r.u8() != m) throw TimelapseFormatException(tr.tlBadFormat);
    }
    final version = r.u32();
    if (version > _version) throw TimelapseFormatException(tr.tlNewerVersion);
    final startWidth = r.u32();
    final startHeight = r.u32();
    final count = r.u32();
    final events = <TimelapseEvent>[];
    for (var n = 0; n < count; n++) {
      final tag = r.u8();
      int? at;
      if (version >= 2) {
        final t = r.f64();
        at = t.isNaN ? null : t.round();
      }
      switch (tag) {
        case _tagStroke:
          final layerIndex = r.u32();
          final layerId = r.u32();
          final brush = BrushType.values[r.u8()];
          final color = ui.Color(r.u32());
          final size = r.f32();
          final opacity = r.f32();
          final erase = r.u8() == 1;
          final seed = r.u32();
          final stroke = Stroke(brush: brush, color: color, size: size, opacity: opacity, erase: erase, seed: seed);
          final points = r.u32();
          final times = <int>[];
          for (var i = 0; i < points; i++) {
            final x = r.f32();
            final y = r.f32();
            stroke.add(StrokePoint(ui.Offset(x, y), r.f32()));
            times.add(r.u32());
          }
          events.add(StrokeEvent(
            layerIndex: layerIndex,
            layerId: layerId,
            stroke: stroke,
            timesMs: List<int>.unmodifiable(times),
            at: at,
          ));
        case _tagFill:
          events.add(FillEvent(
            layerIndex: r.u32(),
            layerId: r.u32(),
            point: ui.Offset(r.f32(), r.f32()),
            color: ui.Color(r.u32()),
            tolerance: r.f32(),
            at: at,
          ));
        case _tagUndo:
          events.add(UndoEvent(at: at));
        case _tagRedo:
          events.add(RedoEvent(at: at));
        case _tagLayerOp:
          final opIndex = r.u8();
          if (opIndex >= LayerOp.values.length) throw TimelapseFormatException(tr.tlUnknownOp);
          final args = <num>[for (var i = r.u8(); i > 0; i--) r.f64()];
          final name = r.string();
          final png = r.blob();
          final image = png == null ? null : await decodeImageFile(png, maxEdge: 1 << 20);
          final layerCount = r.u32();
          List<LoadedLayer>? layers;
          if (layerCount != _none) {
            layers = <LoadedLayer>[];
            for (var i = 0; i < layerCount; i++) {
              final layerName = r.string() ?? '';
              final opacity = r.f32();
              final visible = r.u8() == 1;
              final blend = ui.BlendMode.values[r.u8()];
              final hidden = r.u8() == 1;
              final layerPng = r.blob();
              if (layerPng == null) throw TimelapseFormatException(tr.tlLayerNoImage);
              layers.add(LoadedLayer(
                name: layerName,
                image: await decodeImageFile(layerPng, maxEdge: 1 << 20),
                opacity: opacity,
                visible: visible,
                blendMode: blend,
                hiddenInTimelapse: hidden,
              ));
            }
          }
          events.add(LayerOpEvent(LayerOp.values[opIndex], args: args, name: name, image: image, layers: layers, at: at));
        default:
          throw TimelapseFormatException(tr.tlUnknownEvent(tag));
      }
    }
    return SavedTimelapse(startWidth: startWidth, startHeight: startHeight, events: events);
  }
}

class _Writer {
  final BytesBuilder _out = BytesBuilder();
  final ByteData _scratch = ByteData(8);

  void bytes(List<int> b) => _out.add(b);
  void u8(int v) => _out.addByte(v);
  void u32(int v) {
    _scratch.setUint32(0, v, Endian.little);
    _out.add(_scratch.buffer.asUint8List(0, 4));
  }

  void f32(double v) {
    _scratch.setFloat32(0, v, Endian.little);
    _out.add(_scratch.buffer.asUint8List(0, 4));
  }

  void f64(double v) {
    _scratch.setFloat64(0, v, Endian.little);
    _out.add(_scratch.buffer.asUint8List(0, 8));
  }

  void blob(Uint8List? b) {
    if (b == null) {
      u32(TimelapseCodec._none);
      return;
    }
    u32(b.length);
    _out.add(b);
  }

  void string(String? s) => blob(s == null ? null : Uint8List.fromList(utf8.encode(s)));

  Uint8List take() => _out.takeBytes();
}

class _Reader {
  _Reader(this._bytes) : _data = ByteData.sublistView(_bytes);

  final Uint8List _bytes;
  final ByteData _data;
  int _pos = 0;

  void _need(int n) {
    if (_pos + n > _bytes.length) throw TimelapseFormatException(tr.tlTruncated);
  }

  int u8() {
    _need(1);
    return _bytes[_pos++];
  }

  int u32() {
    _need(4);
    final v = _data.getUint32(_pos, Endian.little);
    _pos += 4;
    return v;
  }

  double f32() {
    _need(4);
    final v = _data.getFloat32(_pos, Endian.little);
    _pos += 4;
    return v;
  }

  double f64() {
    _need(8);
    final v = _data.getFloat64(_pos, Endian.little);
    _pos += 8;
    return v;
  }

  Uint8List? blob() {
    final n = u32();
    if (n == TimelapseCodec._none) return null;
    _need(n);
    // A copy, not a view: the web image decoder reads the view's whole
    // underlying buffer, so a PNG in the middle of the file failed there.
    final b = _bytes.sublist(_pos, _pos + n);
    _pos += n;
    return b;
  }

  String? string() {
    final b = blob();
    return b == null ? null : utf8.decode(b, allowMalformed: true);
  }
}
