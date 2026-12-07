import 'package:shared_preferences/shared_preferences.dart';

import '../auth/session_lease.dart';

/// SharedPreferences 的账号级命名空间。
///
/// 调用方必须在异步等待前后校验 [SessionLease]，这里只负责稳定地拼 key
/// 和读写，不把可变账号作用域藏进 Controller 字段。
class ScopedPreferenceStore {
  const ScopedPreferenceStore(this.prefs);

  final SharedPreferences prefs;

  static String keyFor(String namespace, SessionLease lease) =>
      '$namespace.${Uri.encodeComponent(lease.scope)}';

  String? readString(String namespace, SessionLease lease) {
    return prefs.getString(keyFor(namespace, lease));
  }

  bool? readBool(String namespace, SessionLease lease) {
    return prefs.getBool(keyFor(namespace, lease));
  }

  T? read<T>(String namespace, SessionLease lease) {
    return prefs.get(keyFor(namespace, lease)) as T?;
  }

  Future<void> writeString(String namespace, SessionLease lease, String value) {
    return prefs.setString(keyFor(namespace, lease), value);
  }

  Future<void> writeBool(String namespace, SessionLease lease, bool value) {
    return prefs.setBool(keyFor(namespace, lease), value);
  }

  Future<void> write<T>(String namespace, SessionLease lease, T value) {
    return switch (value) {
      bool item => prefs.setBool(keyFor(namespace, lease), item),
      double item => prefs.setDouble(keyFor(namespace, lease), item),
      int item => prefs.setInt(keyFor(namespace, lease), item),
      String item => prefs.setString(keyFor(namespace, lease), item),
      _ => prefs.setString(keyFor(namespace, lease), value.toString()),
    };
  }

  Future<void> remove(String namespace, SessionLease lease) {
    return prefs.remove(keyFor(namespace, lease));
  }
}
