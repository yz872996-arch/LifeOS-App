import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/auth/token_store.dart';

/// 自定义状态：一个 Emoji + 一句短语，按账号作用域保存在本机。
class DayStatus {
  const DayStatus({required this.emoji, required this.text});

  final String emoji;
  final String text;

  Map<String, dynamic> toJson() => {'emoji': emoji, 'text': text};

  static DayStatus? tryParse(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final emoji = (decoded['emoji'] ?? '').toString();
      final text = (decoded['text'] ?? '').toString();
      if (emoji.isEmpty || text.isEmpty) return null;
      return DayStatus(emoji: emoji, text: text);
    } catch (_) {
      return null;
    }
  }

  @override
  bool operator ==(Object other) =>
      other is DayStatus && other.emoji == emoji && other.text == text;

  @override
  int get hashCode => Object.hash(emoji, text);
}

const dayStatusPresets = <DayStatus>[
  DayStatus(emoji: '💪', text: '状态不错'),
  DayStatus(emoji: '🔥', text: '元气满满'),
  DayStatus(emoji: '🧘', text: '放松一下'),
  DayStatus(emoji: '😴', text: '有点困'),
  DayStatus(emoji: '💧', text: '记得喝水'),
  DayStatus(emoji: '🍱', text: '按时吃饭'),
  DayStatus(emoji: '🚶', text: '出去走走'),
  DayStatus(emoji: '🌙', text: '准备休息'),
];

final dayStatusProvider = NotifierProvider<DayStatusController, DayStatus?>(
  DayStatusController.new,
);

class DayStatusController extends Notifier<DayStatus?> {
  static const _key = 'lifeos.day_status';

  String _scope = 'local|anonymous';
  int _generation = 0;

  @override
  DayStatus? build() {
    final generation = ++_generation;
    _scope = ref.watch(accountScopeProvider);
    _load(_scope, generation);
    return null;
  }

  Future<void> _load(String scope, int generation) async {
    final prefs = await SharedPreferences.getInstance();
    final value = DayStatus.tryParse(prefs.getString(_keyFor(scope)));
    if (generation != _generation || scope != _scope) return;
    state = value;
  }

  Future<void> select(DayStatus? status) async {
    _generation++;
    state = status;
    final prefs = await SharedPreferences.getInstance();
    if (status == null) {
      await prefs.remove(_keyFor(_scope));
    } else {
      await prefs.setString(_keyFor(_scope), jsonEncode(status.toJson()));
    }
  }

  /// 退出登录时按作用域清理存储要用同一份拼法。
  static String storageKey(String scope) =>
      '$_key.${Uri.encodeComponent(scope)}';

  String _keyFor(String scope) => storageKey(scope);
}
