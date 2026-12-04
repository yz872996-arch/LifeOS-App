/// 按账号作用域隔离的内存缓存。
///
/// 两个约束缺一不可：
/// - 作用域变化立即清空，换账号后旧账号数据不再留在进程里；
/// - 条目数量有上限，按最近使用淘汰，长时间运行不会无限涨。
class ScopedMemoryCache<K, V> {
  ScopedMemoryCache({required this.maxEntries}) : assert(maxEntries > 0);

  final int maxEntries;

  String? _scope;
  final Map<K, _ScopedEntry<V>> _entries = {};
  int _tick = 0;

  String? get scope => _scope;
  int get length => _entries.length;
  bool get isEmpty => _entries.isEmpty;

  void bindScope(String scope) {
    if (_scope == scope) return;
    _scope = scope;
    _entries.clear();
  }

  V? operator [](K key) {
    final entry = _entries[key];
    if (entry == null) return null;
    entry.lastUsed = ++_tick;
    return entry.value;
  }

  void operator []=(K key, V value) {
    _entries[key] = _ScopedEntry(value, ++_tick);
    _evictOverflow();
  }

  V? remove(K key) => _entries.remove(key)?.value;

  void clear() => _entries.clear();

  void _evictOverflow() {
    while (_entries.length > maxEntries) {
      K? oldestKey;
      var oldestTick = 1 << 62;
      for (final item in _entries.entries) {
        if (item.value.lastUsed < oldestTick) {
          oldestTick = item.value.lastUsed;
          oldestKey = item.key;
        }
      }
      if (oldestKey == null) return;
      _entries.remove(oldestKey);
    }
  }
}

class _ScopedEntry<V> {
  _ScopedEntry(this.value, this.lastUsed);

  final V value;
  int lastUsed;
}
