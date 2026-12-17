import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

import '../state/document.dart';

/// OpenRaster (.ora): a zip with `stack.xml` and one PNG per layer.
/// Krita, GIMP and MyPaint read and write it; tool/boneanim_to_ora.py makes it.

const Map<String, BlendMode> _opToBlend = <String, BlendMode>{
  'svg:src-over': BlendMode.srcOver,
  'svg:multiply': BlendMode.multiply,
  'svg:screen': BlendMode.screen,
  'svg:overlay': BlendMode.overlay,
  'svg:darken': BlendMode.darken,
  'svg:lighten': BlendMode.lighten,
  'svg:color-dodge': BlendMode.colorDodge,
  'svg:color-burn': BlendMode.colorBurn,
  'svg:hard-light': BlendMode.hardLight,
  'svg:soft-light': BlendMode.softLight,
  'svg:difference': BlendMode.difference,
  'svg:exclusion': BlendMode.exclusion,
  'svg:hue': BlendMode.hue,
  'svg:saturation': BlendMode.saturation,
  'svg:color': BlendMode.color,
  'svg:luminosity': BlendMode.luminosity,
  'svg:plus': BlendMode.plus,
};

String _blendToOp(BlendMode m) =>
    _opToBlend.entries.firstWhere((e) => e.value == m, orElse: () => _opToBlend.entries.first).key;

/// Largest canvas edge we accept; bigger files are scaled down to fit.
const int kMaxCanvasEdge = 4096;

class OraDocument {
  const OraDocument(this.width, this.height, this.layers, {this.activeIndex, this.nextLayerId, this.nextLayerNumber});

  final int width;
  final int height;

  /// Bottom layer first.
  final List<LoadedLayer> layers;

  /// Layer marked `selected` in the file, if any.
  final int? activeIndex;

  /// Brushloom's layer counters, present when the file was saved by it and
  /// every layer has its id.
  final int? nextLayerId;
  final int? nextLayerNumber;

  /// Layers carry their saved ids, so a saved time-lapse can continue.
  bool get hasLayerIds => nextLayerId != null && layers.every((l) => l.id != null);
}

/// Brushloom's own layer attribute: the layer is left out of time-lapse videos.
const String _kTimelapseAttr = 'brushloom:timelapse';
const String _kIdAttr = 'brushloom:id';
const String _kNextIdAttr = 'brushloom:next-id';
const String _kNextNumberAttr = 'brushloom:next-number';

class OraFormatException implements Exception {
  const OraFormatException(this.message);
  final String message;
  @override
  String toString() => message;
}

String _unescape(String s) => s
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll('&quot;', '"')
    .replaceAll('&apos;', "'")
    .replaceAll('&amp;', '&');

String _escape(String s) => s
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;');

Map<String, String> _attrs(String s) => <String, String>{
      for (final m in RegExp(r'''([\w:-]+)\s*=\s*("([^"]*)"|'([^']*)')''').allMatches(s))
        m.group(1)!: _unescape(m.group(3) ?? m.group(4) ?? ''),
    };

class _RawLayer {
  _RawLayer(this.name, this.src, this.x, this.y, this.opacity, this.visible, this.blend,
      {this.selected = false, this.hiddenInTimelapse = false, this.id});
  final String name;
  final String src;
  final int x;
  final int y;
  final double opacity;
  final bool visible;
  final BlendMode blend;
  final bool selected;
  final bool hiddenInTimelapse;
  final int? id;
}

/// Decodes a PNG/JPEG/HEIC… file, at most [maxEdge] px on the long side.
Future<ui.Image> decodeImageFile(Uint8List bytes, {int maxEdge = kMaxCanvasEdge}) async {
  final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
  final codec = await ui.instantiateImageCodecWithSize(buffer, getTargetSize: (w, h) {
    final s = math.min(1.0, maxEdge / math.max(w, h));
    return ui.TargetImageSize(width: math.max(1, (w * s).round()), height: math.max(1, (h * s).round()));
  });
  final frame = await codec.getNextFrame();
  codec.dispose();
  return frame.image;
}

Future<ui.Image> _decode(Uint8List bytes) async {
  final codec = await ui.instantiateImageCodec(bytes);
  final frame = await codec.getNextFrame();
  codec.dispose();
  return frame.image;
}

/// Zip whose central directory (at the end of the file) names `stack.xml`.
bool isOpenRaster(Uint8List bytes) {
  if (bytes.length < 22 || bytes[0] != 0x50 || bytes[1] != 0x4B) return false;
  const needle = 'stack.xml';
  final start = math.max(0, bytes.length - 65536);
  final tail = String.fromCharCodes(bytes, start);
  return tail.contains(needle) || String.fromCharCodes(bytes, 0, math.min(bytes.length, 4096)).contains(needle);
}

Future<OraDocument> readOpenRaster(Uint8List bytes) async {
  final Archive zip;
  try {
    zip = ZipDecoder().decodeBytes(bytes);
  } catch (_) {
    throw const OraFormatException('File không phải OpenRaster (.ora) hợp lệ');
  }
  final stackFile = zip.findFile('stack.xml');
  if (stackFile == null) throw const OraFormatException('Thiếu stack.xml trong file .ora');
  final utf8Xml = utf8.decode(stackFile.content as List<int>, allowMalformed: true);

  int? w;
  int? h;
  int? nextId;
  int? nextNumber;
  // Walk tags; nested <stack> groups multiply opacity / visibility and offset.
  final raw = <_RawLayer>[];
  final groups = <({double opacity, bool visible, int x, int y})>[(opacity: 1, visible: true, x: 0, y: 0)];
  for (final m in RegExp(r'<(/?)([\w:-]+)([^>]*?)(/?)>').allMatches(utf8Xml)) {
    final closing = m.group(1) == '/';
    final tag = m.group(2)!;
    final a = _attrs(m.group(3)!);
    final selfClosing = m.group(4) == '/';
    if (tag == 'image' && !closing) {
      w = int.tryParse(a['w'] ?? '');
      h = int.tryParse(a['h'] ?? '');
      nextId = int.tryParse(a[_kNextIdAttr] ?? '');
      nextNumber = int.tryParse(a[_kNextNumberAttr] ?? '');
    } else if (tag == 'stack') {
      if (closing) {
        if (groups.length > 1) groups.removeLast();
      } else if (!selfClosing) {
        final g = groups.last;
        groups.add((
          opacity: g.opacity * (double.tryParse(a['opacity'] ?? '') ?? 1),
          visible: g.visible && a['visibility'] != 'hidden',
          x: g.x + (int.tryParse(a['x'] ?? '') ?? 0),
          y: g.y + (int.tryParse(a['y'] ?? '') ?? 0),
        ));
      }
    } else if (tag == 'layer' && !closing) {
      final src = a['src'];
      if (src == null) continue;
      final g = groups.last;
      raw.add(_RawLayer(
        a['name'] ?? 'Lớp ${raw.length + 1}',
        src,
        g.x + (double.tryParse(a['x'] ?? '') ?? 0).round(),
        g.y + (double.tryParse(a['y'] ?? '') ?? 0).round(),
        (g.opacity * (double.tryParse(a['opacity'] ?? '') ?? 1)).clamp(0.0, 1.0).toDouble(),
        g.visible && a['visibility'] != 'hidden',
        _opToBlend[a['composite-op']] ?? BlendMode.srcOver,
        selected: a['selected'] == 'true',
        hiddenInTimelapse: a[_kTimelapseAttr] == 'hidden',
        id: int.tryParse(a[_kIdAttr] ?? ''),
      ));
    }
  }
  if (w == null || h == null || w <= 0 || h <= 0) {
    throw const OraFormatException('stack.xml không có kích thước canvas');
  }
  if (raw.isEmpty) throw const OraFormatException('File .ora không có lớp nào');

  final scale = math.min(1.0, kMaxCanvasEdge / math.max(w, h));
  final cw = (w * scale).round();
  final ch = (h * scale).round();

  final layers = <LoadedLayer>[];
  int? active;
  // stack.xml lists the top layer first; documents keep the bottom first.
  for (final r in raw.reversed) {
    final file = zip.findFile(r.src);
    if (file == null) continue;
    final src = await _decode(Uint8List.fromList(file.content as List<int>));
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..scale(scale);
    canvas.drawImage(src, Offset(r.x.toDouble(), r.y.toDouble()), Paint()..filterQuality = FilterQuality.high);
    final picture = recorder.endRecording();
    final image = picture.toImageSync(cw, ch);
    picture.dispose();
    src.dispose();
    if (r.selected) active = layers.length;
    layers.add(LoadedLayer(
      name: r.name,
      image: image,
      opacity: r.opacity,
      visible: r.visible,
      blendMode: r.blend,
      hiddenInTimelapse: r.hiddenInTimelapse,
      // A rescaled file no longer matches its time-lapse.
      id: scale == 1.0 ? r.id : null,
    ));
  }
  return OraDocument(cw, ch, layers, activeIndex: active, nextLayerId: nextId, nextLayerNumber: nextNumber);
}

/// Layered file of [doc]: every layer full canvas size with its name,
/// opacity, visibility and blend mode, the flattened picture and an optional
/// thumbnail. The zip is built off the UI thread where the platform allows.
Future<Uint8List> writeOpenRaster(DrawingDocument doc, {required Uint8List merged, Uint8List? thumbnail}) async {
  final layers = doc.layers;
  final lines = <String>[
    '<?xml version="1.0" encoding="UTF-8"?>',
    '<image w="${doc.width}" h="${doc.height}" version="0.0.5" xmlns:brushloom="https://brushloom.app/ora" '
        '$_kNextIdAttr="${doc.nextLayerId}" $_kNextNumberAttr="${doc.nextLayerNumber}">',
    '<stack>',
  ];
  final files = <(String, Uint8List)>[];
  for (var i = layers.length - 1; i >= 0; i--) {
    final l = layers[i];
    final png = await doc.layerPng(i);
    if (png == null) continue;
    final src = 'data/layer${i.toString().padLeft(3, '0')}.png';
    files.add((src, png));
    lines.add('<layer name="${_escape(l.name)}" src="$src" x="0" y="0" '
        'opacity="${l.opacity.toStringAsFixed(3)}" visibility="${l.visible ? 'visible' : 'hidden'}" '
        'composite-op="${_blendToOp(l.blendMode)}" $_kIdAttr="${l.id}"'
        '${i == doc.activeIndex ? ' selected="true"' : ''}'
        '${doc.isHiddenInTimelapse(l) ? ' $_kTimelapseAttr="hidden"' : ''}/>');
  }
  lines.addAll(<String>['</stack>', '</image>']);
  final entries = <(String, Uint8List, bool)>[
    ('mimetype', Uint8List.fromList('image/openraster'.codeUnits), false),
    ('stack.xml', Uint8List.fromList(utf8.encode(lines.join('\n'))), true),
    for (final (src, png) in files) (src, png, false),
    ('mergedimage.png', merged, false),
    if (thumbnail != null) ('Thumbnails/thumbnail.png', thumbnail, false),
  ];
  return compute(_zip, entries);
}

/// (name, bytes, compress) in order; PNGs are already compressed.
Uint8List _zip(List<(String, Uint8List, bool)> entries) {
  final archive = Archive();
  for (final (name, data, compress) in entries) {
    final f = ArchiveFile(name, data.length, data);
    if (!compress) f.compression = CompressionType.none;
    archive.addFile(f);
  }
  return Uint8List.fromList(ZipEncoder().encodeBytes(archive));
}

/// The flattened picture stored in an .ora file (`mergedimage.png`), if any.
Uint8List? mergedImageOf(Uint8List ora) {
  try {
    final file = ZipDecoder().decodeBytes(ora).findFile('mergedimage.png');
    return file == null ? null : Uint8List.fromList(file.content as List<int>);
  } catch (_) {
    return null;
  }
}
