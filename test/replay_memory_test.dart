import 'package:flutter_test/flutter_test.dart';
import 'package:mydraw/state/document.dart';
import 'package:mydraw/timelapse/timelapse_events.dart';
import 'package:mydraw/timelapse/timelapse_renderer.dart';

import 'timelapse_test.dart' show drawLine, isDark, pixels;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a replay document frees images its history no longer holds', () async {
    final doc = DrawingDocument(width: 200, height: 100, recordTimelapse: false, freeDroppedImages: true)
      ..setStabilization(0);
    for (var i = 0; i < 120; i++) {
      drawLine(doc, 10 + (i % 80).toDouble());
    }
    // One layer: the current image plus one per undo step, never more.
    expect(doc.debugOwnedImageCount, lessThanOrEqualTo(DrawingDocument.maxHistory + 1));

    // Undo, then a new stroke clears redo: those images go too.
    for (var i = 0; i < 10; i++) {
      doc.undo();
    }
    drawLine(doc, 50);
    expect(doc.debugOwnedImageCount, lessThanOrEqualTo(DrawingDocument.maxHistory + 1));

    // Undo still works on what is kept.
    doc.undo();
    final img = doc.renderVideoFrame(outWidth: 200, outHeight: 100, hiddenIds: const <int>{});
    expect(isDark(await pixels(img), 200, 100, 10), isTrue);
    img.dispose();

    doc.dispose();
    expect(doc.debugOwnedImageCount, 0);
  });

  test('the 30-second replay of a long drawing ends with the right picture', () async {
    final doc = DrawingDocument(width: 200, height: 100)..setStabilization(0);
    for (var i = 0; i < 150; i++) {
      drawLine(doc, 10 + (i % 80).toDouble());
    }
    doc.undo();
    doc.redo();
    final renderer = TimelapseRenderer(doc, mode: TimelapseMode.short30s);
    var frames = 0;
    TimelapseFrame? lastWithImage;
    await for (final f in renderer.frames()) {
      frames++;
      if (f.image != null) {
        lastWithImage?.image?.dispose();
        lastWithImage = f;
      }
    }
    expect(frames, renderer.frameCount);
    final last = lastWithImage!.image!;
    expect(isDark(await pixels(last), last.width, last.width ~/ 2, (89 * last.height / 100).round()), isTrue);
    last.dispose();
    expect(doc.timelapseEvents.whereType<StrokeEvent>().length, 150);
  });
}
