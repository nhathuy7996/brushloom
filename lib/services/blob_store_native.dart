import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

import 'blob_store.dart';

Future<BlobStore> openBlobStore() async {
  final docs = await getApplicationDocumentsDirectory();
  final dir = Directory('${docs.path}${Platform.pathSeparator}Projects');
  await dir.create(recursive: true);
  return _FileBlobStore(dir);
}

/// One file per key. Writes go to a temp file that is then renamed over the
/// old one, so a save cut short never leaves a half-written project.
class _FileBlobStore implements BlobStore {
  _FileBlobStore(this.dir);

  final Directory dir;

  File _file(String key) => File('${dir.path}${Platform.pathSeparator}$key');

  @override
  Future<List<String>> keys() async => <String>[
        await for (final e in dir.list())
          if (e is File && !e.path.endsWith('.tmp')) e.uri.pathSegments.last,
      ];

  @override
  Future<Uint8List?> read(String key) async {
    final f = _file(key);
    return await f.exists() ? f.readAsBytes() : null;
  }

  @override
  Future<void> write(String key, Uint8List bytes) async {
    final tmp = File('${_file(key).path}.tmp');
    await tmp.writeAsBytes(bytes, flush: true);
    await tmp.rename(_file(key).path);
  }

  @override
  Future<void> delete(String key) async {
    final f = _file(key);
    if (await f.exists()) await f.delete();
  }
}
