import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../dashboard/application/day_override.dart';
import '../../dashboard/application/day_status.dart';
import '../../sources/data/phone_health_repository.dart';

/// 退出登录或切换账号时，把这个作用域留在本机的业务数据一并清掉。
///
/// 只删健康/状态/手动修正这类私有数据；外观（主题、背景）属于设备偏好，
/// 换了账号仍然沿用，避免退出登录把壁纸也一起还原。
Future<void> clearAccountLocalData(String scope) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(DayStatusController.storageKey(scope));
    await prefs.remove(DayOverrideController.storageKey(scope));
    final prefix = PhoneHealthRepository.syncPrefixFor(scope);
    final legacyPrefix = PhoneHealthRepository.legacySyncPrefixFor(scope);
    final keys = prefs
        .getKeys()
        .where(
          (key) =>
              key.startsWith(prefix) || key.startsWith(legacyPrefix),
        )
        .toList(growable: false);
    for (final key in keys) {
      await prefs.remove(key);
    }
  } catch (error) {
    // 本地清理失败不挡住退出登录；数据下一次登录仍会按作用域隔离。
    debugPrint('[scope_storage] 清理 $scope 失败: $error');
  }
}
