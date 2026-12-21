import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mydraw/engine/stabilizer.dart';
import 'package:mydraw/l10n/l10n.dart';
import 'package:mydraw/screens/gallery_screen.dart';
import 'package:mydraw/services/app_settings.dart';
import 'package:mydraw/services/blob_store.dart';
import 'package:mydraw/services/openraster.dart';
import 'package:mydraw/services/project_store.dart';
import 'package:mydraw/state/document.dart';

import 'openraster_test.dart' show alphaAt, rgba, square;

Widget app(Widget home, {Locale locale = const Locale('vi')}) => MaterialApp(
      locale: locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: home,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tearDown(() => tr = lookupAppLocalizations(const Locale('vi')));

  test('store lists newest first, renames, duplicates and deletes', () async {
    final store = ProjectStore(MemoryBlobStore());
    expect(await store.list(), isEmpty);
    expect(await store.nextName(), 'Tác phẩm 1');

    final a = await store.create(name: 'Tác phẩm 1', width: 100, height: 80);
    await Future<void>.delayed(const Duration(milliseconds: 5));
    final b = await store.create(name: 'Phác thảo', width: 64, height: 64);
    expect((await store.list()).map((p) => p.id), <String>[b.id, a.id]);
    expect(await store.nextName(), 'Tác phẩm 2');
    expect(await store.readOra(a.id), isNull, reason: 'never drawn on');

    await store.save(a.copyWith(modified: DateTime.now().add(const Duration(seconds: 1)), layerCount: 3),
        ora: Uint8List.fromList(<int>[1, 2, 3]), thumbnail: Uint8List.fromList(<int>[4]));
    final listed = await store.list();
    expect(listed.first.id, a.id, reason: 'saving moves it to the top');
    expect(listed.first.layerCount, 3);

    await store.rename(listed.first, 'Mèo & chó');
    final copy = await store.duplicate((await store.list()).first);
    expect(copy.name, 'Mèo & chó (bản sao)');
    expect(await store.readOra(copy.id), <int>[1, 2, 3]);
    expect(await store.thumbnail(copy.id), <int>[4]);

    await store.delete(a.id);
    final names = (await store.list()).map((p) => p.name).toSet();
    expect(names, <String>{'Mèo & chó (bản sao)', 'Phác thảo'});
    expect(await store.readOra(a.id), isNull);
  });

  test('a saved artwork reopens with its layers, active layer and time-lapse flags', () async {
    final doc = DrawingDocument(width: 40, height: 30);
    doc.addImageLayer(await square(10, const Color(0xFFFF0000)), name: 'Đỏ');
    doc.addLayer();
    doc.setLayerBlendMode(2, BlendMode.multiply);
    doc.setLayerOpacity(2, 0.5);
    doc.setHiddenInTimelapse(1, true);
    doc.selectLayer(1);

    final before = doc.contentSignature;
    final merged = (await doc.compositePng(transparent: true))!;
    final thumb = (await doc.compositePng(maxEdge: 8))!;
    expect(doc.contentSignature, before, reason: 'saving changes nothing');
    final thumbImage = await decodeImageFile(thumb);
    expect((thumbImage.width, thumbImage.height), (8, 6));

    final bytes = await writeOpenRaster(doc, merged: merged, thumbnail: thumb);
    expect(mergedImageOf(bytes), merged);

    final ora = await readOpenRaster(bytes);
    final reopened = DrawingDocument();
    reopened.loadLayers(ora.width, ora.height, ora.layers, activeIndex: ora.activeIndex);
    expect(reopened.size, const Size(40, 30));
    expect(reopened.layers.map((l) => l.name), doc.layers.map((l) => l.name));
    expect(reopened.activeIndex, 1);
    expect(reopened.layers[2].blendMode, BlendMode.multiply);
    expect(reopened.layers[2].opacity, closeTo(0.5, 0.001));
    expect(reopened.isHiddenInTimelapse(reopened.layers[1]), isTrue);
    expect(reopened.isHiddenInTimelapse(reopened.layers[2]), isFalse);
    final px = await rgba(reopened.layers[1].image);
    expect(alphaAt(px, 40, 20, 15), 255, reason: 'red square centred');
    expect(alphaAt(px, 40, 2, 2), 0);
  });

  test('content signature follows edits, undo and new canvas size', () async {
    final doc = DrawingDocument(width: 20, height: 20);
    final s0 = doc.contentSignature;
    doc.addLayer();
    final s1 = doc.contentSignature;
    expect(s1, isNot(s0));
    doc.undo();
    expect(doc.contentSignature, isNot(s1));
    doc.newCanvas(width: 30, height: 10);
    expect(doc.size, const Size(30, 10));
    expect(doc.layers, hasLength(1));
  });

  test('layer PNGs are encoded once per picture', () async {
    final doc = DrawingDocument(width: 16, height: 16);
    final first = await doc.layerPng(0);
    expect(identical(await doc.layerPng(0), first), isTrue);
    doc.addImageLayer(await square(4, const Color(0xFF00FF00)));
    expect(identical(await doc.layerPng(1), first), isFalse);
  });

  testWidgets('gallery shows the empty state, then saved artworks', (tester) async {
    tester.view.physicalSize = const Size(2048, 1536);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final store = ProjectStore(MemoryBlobStore());
    await tester.pumpWidget(app(GalleryScreen(store: store)));
    await tester.pumpAndSettle();
    expect(find.text('Chưa có tác phẩm nào'), findsOneWidget);

    await store.create(name: 'Bầu trời', width: 2048, height: 1536);
    await tester.pumpWidget(app(GalleryScreen(key: UniqueKey(), store: store)));
    await tester.pumpAndSettle();
    expect(find.text('Bầu trời'), findsOneWidget);
    expect(find.textContaining('2048×1536 · 1 lớp'), findsOneWidget);
    expect(find.text('Brushloom · 1 tác phẩm'), findsOneWidget);

    // New artwork dialog offers sizes and refuses an invalid custom size.
    await tester.tap(find.text('Tác phẩm mới'));
    await tester.pumpAndSettle();
    expect(find.text('Tác phẩm 1'), findsOneWidget);
    await tester.tap(find.text('Tự chọn'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Rộng'), '9000');
    await tester.pump();
    final create = tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Tạo'));
    expect(create.onPressed, isNull);
  });

  testWidgets('the gallery speaks English, and new names follow the language', (tester) async {
    tester.view.physicalSize = const Size(2048, 1536);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    tr = lookupAppLocalizations(const Locale('en'));
    final store = ProjectStore(MemoryBlobStore());
    await store.create(name: 'Sky', width: 2048, height: 1536);
    await tester.pumpWidget(app(GalleryScreen(store: store), locale: const Locale('en')));
    await tester.pumpAndSettle();
    expect(find.text('Gallery'), findsOneWidget);
    expect(find.text('Brushloom · 1 artwork'), findsOneWidget);
    expect(find.textContaining('2048×1536 · 1 layer · Today'), findsOneWidget);
    expect(await store.nextName(), 'Artwork 1');
    expect(tr.copyOf('Sky'), 'Sky (copy)');
  });

  test('language and smoothing are remembered', () async {
    final blobs = MemoryBlobStore();
    final a = await AppSettings.load(blobs);
    expect(a.languageCode, isNull, reason: 'follows the device by default');
    a.setLanguage('en');
    a.setSmoothing(const SmoothingSettings(streamLine: 0.7, motionFiltering: 0.4));
    await Future<void>.delayed(const Duration(milliseconds: 700));
    final b = await AppSettings.load(blobs);
    expect(b.languageCode, 'en');
    expect(b.smoothing, const SmoothingSettings(streamLine: 0.7, motionFiltering: 0.4));
    expect(await ProjectStore(blobs).list(), isEmpty, reason: 'settings are not an artwork');
  });

  test('both languages have every string', () {
    final en = lookupAppLocalizations(const Locale('en'));
    final vi = lookupAppLocalizations(const Locale('vi'));
    expect(en.galleryTitle, 'Gallery');
    expect(vi.galleryTitle, 'Thư viện');
    expect(en.cardDetails(10, 20, 3, 'x'), '10×20 · 3 layers · x');
    expect(vi.timelapseInfo(1, 2, 2, '0:02'), '1 nét · video 2×2, 30 fps, dài 0:02');
  });
}
