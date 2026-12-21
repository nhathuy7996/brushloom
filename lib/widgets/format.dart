import '../l10n/l10n.dart';

/// "Today 13:05", "Yesterday 09:12" or "21/12/2026".
String formatWhen(AppLocalizations l, DateTime t, {bool timeOnOlderDays = false}) {
  final now = DateTime.now();
  String two(int v) => v.toString().padLeft(2, '0');
  final time = '${two(t.hour)}:${two(t.minute)}';
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(t.year, t.month, t.day);
  if (day == today) return l.today(time);
  if (day == today.subtract(const Duration(days: 1))) return l.yesterday(time);
  final date = '${two(t.day)}/${two(t.month)}/${t.year}';
  return timeOnOlderDays ? '$date $time' : date;
}
