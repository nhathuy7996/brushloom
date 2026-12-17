import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import 'blob_store.dart';

const String _dbName = 'brushloom';
const String _storeName = 'blobs';

Future<BlobStore> openBlobStore() async {
  try {
    final req = web.window.indexedDB.open(_dbName, 1);
    req.onupgradeneeded = ((web.Event _) {
      final db = req.result as web.IDBDatabase;
      if (!db.objectStoreNames.contains(_storeName)) db.createObjectStore(_storeName);
    }).toJS;
    final db = await _done(req) as web.IDBDatabase;
    return _IdbBlobStore(db);
  } catch (_) {
    // Private browsing or storage turned off: keep projects for this visit.
    return MemoryBlobStore();
  }
}

Future<JSAny?> _done(web.IDBRequest req) {
  final c = Completer<JSAny?>();
  req.onsuccess = ((web.Event _) => c.complete(req.result)).toJS;
  req.onerror = ((web.Event _) => c.completeError(StateError(req.error?.message ?? 'IndexedDB error'))).toJS;
  return c.future;
}

Future<void> _committed(web.IDBTransaction tx) {
  final c = Completer<void>();
  tx.oncomplete = ((web.Event _) => c.complete()).toJS;
  tx.onerror = ((web.Event _) => c.completeError(StateError(tx.error?.message ?? 'IndexedDB error'))).toJS;
  tx.onabort = ((web.Event _) {
    if (!c.isCompleted) c.completeError(StateError(tx.error?.message ?? 'IndexedDB aborted'));
  }).toJS;
  return c.future;
}

class _IdbBlobStore implements BlobStore {
  _IdbBlobStore(this.db);

  final web.IDBDatabase db;

  web.IDBObjectStore _store(String mode) => db.transaction(_storeName.toJS, mode).objectStore(_storeName);

  @override
  Future<List<String>> keys() async {
    final result = await _done(_store('readonly').getAllKeys());
    return (result as JSArray<JSString>).toDart.map((k) => k.toDart).toList();
  }

  @override
  Future<Uint8List?> read(String key) async {
    final result = await _done(_store('readonly').get(key.toJS));
    return result == null ? null : (result as JSUint8Array).toDart;
  }

  @override
  Future<void> write(String key, Uint8List bytes) async {
    final tx = db.transaction(_storeName.toJS, 'readwrite');
    tx.objectStore(_storeName).put(bytes.toJS, key.toJS);
    await _committed(tx);
  }

  @override
  Future<void> delete(String key) async {
    final tx = db.transaction(_storeName.toJS, 'readwrite');
    tx.objectStore(_storeName).delete(key.toJS);
    await _committed(tx);
  }
}
