import 'package:flutter_test/flutter_test.dart';
import 'package:lifeos_app/features/dashboard/application/data_freshness.dart';

void main() {
  final now = DateTime(2026, 12, 3, 17, 45);

  test('同一天的快照只显示时分', () {
    final text = offlineNoticeText(
      failure: '连不上服务器，请检查地址或网络',
      syncedAt: DateTime(2026, 12, 3, 14, 11),
      now: now,
    );
    expect(text, '连不上服务器，请检查地址或网络 · 下面是 14:11 的快照');
  });

  test('跨天的快照带上日期', () {
    final text = offlineNoticeText(
      failure: '连接超时',
      syncedAt: DateTime(2026, 12, 2, 8, 5),
      now: now,
    );
    expect(text, '连接超时 · 下面是 12月2日 08:05 的快照');
  });

  test('没有同步时间时退回本地缓存说法', () {
    final text = offlineNoticeText(failure: '连不上服务器', syncedAt: null);
    expect(text, '连不上服务器 · 下面是本地缓存');
  });

  test('没有失败原因时用默认前缀', () {
    final text = offlineNoticeText(failure: '  ', syncedAt: null);
    expect(text, '连不上服务器 · 下面是本地缓存');
  });
}
