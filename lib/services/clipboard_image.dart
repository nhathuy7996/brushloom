import 'dart:typed_data';

import 'clipboard_image_stub.dart'
    if (dart.library.js_interop) 'clipboard_image_web.dart'
    if (dart.library.io) 'clipboard_image_native.dart' as impl;

/// Encoded image (PNG/JPEG…) on the system clipboard, or null.
Future<Uint8List?> readClipboardImage() => impl.readClipboardImage();

/// Images pasted with the keyboard (⌘V). Only the web gets these as page
/// events; the app binds ⌘V itself and calls [readClipboardImage].
Stream<Uint8List> get keyboardPastedImages => impl.keyboardPastedImages;
