import 'package:intl/intl.dart';

final DateFormat _dayMonthYear = DateFormat('d MMM yyyy');
final DateFormat _dayMonthYearTime = DateFormat('d MMM yyyy, HH:mm');

String formatDate(DateTime? value) {
  if (value == null) return 'Not set';
  return _dayMonthYear.format(value.toLocal());
}

String formatDateTime(DateTime? value) {
  if (value == null) return 'Not set';
  return _dayMonthYearTime.format(value.toLocal());
}

/// A compact relative stamp for list rows ("Today", "Yesterday", "3 days ago").
String formatRelativeDate(DateTime? value) {
  if (value == null) return 'Not set';
  final local = value.toLocal();
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(local.year, local.month, local.day);
  final difference = today.difference(day).inDays;
  if (difference <= 0) return 'Today';
  if (difference == 1) return 'Yesterday';
  if (difference < 7) return '$difference days ago';
  return _dayMonthYear.format(local);
}

String formatBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) {
    return '${(bytes / 1024).toStringAsFixed(1)} KB';
  }
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}

String formatPageCount(int pages) => pages == 1 ? '1 page' : '$pages pages';

/// Escapes `%` and `_` so a user-typed query cannot act as a SQL LIKE
/// wildcard when it is passed to `LIKE ? ESCAPE '\'`.
String escapeLikePattern(String value) {
  return value
      .replaceAll('\\', '\\\\')
      .replaceAll('%', '\\%')
      .replaceAll('_', '\\_');
}
