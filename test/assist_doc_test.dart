import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mydraw/engine/flood_fill.dart';
import 'package:mydraw/history/history_replayer.dart';
import 'package:mydraw/state/document.dart';
import 'package:mydraw/timelapse/timelapse_codec.dart';
import 'package:mydraw/timelapse/timelapse_events.dart';

import 'timelapse_test.dart' show drawLine;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('layer pixels round-trip exactly, soft edges included', () async {
    final px = Uint8List(4 * 4 * 4);
    for (var i = 0; i < 16; i++) {
      px[i * 4] = 100; // premultiplied: 200 at half alpha
      px[i * 4 + 1] = 50;
      px[i * 4 + 2] = 25;
      px[i * 4 + 3] = 128;
    }
    final doc = DrawingDocument(width: 4, height: 4);
    final img = await imageFromRgba(px, 4, 4);
    doc.replaceLayerImage(0, img);
    final back = await doc.layerRgba(0);
    expect(back![3], 128);
    expect(back[0], closeTo(100, 1), reason: 'same form in and out');
    expect(back[1], closeTo(50, 1));
  });

  test('assistant layer ops are undoable, recorded, saved and replayed', () async {
    final doc = DrawingDocument(width: 200, height: 100)..setStabilization(0);
    drawLine(doc, 20);
    final solid = Uint8List(200 * 100 * 4);
    for (var i = 0; i < 200 * 100; i++) {
      solid[i * 4] = 255;
      solid[i * 4 + 3] = 255;
    }
    final flats = await imageFromRgba(solid, 200, 100);
    doc.insertImageLayer(0, flats, name: 'Flats');
    expect(doc.layers.length, 2);
    expect(doc.layers.first.name, 'Flats');
    expect(doc.activeIndex, 0);

    final blank = await imageFromRgba(Uint8List(200 * 100 * 4), 200, 100);
    doc.replaceLayerImage(1, blank);
    expect((await doc.layerRgba(1))!.any((v) => v != 0), isFalse);

    final ops = doc.timelapseEvents.whereType<LayerOpEvent>().map((e) => e.op).toList();
    expect(ops, containsAllInOrder(<LayerOp>[LayerOp.insertImage, LayerOp.replaceImage]));

    final saved = await TimelapseCodec.decode(await TimelapseCodec.encode(doc));
    final r = HistoryReplayer(saved.events, startWidth: 200, startHeight: 100);
    await r.seek(saved.events.length);
    expect(r.doc.layers.length, 2);
    expect(r.doc.layers.first.name, 'Flats');
    expect((await r.doc.layerRgba(1))!.any((v) => v != 0), isFalse);
    r.dispose();

    doc.undo();
    expect((await doc.layerRgba(1))!.any((v) => v != 0), isTrue, reason: 'cleanup undone');
    doc.undo();
    expect(doc.layers.length, 1, reason: 'flats undone');
  });
}
