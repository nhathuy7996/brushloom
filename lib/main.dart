import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'l10n/l10n.dart';
import 'screens/gallery_screen.dart';
import 'services/app_settings.dart';
import 'services/blob_store.dart';
import 'services/project_store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  final blobs = await BlobStore.open();
  final settings = await AppSettings.load(blobs);
  runApp(MyDrawApp(store: ProjectStore(blobs), settings: settings));
}

class MyDrawApp extends StatelessWidget {
  const MyDrawApp({super.key, required this.store, required this.settings});

  final ProjectStore store;
  final AppSettings settings;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) => MaterialApp(
        title: 'Brushloom',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          brightness: Brightness.dark,
          colorSchemeSeed: Colors.lightBlue,
          useMaterial3: true,
        ),
        // null follows the device; other languages fall back to English.
        locale: settings.locale,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        builder: (context, child) {
          tr = AppLocalizations.of(context);
          return child!;
        },
        home: GalleryScreen(store: store, settings: settings),
      ),
    );
  }
}
