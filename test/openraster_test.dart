import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:archive/archive.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mydraw/services/openraster.dart';
import 'package:mydraw/state/document.dart';
import 'package:mydraw/timelapse/timelapse_renderer.dart';

/// Solid [color] square of [size] as PNG bytes.
Future<Uint8List> squarePng(int size, Color color) async {
  final recorder = ui.PictureRecorder();
  Canvas(recorder).drawRect(Rect.fromLTWH(0, 0, size.toDouble(), size.toDouble()), Paint()..color = color);
  final img = recorder.endRecording().toImageSync(size, size);
  final data = await img.toByteData(format: ui.ImageByteFormat.png);
  img.dispose();
  return data!.buffer.asUint8List();
}

Future<ui.Image> square(int size, Color color) async {
  final codec = await ui.instantiateImageCodec(await squarePng(size, color));
  return (await codec.getNextFrame()).image;
}

Future<Uint8List> rgba(ui.Image img) async =>
    (await img.toByteData(format: ui.ImageByteFormat.rawRgba))!.buffer.asUint8List();

int alphaAt(Uint8List px, int width, int x, int y) => px[(y * width + x) * 4 + 3];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('reads layer order, offsets, visibility, opacity and blend mode', () async {
    final archive = Archive()
      ..addFile(ArchiveFile('mimetype', 16, 'image/openraster'.codeUnits))
      ..addFile(ArchiveFile.string('stack.xml', '''
<image w="100" h="80" version="0.0.5"><stack>
  <layer name="Trên &amp; cùng" src="data/top.png" x="60" y="40" opacity="0.5" composite-op="svg:multiply"/>
  <stack name="group" x="10" y="0" visibility="hidden">
    <layer name="Trong nhóm" src="data/mid.png" x="0" y="0"/>
  </stack>
  <layer name="Dưới" src="data/bottom.png" x="0" y="0"/>
</stack></image>'''))
      ..addFile(ArchiveFile.bytes('data/top.png', await squarePng(20, const Color(0xFFFF0000))))
      ..addFile(ArchiveFile.bytes('data/mid.png', await squarePng(10, const Color(0xFF00FF00))))
      ..addFile(ArchiveFile.bytes('data/bottom.png', await squarePng(100, const Color(0xFF0000FF))));
    final bytes = Uint8List.fromList(ZipEncoder().encodeBytes(archive));
    expect(isOpenRaster(bytes), isTrue);

    final ora = await readOpenRaster(bytes);
    expect(ora.width, 100);
    expect(ora.height, 80);
    expect(ora.layers.map((l) => l.name).toList(), <String>['Dưới', 'Trong nhóm', 'Trên & cùng']);
    expect(ora.layers[1].visible, isFalse); // inherited from the hidden group
    expect(ora.layers[2].opacity, closeTo(0.5, 1e-6));
    expect(ora.layers[2].blendMode, BlendMode.multiply);
    for (final l in ora.layers) {
      expect(l.image.width, 100);
      expect(l.image.height, 80);
    }

    // The 20 px top square sits at (60, 40); the group shifts its layer by x=10.
    final top = await rgba(ora.layers[2].image);
    expect(alphaAt(top, 100, 59, 50), 0);
    expect(alphaAt(top, 100, 61, 41), 255);
    expect(alphaAt(top, 100, 79, 59), 255);
    final mid = await rgba(ora.layers[1].image);
    expect(alphaAt(mid, 100, 5, 5), 0);
    expect(alphaAt(mid, 100, 15, 5), 255);
  });

  test('save then open keeps every layer', () async {
    final doc = DrawingDocument(width: 120, height: 90);
    doc.addImageLayer(await square(30, const Color(0xFFFF0000)), name: 'Đỏ');
    doc.setLayerOpacity(1, 0.4);
    doc.setLayerBlendMode(1, BlendMode.screen);
    doc.toggleVisibility(0);
    final merged = (await doc.exportPng(transparent: true))!;
    final bytes = await writeOpenRaster(doc, merged: merged);

    final stack = utf8.decode(ZipDecoder().decodeBytes(bytes).findFile('stack.xml')!.content as List<int>);
    expect(stack, contains('name="Đỏ"'));

    final ora = await readOpenRaster(bytes);
    expect(ora.width, 120);
    expect(ora.layers.length, 2);
    expect(ora.layers[0].visible, isFalse);
    expect(ora.layers[1].name, 'Đỏ');
    expect(ora.layers[1].opacity, closeTo(0.4, 1e-3));
    expect(ora.layers[1].blendMode, BlendMode.screen);
    // The 30 px image was centred: (45..75, 30..60).
    final px = await rgba(ora.layers[1].image);
    expect(alphaAt(px, 120, 60, 45), 255);
    expect(alphaAt(px, 120, 40, 45), 0);

    final opened = DrawingDocument();
    opened.loadLayers(ora.width, ora.height, ora.layers);
    expect(opened.width, 120);
    expect(opened.height, 90);
    expect(opened.layers.length, 2);
    expect(opened.canUndo, isFalse);
  });

  test('image import is undoable and the time-lapse replays a loaded file', () async {
    final doc = DrawingDocument(width: 64, height: 48);
    final ora = OraDocument(64, 48, <LoadedLayer>[
      LoadedLayer(name: 'nền', image: await square(64, const Color(0xFF000000))),
    ]);
    doc.loadLayers(ora.width, ora.height, ora.layers);
    doc.addImageLayer(await square(16, const Color(0xFFFFFFFF)), name: 'ảnh');
    expect(doc.layers.length, 2);
    doc.undo();
    expect(doc.layers.length, 1);
    doc.redo();
    expect(doc.layers.length, 2);

    final r = TimelapseRenderer(doc, mode: TimelapseMode.short30s);
    expect(r.isEmpty, isFalse);
    ui.Image? last;
    await for (final f in r.frames()) {
      if (f.image != null) {
        last?.dispose();
        last = f.image;
      }
    }
    final px = await rgba(last!);
    final w = last.width;
    final h = last.height;
    // Black background from the file, white imported square in the middle.
    expect(px[((h ~/ 2) * w + (w ~/ 2)) * 4], greaterThan(200));
    expect(px[(2 * w + 2) * 4], lessThan(50));
  });
}
