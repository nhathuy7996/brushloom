import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mydraw/models/stroke.dart';
import 'package:mydraw/state/document.dart';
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
