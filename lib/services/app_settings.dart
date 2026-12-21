import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../engine/stabilizer.dart';
import '../timelapse/timelapse_style.dart';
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

  /// Time-lapse export preferences (the same handle on every video).
  String _watermarkText = '';
  String get watermarkText => _watermarkText;
  WatermarkCorner _watermarkCorner = WatermarkCorner.bottomRight;
  WatermarkCorner get watermarkCorner => _watermarkCorner;
  double _watermarkOpacity = 0.85;
  double get watermarkOpacity => _watermarkOpacity;
  TimelapseFormat _timelapseFormat = TimelapseFormat.original;
  TimelapseFormat get timelapseFormat => _timelapseFormat;
  bool _followCamera = false;
  bool get followCamera => _followCamera;

  void setWatermark({String? text, WatermarkCorner? corner, double? opacity}) {
    _watermarkText = text ?? _watermarkText;
    _watermarkCorner = corner ?? _watermarkCorner;
    _watermarkOpacity = (opacity ?? _watermarkOpacity).clamp(0.1, 1.0);
    _changed();
  }

  void setTimelapseFormat(TimelapseFormat format, {bool? followCamera}) {
    _timelapseFormat = format;
    _followCamera = followCamera ?? _followCamera;
    _changed();
  }

  void setFollowCamera(bool on) {
    _followCamera = on;
    _changed();
  }

  /// The assistant (auto flats, line cleanup, palette ideas) is off until
  /// the user turns it on.
  bool _assistEnabled = false;
  bool get assistEnabled => _assistEnabled;

  void setAssistEnabled(bool on) {
    if (on == _assistEnabled) return;
    _assistEnabled = on;
    _changed();
  }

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
    if (_blobs == null) return;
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
        'watermark': <String, Object?>{
          'text': _watermarkText,
          'corner': _watermarkCorner.name,
          'opacity': _watermarkOpacity,
        },
        'timelapse': <String, Object?>{'format': _timelapseFormat.name, 'follow': _followCamera},
        'assist': _assistEnabled,
      };

  void _fromJson(Object? json) {
    if (json is! Map) return;
    final lang = json['language'];
    _languageCode = lang == 'en' || lang == 'vi' ? lang as String : null;
    final smoothing = SmoothingSettings.fromJson(json['smoothing']);
    if (smoothing != null) _smoothing = smoothing;
    T? byName<T extends Enum>(List<T> values, Object? name) {
      for (final v in values) {
        if (v.name == name) return v;
      }
      return null;
    }

    final wm = json['watermark'];
    if (wm is Map) {
      if (wm['text'] is String) _watermarkText = wm['text'] as String;
      _watermarkCorner = byName(WatermarkCorner.values, wm['corner']) ?? _watermarkCorner;
      if (wm['opacity'] is num) _watermarkOpacity = (wm['opacity'] as num).toDouble().clamp(0.1, 1.0);
    }
    if (json['assist'] is bool) _assistEnabled = json['assist'] as bool;
    final tl = json['timelapse'];
    if (tl is Map) {
      _timelapseFormat = byName(TimelapseFormat.values, tl['format']) ?? _timelapseFormat;
      if (tl['follow'] is bool) _followCamera = tl['follow'] as bool;
    }
  }

  @override
  void dispose() {
    _saveTimer?.cancel();
    super.dispose();
  }
}
