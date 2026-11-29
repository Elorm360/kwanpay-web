const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

/// "Today", "Yesterday", or a date like "27 Nov 2026", by the local day.
String dayLabel(DateTime when, {DateTime? now}) {
  final at = now ?? DateTime.now();
  final day = DateTime(when.year, when.month, when.day);
  final today = DateTime(at.year, at.month, at.day);
  final diff = today.difference(day).inDays;
  if (diff == 0) return 'Today';
  if (diff == 1) return 'Yesterday';
  return '${when.day} ${_months[when.month - 1]} ${when.year}';
}
