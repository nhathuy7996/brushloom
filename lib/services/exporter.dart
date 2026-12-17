import 'dart:typed_data';
import 'dart:ui';

import 'package:share_plus/share_plus.dart';

/// `brushloom_20261217_203015.<ext>`
String timestampedName(String extension) {
  final now = DateTime.now();
  String two(int v) => v.toString().padLeft(2, '0');
  return 'brushloom_${now.year}${two(now.month)}${two(now.day)}_'
      '${two(now.hour)}${two(now.minute)}${two(now.second)}.$extension';
}

/// Saves / shares a file.
///
/// * iPad app: opens the share sheet ("Lưu hình ảnh"/"Lưu video" saves to Photos).
/// * Web: uses the browser's share sheet when it can (HTTPS only); otherwise
///   it downloads the file (Safari on iPad saves it to the Files app).
Future<void> shareFile(
  Uint8List bytes, {
  required String mimeType,
  required String extension,
  required Rect origin,
  String? fileName,
}) async {
  final safe = fileName?.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_').trim();
  final name = safe == null || safe.isEmpty ? timestampedName(extension) : '$safe.$extension';
  await SharePlus.instance.share(
    ShareParams(
      files: <XFile>[XFile.fromData(bytes, mimeType: mimeType, name: name)],
      fileNameOverrides: <String>[name],
      sharePositionOrigin: origin, // required on iPad for the popover
      downloadFallbackEnabled: true,
    ),
  );
}

Future<void> sharePng(Uint8List bytes, {required Rect origin}) =>
    shareFile(bytes, mimeType: 'image/png', extension: 'png', origin: origin);
