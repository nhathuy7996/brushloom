import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mydraw/l10n/l10n.dart';
import 'package:mydraw/screens/studio_screen.dart';
import 'package:mydraw/services/app_settings.dart';
import 'package:mydraw/services/blob_store.dart';
import 'package:mydraw/services/project_store.dart';

void main() {
  testWidgets('with many layers the layer buttons stay on screen and work', (tester) async {
    tester.view.physicalSize = const Size(2360, 1640); // iPad Air landscape
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    tr = lookupAppLocalizations(const Locale('en'));
    final store = ProjectStore(MemoryBlobStore());
    final info = await store.create(name: 'Many', width: 800, height: 600);
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('en'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: StudioScreen(store: store, settings: AppSettings.memory(), project: info),
    ));
    await tester.pump();
    await tester.tap(find.byTooltip('Layers'));
    await tester.pump();
    for (var i = 0; i < 30; i++) {
      await tester.tap(find.byTooltip('Add layer'));
      await tester.pump();
    }
    expect(tester.takeException(), isNull, reason: 'no overflow');

    final delete = find.text('Delete layer');
    expect(delete, findsOneWidget);
    final screen = tester.view.physicalSize / tester.view.devicePixelRatio;
    final box = tester.getRect(delete);
    expect(box.bottom, lessThan(screen.height), reason: 'on screen');

    final before = find.byType(ReorderableDragStartListener).evaluate().length;
    await tester.tap(delete);
    await tester.pump();
    expect(find.textContaining('Layer 31'), findsNothing, reason: 'the newest layer was deleted');
    expect(before, greaterThan(0));

    // Leave without the autosave timer pending.
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
    tr = lookupAppLocalizations(const Locale('vi'));
  });
}
