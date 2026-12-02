import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/auth/token_store.dart';

enum AppThemePreference { system, light, dark }

extension AppThemePreferenceX on AppThemePreference {
  ThemeMode get mode => switch (this) {
    AppThemePreference.system => ThemeMode.system,
    AppThemePreference.light => ThemeMode.light,
    AppThemePreference.dark => ThemeMode.dark,
  };

  String get label => switch (this) {
    AppThemePreference.system => '跟随系统',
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
  String _scope = 'local|anonymous';

  @override
  AppThemePreference build() {
    _scope = ref.watch(accountScopeProvider);
    if (initial != null && initialScope == _scope) {
      unawaited(_migrateLegacy(_scope));
      return initial!;
    }
    _load(_scope);
    return AppThemePreference.system;
  }

  String _keyFor(String scope) => '$_key.${Uri.encodeComponent(scope)}';

  Future<void> _load(String scope) async {
    final prefs = await SharedPreferences.getInstance();
    var value = prefs.getString(_keyFor(scope));
    if (value == null) {
      value = prefs.getString(_key);
      if (value != null) {
        await prefs.setString(_keyFor(scope), value);
        await prefs.remove(_key);
      }
    }
    final loaded = AppThemePreference.values.firstWhere(
      (item) => item.name == value,
      orElse: () => AppThemePreference.system,
    );
    if (!_dirty && scope == _scope) state = loaded;
  }

  Future<void> select(AppThemePreference value) async {
    _dirty = true;
    state = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyFor(_scope), value.name);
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

  Future<void> _migrateLegacy(String scope) async {
    final prefs = await SharedPreferences.getInstance();
    final scoped = _keyFor(scope);
    if (prefs.getString(scoped) != null) return;
    final legacy = prefs.getString(_key);
    if (legacy == null) return;
    await prefs.setString(scoped, legacy);
    await prefs.remove(_key);
  }
}

final themeSettingsProvider =
    NotifierProvider<ThemeSettingsController, AppThemePreference>(
      ThemeSettingsController.new,
    );
