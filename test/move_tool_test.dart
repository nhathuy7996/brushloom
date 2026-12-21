import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mydraw/history/history_replayer.dart';
import 'package:mydraw/models/brush.dart';
import 'package:mydraw/state/document.dart';
import 'package:mydraw/timelapse/timelapse_codec.dart';
import 'package:mydraw/timelapse/timelapse_events.dart';

import 'timelapse_test.dart' show drawLine, isDark, pixels;

Future<bool> darkAt(DrawingDocument d, int x, int y) async {
  final img = d.renderVideoFrame(outWidth: d.width, outHeight: d.height, hiddenIds: const <int>{});
  final px = await pixels(img);
  img.dispose();
  return isDark(px, d.width, x, y);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('dragging moves the active layer by whole pixels, one undo step', () async {
    final doc = DrawingDocument(width: 200, height: 100)..setStabilization(0);
    drawLine(doc, 20);
    doc.setTool(Tool.move);
    expect(doc.beginMove(), isTrue);
    doc.updateMove(const Offset(3, 39.6)); // rounds to (3, 40)
    expect(doc.moveOffset, const Offset(3, 39.6));
    doc.endMove();
    expect(doc.moveOffset, isNull);

    expect(await darkAt(doc, 100, 20), isFalse);
    expect(await darkAt(doc, 100, 60), isTrue);
    final op = doc.timelapseEvents.last as LayerOpEvent;
    expect(op.op, LayerOp.translate);
    expect(op.args, <num>[0, 3, 40]);

    doc.undo();
    expect(await darkAt(doc, 100, 20), isTrue);
    expect(await darkAt(doc, 100, 60), isFalse);
  });

  test('a still tap or a cancel changes nothing', () {
    final doc = DrawingDocument(width: 200, height: 100)..setStabilization(0);
    drawLine(doc, 20);
    final before = doc.activeLayer.image;
    doc.setTool(Tool.move);
    doc.beginMove();
    doc.endMove();
    doc.beginMove();
    doc.updateMove(const Offset(10, 10));
    doc.cancelStroke();
    expect(doc.activeLayer.image, same(before));
    expect(doc.timelapseEvents.whereType<LayerOpEvent>().where((e) => e.op == LayerOp.translate), isEmpty);
  });

  test('a hidden layer does not move', () {
    final doc = DrawingDocument(width: 200, height: 100);
    doc.toggleVisibility(0);
    doc.setTool(Tool.move);
    expect(doc.beginMove(), isFalse);
    expect(doc.moveOffset, isNull);
  });

  test('moves survive saving the time-lapse and replay in the history', () async {
    final doc = DrawingDocument(width: 200, height: 100)..setStabilization(0);
    drawLine(doc, 20);
    doc.translateLayer(0, const Offset(0, 50));
    final saved = await TimelapseCodec.decode(await TimelapseCodec.encode(doc));
    final r = HistoryReplayer(saved.events, startWidth: 200, startHeight: 100);
    await r.seek(saved.events.length);
    expect(await darkAt(r.doc, 100, 70), isTrue);
    expect(await darkAt(r.doc, 100, 20), isFalse);
    r.dispose();
  });
}
