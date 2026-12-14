import 'package:intl/intl.dart';

/// Friendly timestamp used in lists: 今天 14:20 / 昨天 / 3 天前 / 6月2日.
String formatRelativeTime(DateTime utc) {
  final local = utc.toLocal();
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(local.year, local.month, local.day);
  final difference = today.difference(day).inDays;
  if (difference == 0) {
    return '今天 ${DateFormat('HH:mm').format(local)}';
  }
  if (difference == 1) {
    return '昨天 ${DateFormat('HH:mm').format(local)}';
  }
  if (difference > 1 && difference < 7) {
    return '$difference 天前';
  }
  if (local.year == now.year) {
    return DateFormat('M月d日').format(local);
  }
  return DateFormat('yyyy年M月d日').format(local);
}

String formatFullTime(DateTime utc) =>
    DateFormat('yyyy-MM-dd HH:mm').format(utc.toLocal());

String formatDate(DateTime utc) =>
    DateFormat('yyyy-MM-dd').format(utc.toLocal());

String formatFileStamp(DateTime time) =>
    DateFormat('yyyyMMdd-HHmm').format(time.toLocal());
