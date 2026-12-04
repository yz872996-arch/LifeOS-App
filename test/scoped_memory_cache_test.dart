import 'package:flutter_test/flutter_test.dart';
import 'package:lifeos_app/core/cache/scoped_memory_cache.dart';

void main() {
  test('换账号立即清空旧作用域数据', () {
    final cache = ScopedMemoryCache<String, String>(maxEntries: 8);
    cache.bindScope('user-a');
    cache['today'] = 'A 的数据';
    expect(cache['today'], 'A 的数据');

    cache.bindScope('user-b');
    expect(cache.isEmpty, isTrue);
    expect(cache['today'], isNull);
  });

  test('同一作用域内保留缓存', () {
    final cache = ScopedMemoryCache<String, String>(maxEntries: 8);
    cache.bindScope('user-a');
    cache['today'] = '数据';
    cache.bindScope('user-a');
    expect(cache['today'], '数据');
  });

  test('超过上限时淘汰最久未使用的条目', () {
    final cache = ScopedMemoryCache<String, int>(maxEntries: 3);
    cache.bindScope('user-a');
    cache['a'] = 1;
    cache['b'] = 2;
    cache['c'] = 3;
    // 触碰 a，b 变成最久未使用。
    expect(cache['a'], 1);
    cache['d'] = 4;

    expect(cache.length, 3);
    expect(cache['b'], isNull);
    expect(cache['a'], 1);
    expect(cache['c'], 3);
    expect(cache['d'], 4);
  });
}
