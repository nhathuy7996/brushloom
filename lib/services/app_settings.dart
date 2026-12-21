import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../engine/stabilizer.dart';
import 'blob_store.dart';

/// App-wide preferences, saved next to the artworks (key [_key], which is
/// not a project file).
class AppSettings extends ChangeNotifier {
  AppSettings._(this._blobs);

  /// Kept in memory only (tests).
  AppSettings.memory() : _blobs = null;

  static const String _key = 'app.settings';

  static Future<AppSettings> load(BlobStore blobs) async {
    final s = AppSettings._(blobs);
    try {
      final bytes = await blobs.read(_key);
      if (bytes != null) s._fromJson(jsonDecode(utf8.decode(bytes)));
    } catch (_) {
      // Damaged settings: start from the defaults.
    }
    return s;
  }

  final BlobStore? _blobs;
  Timer? _saveTimer;

  /// 'en', 'vi', or null to follow the device language.
  String? _languageCode;
  String? get languageCode => _languageCode;
  Locale? get locale => _languageCode == null ? null : Locale(_languageCode!);

  SmoothingSettings _smoothing = const SmoothingSettings();
  SmoothingSettings get smoothing => _smoothing;

  void setLanguage(String? code) {
    if (code == _languageCode) return;
    _languageCode = code;
    _changed();
  }

  void setSmoothing(SmoothingSettings s) {
    if (s == _smoothing) return;
    _smoothing = s;
    _changed();
  }

  void _changed() {
    notifyListeners();
    // Sliders send many changes: write once they settle.
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 600), _save);
  }

  Future<void> _save() async {
    final blobs = _blobs;
    if (blobs == null) return;
    try {
      await blobs.write(_key, Uint8List.fromList(utf8.encode(jsonEncode(_toJson()))));
    } catch (e) {
      debugPrint('settings not saved: $e');
    }
  }

  Map<String, Object?> _toJson() => <String, Object?>{
        'language': _languageCode,
        'smoothing': _smoothing.toJson(),
      };

  void _fromJson(Object? json) {
    if (json is! Map) return;
    final lang = json['language'];
    _languageCode = lang == 'en' || lang == 'vi' ? lang as String : null;
    final smoothing = SmoothingSettings.fromJson(json['smoothing']);
    if (smoothing != null) _smoothing = smoothing;
  }

  @override
  void dispose() {
    _saveTimer?.cancel();
    super.dispose();
  }
}
