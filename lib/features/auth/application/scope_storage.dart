import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../dashboard/application/day_override.dart';
import '../../dashboard/application/day_status.dart';
import '../../sources/data/phone_health_repository.dart';

class AccountLocalDataClearFailure implements Exception {
  const AccountLocalDataClearFailure(this.message);

  final String message;

  @override
  String toString() => message;
}

/// 退出登录或切换账号时，把这个作用域留在本机的业务数据一并清掉。
///
/// 只删健康/状态/手动修正这类私有数据；外观（主题、背景）属于设备偏好，
/// 换了账号仍然沿用，避免退出登录把壁纸也一起还原。
Future<void> clearAccountLocalData(String scope) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    final prefix = PhoneHealthRepository.syncPrefixFor(scope);
    final legacyPrefix = PhoneHealthRepository.legacySyncPrefixFor(scope);
    final keys = <String>{
      DayStatusController.storageKey(scope),
      DayOverrideController.storageKey(scope),
      ...prefs.getKeys().where(
        (key) => key.startsWith(prefix) || key.startsWith(legacyPrefix),
      ),
    };
    for (final key in keys) {
      await prefs.remove(key);
    }
    final leftovers = keys.where((key) => prefs.get(key) != null).toList();
    if (leftovers.isNotEmpty) {
      throw const AccountLocalDataClearFailure('本机账号数据没能完全删除，请重启 App 后再试');
    }
  } on AccountLocalDataClearFailure {
    rethrow;
  } catch (error) {
    debugPrint('[scope_storage] 清理 $scope 失败: $error');
    throw const AccountLocalDataClearFailure('本机账号数据清理失败，请重启 App 后再试');
  }
}
