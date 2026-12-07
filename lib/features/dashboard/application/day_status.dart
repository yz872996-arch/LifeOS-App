import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/auth/session_lease.dart';
import '../../../core/auth/token_store.dart';
import '../../../core/storage/scoped_preference_store.dart';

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

  SessionLease _lease = const SessionLease.anonymous();
  int _generation = 0;

  @override
  DayStatus? build() {
    final generation = ++_generation;
    final lease = ref.watch(sessionLeaseProvider);
    _lease = lease;
    if (lease.hasResolvedIdentity) {
      _load(lease, generation);
    }
    return null;
  }

  bool _isLeaseCurrent(SessionLease lease) {
    return ref.mounted && lease.sameSession(ref.read(sessionLeaseProvider));
  }

  Future<void> _load(SessionLease lease, int generation) async {
    final prefs = await SharedPreferences.getInstance();
    final value = DayStatus.tryParse(
      ScopedPreferenceStore(prefs).readString(_key, lease),
    );
    if (generation != _generation ||
        lease != _lease ||
        !_isLeaseCurrent(lease)) {
      return;
    }
    state = value;
  }

  Future<void> select(DayStatus? status) async {
    final lease = _lease;
    if (!lease.hasResolvedIdentity) return;
    final generation = ++_generation;
    final prefs = await SharedPreferences.getInstance();
    // 等待本地存储期间可能已经切号；此时这次选择属于旧账号，整笔丢弃。
    if (!ref.mounted || generation != _generation || !_isLeaseCurrent(lease)) {
      return;
    }
    state = status;
    final store = ScopedPreferenceStore(prefs);
    if (status == null) {
      await store.remove(_key, lease);
    } else {
      await store.writeString(_key, lease, jsonEncode(status.toJson()));
    }
  }

  /// 退出登录时按作用域清理存储要用同一份拼法。
  static String storageKey(String scope) =>
      '$_key.${Uri.encodeComponent(scope)}';
}
