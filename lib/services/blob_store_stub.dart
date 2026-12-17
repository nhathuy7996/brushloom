import 'blob_store.dart';

Future<BlobStore> openBlobStore() async => MemoryBlobStore();
