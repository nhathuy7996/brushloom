import 'dart:typed_data';

import 'blob_store_stub.dart'
    if (dart.library.js_interop) 'blob_store_web.dart'
    if (dart.library.io) 'blob_store_native.dart' as impl;

/// Flat key → bytes storage that survives restarts: files in the app's
/// Documents folder on iPad, IndexedDB in the browser.
abstract class BlobStore {
  static Future<BlobStore> open() => impl.openBlobStore();

  Future<List<String>> keys();
  Future<Uint8List?> read(String key);

  /// Replaces [key] as a whole: a crash mid-write keeps the old bytes.
  Future<void> write(String key, Uint8List bytes);
  Future<void> delete(String key);
}

/// Kept only in memory (tests, platforms without storage).
class MemoryBlobStore implements BlobStore {
  final Map<String, Uint8List> _data = <String, Uint8List>{};

  @override
  Future<List<String>> keys() async => _data.keys.toList();
  @override
  Future<Uint8List?> read(String key) async => _data[key];
  @override
  Future<void> write(String key, Uint8List bytes) async => _data[key] = bytes;
  @override
  Future<void> delete(String key) async => _data.remove(key);
}
