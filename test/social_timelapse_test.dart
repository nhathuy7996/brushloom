import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mydraw/l10n/l10n.dart';
import 'package:mydraw/models/stroke.dart';
import 'package:mydraw/services/app_settings.dart';
import 'package:mydraw/state/document.dart';
import 'package:mydraw/timelapse/follow_camera.dart';
import 'package:mydraw/timelapse/timelapse_renderer.dart';
import 'package:mydraw/timelapse/timelapse_screen.dart';
import 'package:mydraw/timelapse/timelapse_style.dart';

import 'timelapse_test.dart' show pixels;

/// A 1 s stroke from (x0, y) to (x1, y), sampled every 10 ms.
void timedLine(DrawingDocument doc, double x0, double x1, double y) {
  doc.beginStroke(StrokePoint(Offset(x0, y), 1), timeMs: 0);
  for (var i = 1; i <= 100; i++) {
    doc.extendStroke(StrokePoint(Offset(x0 + (x1 - x0) * i / 100, y), 1), timeMs: i * 10.0);
  }
  doc.endStroke();
}

DrawingDocument sketch() {
  final doc = DrawingDocument(width: 1600, height: 1000)..setStabilization(0);
  timedLine(doc, 100, 300, 120); // top left
  timedLine(doc, 120, 320, 160);
  timedLine(doc, 1200, 1500, 850); // bottom right
  return doc;
}

Future<List<TimelapseFrame>> collect(TimelapseRenderer r, {bool keepImages = false}) async {
  final out = <TimelapseFrame>[];
  await for (final f in r.frames()) {
    out.add(f);
    if (!keepImages) f.image?.dispose();
  }
  return out;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('output sizes', () {
    expect(outputSize(TimelapseFormat.portrait, 1600, 1000), (720, 1280));
    expect(outputSize(TimelapseFormat.square, 1600, 1000), (1080, 1080));
    expect(outputSize(TimelapseFormat.original, 2048, 1536), (1280, 960));
  });

  test('edit: split, speed, merge, trim', () {
    var e = TimelapseEdit();
    expect(e.isPlain, isTrue);
    e = e.splitAt(0.5)!.splitAt(0.25)!;
    expect(e.splits, <double>[0.25, 0.5]);
    e = e.withSpeed(1, 4);
    expect(e.speedAt(0.1), 1);
    expect(e.speedAt(0.3), 4);
    expect(e.speedAt(0.9), 1);
    expect(e.splitAt(0.251), isNull, reason: 'too close to a boundary');
    e = e.mergeWithNext(0);
    expect(e.splits, <double>[0.5]);
    expect(e.speeds, <double>[1, 1], reason: 'the merged segment keeps the first speed');
    final t = e.trimmed(0.6, 0.6);
    expect(t.trimEnd - t.trimStart, closeTo(TimelapseEdit.minGap, 1e-9));
  });

  test('trim and speed change the length exactly', () async {
    final doc = sketch();
    final plain = TimelapseRenderer(doc, mode: TimelapseMode.full);
    final hold = (TimelapseRenderer.endHoldMs / TimelapseRenderer.frameMs).ceil();
    final content = plain.frameCount - hold;
    expect(content, closeTo(90, 2), reason: '3 s of strokes at 30 fps');

    final half = TimelapseRenderer(doc, mode: TimelapseMode.full, edit: TimelapseEdit().trimmed(0.5, 1));
    expect(half.frameCount - hold, closeTo(content / 2, 2));

    final fast = TimelapseRenderer(doc, mode: TimelapseMode.full, edit: TimelapseEdit().withSpeed(0, 2));
    expect(fast.frameCount - hold, closeTo(content / 2, 2));

    final frames = await collect(fast);
    expect(frames.length, fast.frameCount, reason: 'the count matches what is generated');
    expect(frames.last.position, 1);
  });

  test('a trimmed end stops the picture there', () async {
    final doc = sketch();
    final r = TimelapseRenderer(doc, mode: TimelapseMode.full, edit: TimelapseEdit().trimmed(0, 0.5));
    ui.Image? last;
    await for (final f in r.frames()) {
      if (f.image != null) {
        last?.dispose();
        last = f.image;
      }
    }
    final px = await pixels(last!);
    final w = r.outWidth;
    bool dark(double x, double y) {
      final o = ((y * r.outHeight / 1000).round() * w + (x * w / 1600).round()) * 4;
      return px[o] < 128;
    }

    expect(dark(200, 120), isTrue, reason: 'first stroke is in');
    expect(dark(1350, 850), isFalse, reason: 'third stroke was trimmed away');
    last.dispose();
  });

  test('camera frames the work, keeps the output shape and pulls back at the end', () {
    const canvas = Rect.fromLTWH(0, 0, 1600, 1000);
    final cam = FollowCamera(canvas: canvas, aspect: 9 / 16);
    final all = FollowCamera.fitAll(canvas, 9 / 16);
    expect(all.width, 1600);
    expect(all.height, closeTo(1600 * 16 / 9, 1e-6));

    const work = Rect.fromLTWH(100, 100, 200, 60);
    final t = cam.target(work);
    expect(t.width / t.height, closeTo(9 / 16, 1e-6));
    expect(t.contains(work.topLeft) && t.contains(work.bottomRight), isTrue);
    expect(t.width, lessThan(all.width));
    expect(t.left, greaterThanOrEqualTo(0), reason: 'stays over the canvas horizontally');

    for (var i = 0; i < 90; i++) {
      cam.step(t, 1 / 30);
    }
    expect((cam.view.center - t.center).distance, lessThan(t.width * 0.02), reason: 'eased into place in 3 s');

    expect(cam.target(work, end: true), all);
    final off = FollowCamera(canvas: canvas, aspect: 9 / 16, enabled: false);
    expect(off.view, all);
  });

  test('portrait follow-cam video zooms into the strokes', () async {
    final doc = sketch();
    final r = TimelapseRenderer(doc, mode: TimelapseMode.full, format: TimelapseFormat.portrait, followCamera: true);
    expect((r.outWidth, r.outHeight), (720, 1280));
    final frames = await collect(r, keepImages: true);
    final mid = frames[45].image ?? frames.sublist(0, 45).lastWhere((f) => f.image != null).image!;
    expect((mid.width, mid.height), (720, 1280));
    // Zoomed in on the first strokes: much more ink and paper than the whole
    // canvas (which would be a thin band in a tall frame).
    final px = await pixels(mid);
    var white = 0;
    for (var o = 0; o < px.length; o += 4 * 37) {
      if (px[o] > 240 && px[o + 1] > 240) white++;
    }
    expect(white / (px.length / (4 * 37)), greaterThan(0.6), reason: 'paper fills most of the frame');
    for (final f in frames) {
      f.image?.dispose();
    }
  });

  test('a signature is stamped in the chosen corner', () async {
    final doc = sketch();
    final rec = ui.PictureRecorder();
    Canvas(rec).drawRect(const Rect.fromLTWH(0, 0, 40, 20), Paint()..color = const Color(0xFF000000));
    final pic = rec.endRecording();
    final sig = pic.toImageSync(40, 20);
    final r = TimelapseRenderer(doc,
        mode: TimelapseMode.short30s, watermark: Watermark(signature: sig, corner: WatermarkCorner.bottomLeft, opacity: 1));
    final frames = await collect(r, keepImages: true);
    final img = frames.first.image!;
    final px = await pixels(img);
    final w = img.width;
    final h = img.height;
    bool dark(int x, int y) => px[(y * w + x) * 4] < 100;
    final short = h < w ? h : w;
    expect(dark((short * 0.06).round(), h - (short * 0.06).round()), isTrue, reason: 'bottom left');
    expect(dark(w - (short * 0.06).round(), h - (short * 0.06).round()), isFalse);
    for (final f in frames) {
      f.image?.dispose();
    }
    sig.dispose();
  });

  testWidgets('editor: 9:16 turns on the follow-cam, trim and speed change the length', (tester) async {
    tester.view.physicalSize = const Size(2388, 1668);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    tr = lookupAppLocalizations(const Locale('en'));
    final doc = sketch();
    final settings = AppSettings.memory();
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('en'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: TimelapseScreen(doc: doc, settings: settings),
    ));
    expect(find.textContaining('1600×1000'), findsNothing); // capped at 1280
    expect(find.textContaining('1280×800'), findsOneWidget);

    await tester.tap(find.text('9:16'));
    await tester.pump();
    expect(settings.timelapseFormat, TimelapseFormat.portrait);
    expect(settings.followCamera, isTrue);
    expect(find.textContaining('720×1280'), findsOneWidget);

    await tester.tap(find.text('Full (0:05)'));
    await tester.pump();
    await tester.tap(find.text('4×'));
    await tester.pump();
    expect(find.text('Full (0:02)'), findsOneWidget, reason: '3 s of drawing at 4× plus the 2 s hold = 2.75 s');

    await tester.enterText(find.byType(TextField), '@me');
    expect(settings.watermarkText, '@me');
    tr = lookupAppLocalizations(const Locale('vi'));
  });
}
