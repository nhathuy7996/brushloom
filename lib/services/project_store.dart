import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'blob_store.dart';
import '../l10n/l10n.dart';

/// What the gallery shows about one artwork. The pictures themselves live in
/// `<id>.ora` (all layers, OpenRaster), `<id>.png` (thumbnail) and
/// `<id>.tl` (the time-lapse, see TimelapseCodec).
class ProjectInfo {
  const ProjectInfo({
    required this.id,
    required this.name,
    required this.width,
    required this.height,
    required this.created,
    required this.modified,
    this.layerCount = 1,
  });

  final String id;
  final String name;
  final int width;
  final int height;
  final DateTime created;
  final DateTime modified;
  final int layerCount;

  ProjectInfo copyWith({String? name, int? width, int? height, DateTime? modified, int? layerCount}) => ProjectInfo(
        id: id,
        name: name ?? this.name,
        width: width ?? this.width,
        height: height ?? this.height,
        created: created,
        modified: modified ?? this.modified,
        layerCount: layerCount ?? this.layerCount,
      );

  Map<String, Object> toJson() => <String, Object>{
        'id': id,
        'name': name,
        'width': width,
        'height': height,
        'created': created.toUtc().toIso8601String(),
        'modified': modified.toUtc().toIso8601String(),
        'layers': layerCount,
      };

  static ProjectInfo? fromJson(Object? json) {
    if (json is! Map) return null;
    final id = json['id'];
    final w = json['width'];
    final h = json['height'];
    if (id is! String || w is! int || h is! int) return null;
    DateTime time(Object? v) => (v is String ? DateTime.tryParse(v)?.toLocal() : null) ?? DateTime.now();
    return ProjectInfo(
      id: id,
      name: json['name'] is String ? json['name'] as String : tr.untitled,
      width: w,
      height: h,
      created: time(json['created']),
      modified: time(json['modified']),
      layerCount: json['layers'] is int ? json['layers'] as int : 1,
    );
  }
}

class ProjectStore {
  ProjectStore(this._blobs);

  static Future<ProjectStore> open() async => ProjectStore(await BlobStore.open());

  final BlobStore _blobs;

  /// The underlying storage (the AI screen keeps its session there).
  BlobStore get blobs => _blobs;
  final math.Random _random = math.Random();

  static String _meta(String id) => '$id.json';
  static String _ora(String id) => '$id.ora';
  static String _thumb(String id) => '$id.png';
  static String _timelapse(String id) => '$id.tl';

  /// Newest first.
  Future<List<ProjectInfo>> list() async {
    final out = <ProjectInfo>[];
    for (final key in await _blobs.keys()) {
      if (!key.endsWith('.json')) continue;
      final bytes = await _blobs.read(key);
      if (bytes == null) continue;
      try {
        final info = ProjectInfo.fromJson(jsonDecode(utf8.decode(bytes)));
        if (info != null) out.add(info);
      } catch (_) {
        // A damaged entry should not hide every other artwork.
      }
    }
    out.sort((a, b) => b.modified.compareTo(a.modified));
    return out;
  }

  Future<Uint8List?> thumbnail(String id) => _blobs.read(_thumb(id));

  /// The layered file, or null for an artwork that was never drawn on.
  Future<Uint8List?> readOra(String id) => _blobs.read(_ora(id));

  /// The saved time-lapse, or null (older saves, imported files).
  Future<Uint8List?> readTimelapse(String id) => _blobs.read(_timelapse(id));

  String _newId() =>
      '${DateTime.now().millisecondsSinceEpoch.toRadixString(36)}${_random.nextInt(1 << 30).toRadixString(36)}';

  /// "Artwork N" (in the current language) with the first N not used yet.
  Future<String> nextName() async {
    final names = (await list()).map((p) => p.name).toSet();
    var n = 1;
    while (names.contains(tr.artworkNumber(n))) {
      n++;
    }
    return tr.artworkNumber(n);
  }

  Future<ProjectInfo> create({required String name, required int width, required int height}) async {
    final now = DateTime.now();
    final info = ProjectInfo(id: _newId(), name: name, width: width, height: height, created: now, modified: now);
    await _writeMeta(info);
    return info;
  }

  /// Pictures first, the gallery entry last: an interrupted save keeps the
  /// previous entry pointing at whole files.
  Future<void> save(ProjectInfo info,
      {required Uint8List ora, required Uint8List thumbnail, Uint8List? timelapse}) async {
    await _blobs.write(_ora(info.id), ora);
    if (timelapse != null) await _blobs.write(_timelapse(info.id), timelapse);
    await _blobs.write(_thumb(info.id), thumbnail);
    await _writeMeta(info);
  }

  Future<ProjectInfo> rename(ProjectInfo info, String name) async {
    final renamed = info.copyWith(name: name);
    await _writeMeta(renamed);
    return renamed;
  }

  Future<ProjectInfo> duplicate(ProjectInfo info) async {
    final now = DateTime.now();
    final copy = ProjectInfo(
      id: _newId(),
      name: tr.copyOf(info.name),
      width: info.width,
      height: info.height,
      created: now,
      modified: now,
      layerCount: info.layerCount,
    );
    final ora = await readOra(info.id);
    final thumb = await thumbnail(info.id);
    final timelapse = await readTimelapse(info.id);
    if (timelapse != null) await _blobs.write(_timelapse(copy.id), timelapse);
    if (ora != null) await _blobs.write(_ora(copy.id), ora);
    if (thumb != null) await _blobs.write(_thumb(copy.id), thumb);
    await _writeMeta(copy);
    return copy;
  }

  Future<void> delete(String id) async {
    await _blobs.delete(_meta(id));
    await _blobs.delete(_ora(id));
    await _blobs.delete(_thumb(id));
    await _blobs.delete(_timelapse(id));
  }

  Future<void> _writeMeta(ProjectInfo info) =>
      _blobs.write(_meta(info.id), Uint8List.fromList(utf8.encode(jsonEncode(info.toJson()))));
}
