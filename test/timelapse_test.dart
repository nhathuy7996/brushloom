import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mydraw/models/stroke.dart';
import 'package:mydraw/services/openraster.dart';
import 'package:mydraw/state/document.dart';
import 'package:mydraw/timelapse/timelapse_codec.dart';
import 'package:mydraw/timelapse/timelapse_events.dart';
import 'package:mydraw/timelapse/timelapse_renderer.dart';

void drawLine(DrawingDocument doc, double y) {
  doc.beginStroke(StrokePoint(Offset(10, y), 1));
  for (var x = 12.0; x <= 190; x += 2) {
    doc.extendStroke(StrokePoint(Offset(x, y), 1));
  }
  doc.endStroke();
}

Future<Uint8List> pixels(ui.Image img) async {
  final data = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
  return data!.buffer.asUint8List();
}

bool isDark(Uint8List px, int width, int x, int y) => px[(y * width + x) * 4] < 128;

Future<Uint8List> lastFrame(TimelapseRenderer r) async {
  ui.Image? last;
  await for (final f in r.frames()) {
    if (f.image != null) {
      last?.dispose();
      last = f.image;
    }
  }
  final px = await pixels(last!);
  last.dispose();
  return px;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  timelapseSaveTests();

  test('replay rebuilds the picture, honours undo and hidden layers', () async {
    final doc = DrawingDocument(width: 200, height: 100)..setStabilization(0);
    drawLine(doc, 10); // layer 1, visible in video
    drawLine(doc, 50);
    doc.undo(); // the y=50 line must not be in the final frame
    doc.addLayer();
    drawLine(doc, 80); // layer 2, hidden from the video
    doc.setHiddenInTimelapse(doc.activeIndex, true);

    expect(doc.timelapseEvents.whereType<StrokeEvent>().length, 3);
    expect(doc.timelapseEvents.whereType<UndoEvent>().length, 1);

    final r = TimelapseRenderer(doc, mode: TimelapseMode.short30s);
    expect(r.outWidth, 200);
    expect(r.outHeight, 100);
    final px = await lastFrame(r);
    expect(isDark(px, 200, 100, 10), isTrue, reason: 'visible stroke');
    expect(isDark(px, 200, 100, 50), isFalse, reason: 'undone stroke');
    expect(isDark(px, 200, 100, 80), isFalse, reason: 'layer hidden from time-lapse');

    doc.setHiddenInTimelapse(doc.activeIndex, false);
    final px2 = await lastFrame(TimelapseRenderer(doc, mode: TimelapseMode.full));
    expect(isDark(px2, 200, 100, 80), isTrue, reason: 'layer shown again');
  });

  test('30 s mode never exceeds ~30 s, full mode keeps real speed', () {
    final doc = DrawingDocument(width: 64, height: 64);
    // Fake a long session: 100 strokes of 1 s each.
    final events = <TimelapseEvent>[
      for (var i = 0; i < 100; i++)
        StrokeEvent(
          layerIndex: 0,
          layerId: 1,
          stroke: Stroke(brush: doc.settings.brush, color: const Color(0xFF000000), size: 4, opacity: 1, erase: false, seed: 1)
            ..add(const StrokePoint(Offset(1, 1), 1)),
          timesMs: const <int>[0, 1000],
        ),
    ];
    final short = TimelapseRenderer.fromEvents(events, width: 64, height: 64, hiddenIds: const <int>{}, mode: TimelapseMode.short30s);
    final full = TimelapseRenderer.fromEvents(events, width: 64, height: 64, hiddenIds: const <int>{}, mode: TimelapseMode.full);
    final hidden = TimelapseRenderer.fromEvents(events, width: 64, height: 64, hiddenIds: const <int>{1}, mode: TimelapseMode.full);
    expect(short.videoDuration.inMilliseconds, closeTo(30000, 50));
    expect(full.videoDuration.inMilliseconds, closeTo(102000, 50));
    expect(hidden.videoDuration.inMilliseconds, closeTo(2000, 50), reason: 'hidden-layer work takes no time');
  });
}

/// Saves [doc] like the studio does and reopens it like the gallery does.
Future<DrawingDocument> saveAndReopen(DrawingDocument doc) async {
  final merged = (await doc.compositePng(transparent: true))!;
  final ora = await readOpenRaster(await writeOpenRaster(doc, merged: merged));
  final saved = await TimelapseCodec.decode(await TimelapseCodec.encode(doc));
  expect(ora.hasLayerIds, isTrue);
  return DrawingDocument()
    ..setStabilization(0)
    ..restore(
      width: ora.width,
      height: ora.height,
      layers: ora.layers,
      activeIndex: ora.activeIndex,
      nextLayerId: ora.nextLayerId!,
      nextLayerNumber: ora.nextLayerNumber!,
      timelapseStartWidth: saved.startWidth,
      timelapseStartHeight: saved.startHeight,
      events: saved.events,
    );
}

Future<ui.Image> solid(int w, int h, Color color) async {
  final recorder = ui.PictureRecorder();
  Canvas(recorder).drawRect(Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()), Paint()..color = color);
  return recorder.endRecording().toImageSync(w, h);
}

void timelapseSaveTests() {
  test('time-lapse survives save and reopen, and keeps recording after it', () async {
    final doc = DrawingDocument(width: 200, height: 100)..setStabilization(0);
    drawLine(doc, 10);
    drawLine(doc, 50);
    doc.undo();
    doc.redo();
    doc.undo();
    doc.addLayer();
    drawLine(doc, 80);
    doc.setHiddenInTimelapse(doc.activeIndex, true);
    // Light colours: isDark below only looks for the black strokes.
    doc.addImageLayer(await solid(20, 20, const Color(0xFFFFE000)), name: 'Ô vàng');
    doc.setLayerOpacity(doc.activeIndex, 0.9);
    doc.setLayerBlendMode(doc.activeIndex, BlendMode.multiply);
    doc.moveLayer(doc.activeIndex, 0);
    doc.addLayer();
    doc.deleteLayer(doc.activeIndex); // ids now have a gap
    doc.setColor(const Color(0xFFFFE000));
    await doc.fillAt(const Offset(5, 95));
    expect(doc.timelapseEvents.last, isA<FillEvent>());
    final eventsBefore = doc.timelapseEvents.length;

    final reopened = await saveAndReopen(doc);
    expect(reopened.timelapseEvents.length, eventsBefore);
    expect(reopened.layers.map((l) => l.id), doc.layers.map((l) => l.id));
    expect(reopened.timelapseHiddenLayerIds, doc.timelapseHiddenLayerIds);
    expect((reopened.timelapseStartWidth, reopened.timelapseStartHeight), (200, 100));

    final a = await lastFrame(TimelapseRenderer(doc, mode: TimelapseMode.full));
    final b = await lastFrame(TimelapseRenderer(reopened, mode: TimelapseMode.full));
    expect(b, a, reason: 'same video before and after reopening');

    // Keep drawing in the reopened artwork: new layer ids must not clash.
    reopened.addLayer();
    drawLine(reopened, 30);
    reopened.setHiddenInTimelapse(reopened.activeIndex, true);
    drawLine(reopened, 60);
    expect(reopened.layers.map((l) => l.id).toSet(), hasLength(reopened.layers.length));

    final again = await saveAndReopen(reopened);
    final px = await lastFrame(TimelapseRenderer(again, mode: TimelapseMode.short30s));
    expect(isDark(px, 200, 100, 10), isTrue, reason: 'first session stroke');
    expect(isDark(px, 200, 100, 50), isFalse, reason: 'undone stroke');
    expect(isDark(px, 200, 100, 30), isFalse, reason: 'new layer hidden from video');
    expect(isDark(px, 200, 100, 60), isFalse, reason: 'drawn on the hidden layer');
    final shown = await lastFrame(TimelapseRenderer.fromEvents(
      again.timelapseEvents,
      width: 200,
      height: 100,
      hiddenIds: const <int>{},
      mode: TimelapseMode.full,
    ));
    expect(isDark(shown, 200, 100, 60), isTrue, reason: 'second session stroke replayed');
    expect(isDark(shown, 200, 100, 80), isTrue, reason: 'first session hidden stroke replayed');
  });

  test('imported file starts the time-lapse from its layers and size', () async {
    final doc = DrawingDocument(width: 64, height: 64);
    doc.loadLayers(120, 40, <LoadedLayer>[LoadedLayer(name: 'Nền', image: await solid(120, 40, const Color(0xFF000000)))]);
    final reopened = await saveAndReopen(doc);
    expect(reopened.size, const Size(120, 40));
    final r = TimelapseRenderer(reopened, mode: TimelapseMode.full);
    expect((r.outWidth, r.outHeight), (120, 40));
    final px = await lastFrame(r);
    expect(isDark(px, 120, 60, 20), isTrue);
  });

  test('a cut-off time-lapse file is refused, not half read', () async {
    final doc = DrawingDocument(width: 50, height: 50)..setStabilization(0);
    drawLine(doc, 20);
    final bytes = await TimelapseCodec.encode(doc);
    expect(() => TimelapseCodec.decode(Uint8List.sublistView(bytes, 0, bytes.length - 3)),
        throwsA(isA<TimelapseFormatException>()));
    expect(() => TimelapseCodec.decode(Uint8List.fromList(<int>[1, 2, 3, 4, 5])), throwsA(isA<TimelapseFormatException>()));
  });
}
