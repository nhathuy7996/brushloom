import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'screens/gallery_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  runApp(const MyDrawApp());
}

class MyDrawApp extends StatelessWidget {
  const MyDrawApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Brushloom',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        colorSchemeSeed: Colors.lightBlue,
        useMaterial3: true,
      ),
      home: const GalleryScreen(),
    );
  }
}
