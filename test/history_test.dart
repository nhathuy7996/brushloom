
import 'package:flutter_test/flutter_test.dart';
import 'package:mydraw/history/history_replayer.dart';
import 'package:mydraw/state/document.dart';
import 'package:mydraw/timelapse/timelapse_codec.dart';
import 'package:mydraw/timelapse/timelapse_events.dart';

import 'timelapse_test.dart' show drawLine, isDark, pixels;

Future<bool> darkAt(DrawingDocument d, int y) async {
  final png = d.renderVideoFrame(outWidth: d.width, outHeight: d.height, hiddenIds: const <int>{});
  final px = await pixels(png);
  png.dispose();
  return isDark(px, d.width, 100, y);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  /// 40 lines (one per y), a deleted layer in the middle, then more lines.
  DrawingDocument busyDoc() {
    final doc = DrawingDocument(width: 200, height: 100)..setStabilization(0);
    for (var i = 0; i < 20; i++) {
      drawLine(doc, 2.0 + i * 2);
    }
    doc.addLayer();
    drawLine(doc, 90);
    doc.deleteLayer(doc.activeIndex); // the layer with y=90 is gone
    for (var i = 20; i < 40; i++) {
      drawLine(doc, 2.0 + i * 2);
    }
    return doc;
  }

  test('seeking rebuilds any moment, forwards and backwards', () async {
    final doc = busyDoc();
    final events = doc.timelapseEvents;
    final r = HistoryReplayer(events, startWidth: 200, startHeight: 100);
    final deleteAt = events.indexWhere((e) => e is LayerOpEvent && e.op == LayerOp.delete);

    await r.seek(events.length);
    expect(await darkAt(r.doc, 80), isTrue);
    expect(await darkAt(r.doc, 90), isFalse);

    await r.seek(deleteAt); // just before the delete
    expect(r.doc.layers.length, 2);
    expect(await darkAt(r.doc, 90), isTrue, reason: 'deleted layer is back in the past');
    expect(await darkAt(r.doc, 80), isFalse, reason: 'later lines not drawn yet');

    await r.seek(3);
    expect(await darkAt(r.doc, 2), isTrue);
    expect(await darkAt(r.doc, 30), isFalse);
    await r.seek(events.length);
    expect(r.doc.layers.length, doc.layers.length);
    r.dispose();
  });

  test('restoring an old moment is one undo step and recorded', () async {
    final doc = busyDoc();
    final r = HistoryReplayer(doc.timelapseEvents, startWidth: 200, startHeight: 100);
    await r.seek(5);
    final layers = <LoadedLayer>[for (final l in r.doc.layers) LoadedLayer(name: l.name, image: l.image)];
    final before = doc.timelapseEvents.length;
    doc.restoreLayers(layers);
    expect(await darkAt(doc, 80), isFalse);
    expect(await darkAt(doc, 2), isTrue);
    expect(doc.timelapseEvents.length, before + 1);
    expect((doc.timelapseEvents.last as LayerOpEvent).op, LayerOp.restore);

    // The replay of the whole history (time-lapse) ends on the restored state.
    final again = HistoryReplayer(doc.timelapseEvents, startWidth: 200, startHeight: 100);
    await again.seek(doc.timelapseEvents.length);
    expect(await darkAt(again.doc, 80), isFalse);

    doc.undo();
    expect(await darkAt(doc, 80), isTrue, reason: 'undo brings the newer version back');
    r.dispose();
    again.dispose();
  });

  test('events keep their time through save, and a branch keeps its history', () async {
    final start = DateTime.now().millisecondsSinceEpoch;
    final doc = busyDoc();
    final saved = await TimelapseCodec.decode(await TimelapseCodec.encode(doc));
    expect(saved.events.length, doc.timelapseEvents.length);
    for (final e in saved.events) {
      expect(e.at, isNotNull);
      expect(e.at! >= start - 1000, isTrue);
    }
    expect(saved.events.first.at, doc.timelapseEvents.first.at);

    final branch = await TimelapseCodec.decode(
        await TimelapseCodec.encodeEvents(doc.timelapseEvents.sublist(0, 10), startWidth: 200, startHeight: 100));
    expect(branch.events.length, 10);
    final r = HistoryReplayer(branch.events, startWidth: branch.startWidth, startHeight: branch.startHeight);
    await r.seek(10);
    expect(await darkAt(r.doc, 2), isTrue);
    expect(await darkAt(r.doc, 40), isFalse);
    r.dispose();
  });

  test('a recovered layer comes back on top of the current picture', () async {
    final doc = busyDoc();
    final r = HistoryReplayer(doc.timelapseEvents, startWidth: 200, startHeight: 100);
    final deleteAt = doc.timelapseEvents.indexWhere((e) => e is LayerOpEvent && e.op == LayerOp.delete);
    await r.seek(deleteAt);
    final lost = r.doc.layers.last;
    final count = doc.layers.length;
    doc.addImageLayer(lost.image, name: 'x');
    expect(doc.layers.length, count + 1);
    expect(await darkAt(doc, 90), isTrue);
    expect(await darkAt(doc, 80), isTrue);
    r.dispose();
  });
}

