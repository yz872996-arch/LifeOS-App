import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/auth/session_lease.dart';
import '../../../core/auth/token_store.dart';

enum AppThemePreference { system, light, dark }

extension AppThemePreferenceX on AppThemePreference {
  ThemeMode get mode => switch (this) {
    AppThemePreference.system => ThemeMode.system,
    AppThemePreference.light => ThemeMode.light,
    AppThemePreference.dark => ThemeMode.dark,
  };

  String get label => switch (this) {
    // 分段控件在 390pt 宽度下放不下“跟随系统”，会被折成两行。
    AppThemePreference.system => '系统',
    AppThemePreference.light => '浅色',
    AppThemePreference.dark => '深色',
  };
}

class ThemeSettingsController extends Notifier<AppThemePreference> {
  ThemeSettingsController({this.initial, this.initialScope});

  static const _key = 'appearance.theme_mode';
  final AppThemePreference? initial;
  final String? initialScope;
  bool _dirty = false;
  SessionLease _lease = const SessionLease.anonymous();

  @override
  AppThemePreference build() {
    final lease = ref.watch(sessionLeaseProvider);
    _dirty = false;
    _lease = lease;
    if (initial != null && initialScope == lease.scope) {
      unawaited(_migrateLegacy(lease));
      return initial!;
    }
    _load(lease);
    return AppThemePreference.system;
  }

  String _keyFor(SessionLease lease) =>
      '$_key.${Uri.encodeComponent(lease.scope)}';

  bool _isLeaseCurrent(SessionLease lease) {
    return ref.mounted && lease.sameSession(ref.read(sessionLeaseProvider));
  }

  Future<void> _load(SessionLease lease) async {
    final prefs = await SharedPreferences.getInstance();
    var value = prefs.getString(_keyFor(lease));
    if (value == null) {
      value = prefs.getString(_key);
      if (value != null) {
        if (!_isLeaseCurrent(lease)) return;
        await prefs.setString(_keyFor(lease), value);
        await prefs.remove(_key);
      }
    }
    final loaded = AppThemePreference.values.firstWhere(
      (item) => item.name == value,
      orElse: () => AppThemePreference.system,
    );
    if (!_dirty && _isLeaseCurrent(lease)) state = loaded;
  }

  Future<void> select(AppThemePreference value) async {
    final lease = _lease;
    _dirty = true;
    state = value;
    final prefs = await SharedPreferences.getInstance();
    if (!_isLeaseCurrent(lease)) return;
    await prefs.setString(_keyFor(lease), value.name);
  }

  static AppThemePreference read(
    SharedPreferences prefs, {
    String scope = 'local|anonymous',
  }) {
    final value =
        prefs.getString('$_key.${Uri.encodeComponent(scope)}') ??
        prefs.getString(_key);
    return AppThemePreference.values.firstWhere(
      (item) => item.name == value,
      orElse: () => AppThemePreference.system,
    );
  }

  Future<void> _migrateLegacy(SessionLease lease) async {
    final prefs = await SharedPreferences.getInstance();
    final scoped = _keyFor(lease);
    if (prefs.getString(scoped) != null) return;
    final legacy = prefs.getString(_key);
    if (legacy == null) return;
    if (!_isLeaseCurrent(lease)) return;
    await prefs.setString(scoped, legacy);
    if (!_isLeaseCurrent(lease)) return;
    await prefs.remove(_key);
  }
}

final themeSettingsProvider =
    NotifierProvider<ThemeSettingsController, AppThemePreference>(
      ThemeSettingsController.new,
    );
