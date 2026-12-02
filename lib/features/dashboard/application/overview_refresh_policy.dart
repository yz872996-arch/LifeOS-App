/// 回前台时只有正在看“今天”才自动刷新历史无关页面。
bool shouldRefreshOverviewOnResume({
  required DateTime now,
  required DateTime lastObservedDay,
  required DateTime? selectedDay,
  required DateTime? lastRefreshAt,
  Duration minInterval = const Duration(seconds: 60),
}) {
  if (selectedDay != null) return false;
  if (!_sameDay(now, lastObservedDay)) return true;
  if (lastRefreshAt == null) return true;
  return now.difference(lastRefreshAt) >= minInterval;
}

bool _sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;
