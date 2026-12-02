import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/foundation.dart';

/// 首次启动标记。用 SharedPreferences 而不是安全存储：
/// 它随卸载清除，才符合“首次安装”的语义。
class FirstRunStore {
  static const _welcomeKey = 'lifeos.welcome_done_v1';

  Future<bool> isWelcomeDone() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(_welcomeKey) ?? false;
    } catch (error) {
      debugPrint('[first_run] 读取欢迎页状态失败: $error');
      return false;
    }
  }

  Future<void> markWelcomeDone() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_welcomeKey, true);
    } catch (error) {
      // The in-memory flag still keeps this session moving to pairing.
      debugPrint('[first_run] 保存欢迎页状态失败: $error');
    }
  }
}

final firstRunStoreProvider = Provider<FirstRunStore>((ref) {
  return FirstRunStore();
});

/// main 启动时读取一次，避免路由先闪到欢迎页再跳走。
final welcomeDoneInitialProvider = Provider<bool>((ref) => false);
