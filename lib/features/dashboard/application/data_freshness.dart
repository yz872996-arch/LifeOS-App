import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 上一次成功从服务器取到概览的时刻。
///
/// 离线横幅用它回答一个很具体的问题：屏幕上这些数字，是几点钟的快照。
/// null 表示本次启动还没有成功连过服务器，只能笼统说"本地缓存"。
final lastSyncedAtProvider =
    NotifierProvider<LastSyncedAtController, DateTime?>(
      LastSyncedAtController.new,
    );

class LastSyncedAtController extends Notifier<DateTime?> {
  @override
  DateTime? build() {
    ref.keepAlive();
    return null;
  }

  void mark(DateTime at) => state = at;

  /// 冷启动先读磁盘缓存时用：只在还没拿到更新时间时才写入。
  void seed(DateTime? at) {
    if (at == null || state != null) return;
    state = at;
  }

  void reset() => state = null;
}

/// 离线横幅文案。失败原因 + 快照时刻，避免把"服务没跑"看成"数据算错了"。
String offlineNoticeText({
  required String? failure,
  required DateTime? syncedAt,
  DateTime? now,
}) {
  final current = now ?? DateTime.now();
  final base = (failure == null || failure.trim().isEmpty)
      ? '连不上服务器'
      : failure.trim();
  if (syncedAt == null) return '$base · 下面是本地缓存';

  final local = syncedAt.toLocal();
  final sameDay =
      local.year == current.year &&
      local.month == current.month &&
      local.day == current.day;
  final hh = local.hour.toString().padLeft(2, '0');
  final mm = local.minute.toString().padLeft(2, '0');
  final stamp = sameDay ? '$hh:$mm' : '${local.month}月${local.day}日 $hh:$mm';
  return '$base · 下面是 $stamp 的快照';
}
