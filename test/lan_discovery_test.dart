import 'package:flutter_test/flutter_test.dart';
import 'package:lifeos_app/core/platform/lan_discovery.dart';

void main() {
  group('DiscoveredServer.fromPayload', () {
    test('正常响应映射为可用地址', () {
      final server = DiscoveredServer.fromPayload({
        'server_id': 'home-server-1',
        'name': '客厅主机',
        'http_port': 8130,
        'scheme': 'https',
        'version': '1.4.0',
      }, '192.168.1.20');
      expect(server.serverId, 'home-server-1');
      expect(server.baseUrl, 'https://192.168.1.20:8130');
      expect(server.name, '客厅主机');
    });

    test('非法服务器 ID 直接丢弃', () {
      final server = DiscoveredServer.fromPayload({
        'server_id': 'bad id with spaces',
      }, '192.168.1.20');
      expect(server.serverId, isEmpty);
    });

    test('端口越界回退到默认端口', () {
      final server = DiscoveredServer.fromPayload({
        'server_id': 'ok',
        'http_port': 70000,
      }, '192.168.1.20');
      expect(server.baseUrl, 'http://192.168.1.20:8000');
    });

    test('名称和版本长度受限', () {
      final server = DiscoveredServer.fromPayload({
        'server_id': 'ok',
        'name': List.filled(200, 'x').join(),
        'version': List.filled(100, 'v').join(),
      }, '192.168.1.20');
      expect(server.name.length, 64);
      expect(server.version.length, 32);
    });
  });
}
