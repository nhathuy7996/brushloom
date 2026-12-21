import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../services/blob_store.dart';

/// Client of the Brushloom AI backend (server/ in this repo).
class AiApi {
  AiApi(this._blobs, {http.Client? client, this.base = defaultBase}) : _http = client ?? http.Client();

  static const String defaultBase = 'https://brushloom.gamedevtoi.top';
  static const String _key = 'ai.session';

  final BlobStore? _blobs;
  final http.Client _http;
  final String base;
  String? _token;

  bool get signedIn => _token != null;

  Future<void> load() async {
    final b = await _blobs?.read(_key);
    _token = b == null || b.isEmpty ? null : utf8.decode(b);
  }

  Future<void> _save(String? token) async {
    _token = token;
    if (token == null) {
      await _blobs?.delete(_key);
    } else {
      await _blobs?.write(_key, Uint8List.fromList(utf8.encode(token)));
    }
  }

  Map<String, String> get _auth => <String, String>{if (_token != null) 'Authorization': 'Bearer $_token'};

  Future<Map<String, dynamic>> _json(http.BaseResponse r, List<int> body) async {
    final text = utf8.decode(body, allowMalformed: true);
    Map<String, dynamic> j;
    try {
      j = jsonDecode(text) as Map<String, dynamic>;
    } catch (_) {
      j = <String, dynamic>{'detail': text};
    }
    if (r.statusCode >= 400) {
      if (r.statusCode == 401) await _save(null);
      throw AiError(r.statusCode, '${j['detail'] ?? 'HTTP ${r.statusCode}'}');
    }
    return j;
  }

  Future<Map<String, dynamic>> _get(String path) async {
    final r = await _http.get(Uri.parse('$base$path'), headers: _auth);
    return _json(r, r.bodyBytes);
  }

  Future<Map<String, dynamic>> _send(String method, String path, [Object? body]) async {
    final req = http.Request(method, Uri.parse('$base$path'))..headers.addAll(_auth);
    if (body != null) {
      req.headers['Content-Type'] = 'application/json';
      req.body = jsonEncode(body);
    }
    final r = await http.Response.fromStream(await _http.send(req));
    return _json(r, r.bodyBytes);
  }

  Future<AiUser> signInWithApple(String identityToken) async {
    final j = await _send('POST', '/v1/auth/apple', <String, Object>{'identityToken': identityToken});
    await _save(j['token'] as String);
    return AiUser.fromJson(j['user'] as Map<String, dynamic>);
  }

  Future<void> signOut() => _save(null);

  Future<AiUser> me() async => AiUser.fromJson((await _get('/v1/me'))['user'] as Map<String, dynamic>);

  Future<void> deleteAccount() async {
    await _send('DELETE', '/v1/me');
    await _save(null);
  }

  /// Product id -> credits, as the server sells them.
  Future<Map<String, int>> products() async {
    final j = await _get('/v1/products');
    return <String, int>{
      for (final p in (j['products'] as List<dynamic>).cast<Map<String, dynamic>>()) p['id'] as String: p['credits'] as int,
    };
  }

  /// Sends a StoreKit 2 signed transaction; returns (credits added, user).
  Future<(int, AiUser)> redeem(String signedTransaction) async {
    final j = await _send('POST', '/v1/purchases', <String, Object>{'signedTransaction': signedTransaction});
    return (j['added'] as int, AiUser.fromJson(j['user'] as Map<String, dynamic>));
  }

  Future<(AiJob, AiUser)> createJob(Uint8List image, String fileName, List<String> views) async {
    final req = http.MultipartRequest('POST', Uri.parse('$base/v1/jobs'))
      ..headers.addAll(_auth)
      ..fields['views'] = views.join(',')
      ..files.add(http.MultipartFile.fromBytes('image', image, filename: fileName));
    final r = await http.Response.fromStream(await _http.send(req));
    final j = await _json(r, r.bodyBytes);
    return (AiJob.fromJson(j['job'] as Map<String, dynamic>), AiUser.fromJson(j['user'] as Map<String, dynamic>));
  }

  Future<List<AiJob>> jobs() async => <AiJob>[
        for (final j in ((await _get('/v1/jobs'))['jobs'] as List<dynamic>).cast<Map<String, dynamic>>()) AiJob.fromJson(j),
      ];

  Future<AiJob> job(String id) async => AiJob.fromJson((await _get('/v1/jobs/$id'))['job'] as Map<String, dynamic>);

  /// A result file (its path from [AiJob.files]).
  Future<Uint8List> file(String path) async {
    final r = await _http.get(Uri.parse('$base$path'), headers: _auth);
    if (r.statusCode >= 400) await _json(r, r.bodyBytes);
    return r.bodyBytes;
  }
}

class AiError implements Exception {
  AiError(this.status, this.message);
  final int status;
  final String message;

  @override
  String toString() => message;
}

class AiUser {
  AiUser(this.id, this.credits, this.appAccountToken);
  factory AiUser.fromJson(Map<String, dynamic> j) =>
      AiUser(j['id'] as int, j['credits'] as int, j['appAccountToken'] as String);
  final int id;
  final int credits;
  final String appAccountToken;
}

class AiJob {
  AiJob(this.id, this.status, this.views, this.error, this.created, this.files);

  factory AiJob.fromJson(Map<String, dynamic> j) => AiJob(
        j['id'] as String,
        j['status'] as String,
        (j['views'] as List<dynamic>).cast<String>(),
        j['error'] as String?,
        DateTime.fromMillisecondsSinceEpoch(((j['created'] as num) * 1000).round()),
        <String, Map<String, String>>{
          for (final e in ((j['files'] as Map<String, dynamic>?) ?? const <String, dynamic>{}).entries)
            e.key: (e.value as Map<String, dynamic>).cast<String, String>(),
        },
      );

  final String id;
  final String status;
  final List<String> views;
  final String? error;
  final DateTime created;

  /// view -> file name -> path on the server.
  final Map<String, Map<String, String>> files;

  bool get active => status == 'queued' || status == 'running';
}
