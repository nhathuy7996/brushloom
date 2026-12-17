import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

/// Async Clipboard API. Needs a secure context (HTTPS or localhost); on a LAN
/// http address the browser blocks it, but ⌘V still works through
/// [keyboardPastedImages].
Future<Uint8List?> readClipboardImage() async {
  try {
    final items = (await web.window.navigator.clipboard.read().toDart).toDart;
    for (final item in items) {
      for (final t in item.types.toDart) {
        final type = t.toDart;
        if (type.startsWith('image/')) {
          final blob = await item.getType(type).toDart;
          return (await blob.arrayBuffer().toDart).toDart.asUint8List();
        }
      }
    }
  } catch (_) {
    // Permission denied, insecure context or no image.
  }
  return null;
}

StreamController<Uint8List>? _pasted;

Stream<Uint8List> get keyboardPastedImages {
  if (_pasted == null) {
    final controller = _pasted = StreamController<Uint8List>.broadcast();
    web.document.addEventListener(
      'paste',
      ((web.ClipboardEvent e) {
        final files = e.clipboardData?.files;
        if (files == null) return;
        for (var i = 0; i < files.length; i++) {
          final f = files.item(i);
          if (f == null || !f.type.startsWith('image/')) continue;
          e.preventDefault();
          f.arrayBuffer().toDart.then((b) => controller.add(b.toDart.asUint8List()));
          return;
        }
      }).toJS,
    );
  }
  return _pasted!.stream;
}
