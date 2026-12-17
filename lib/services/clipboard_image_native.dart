import 'dart:io';

import 'package:flutter/services.dart';

const MethodChannel _channel = MethodChannel('brushloom/native');

/// UIPasteboard via ios/Runner/AppDelegate.swift (iOS shows "Allow Paste").
Future<Uint8List?> readClipboardImage() async {
  if (!Platform.isIOS) return null;
  return _channel.invokeMethod<Uint8List>('pasteImage');
}

Stream<Uint8List> get keyboardPastedImages => const Stream<Uint8List>.empty();
