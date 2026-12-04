import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lifeos_app/core/api/api_client.dart';
import 'package:lifeos_app/core/api/api_failure.dart';

void main() {
  test('GET 连接被打断时会自动补一次', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    var hits = 0;
    server.listen((request) async {
      hits++;
      if (hits == 1) {
        // 模拟手机刚唤醒时连接被直接掐断，没有 HTTP 响应。
        final socket = await request.response.detachSocket(writeHeaders: false);
        socket.destroy();
        return;
      }
      request.response.headers.contentType = ContentType.json;
      request.response.write('{"ok":true}');
      await request.response.close();
    });
    addTearDown(() => server.close(force: true));

    final client = ApiClient(baseUrl: 'http://127.0.0.1:${server.port}');
    addTearDown(client.close);

    final result = await client.getJson('/probe');
    expect(result['ok'], isTrue);
    expect(hits, 2);
  });

  test('正常响应不会重复请求', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    var hits = 0;
    server.listen((request) async {
      hits++;
      request.response.headers.contentType = ContentType.json;
      request.response.write('{"ok":true}');
      await request.response.close();
    });
    addTearDown(() => server.close(force: true));

    final client = ApiClient(baseUrl: 'http://127.0.0.1:${server.port}');
    addTearDown(client.close);

    await client.getJson('/probe');
    expect(hits, 1);
  });

  test('500 不会被当成网络抖动重试', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    var hits = 0;
    server.listen((request) async {
      hits++;
      request.response.statusCode = 500;
      await request.response.close();
    });
    addTearDown(() => server.close(force: true));

    final client = ApiClient(baseUrl: 'http://127.0.0.1:${server.port}');
    addTearDown(client.close);

    await expectLater(
      client.getJson('/probe'),
      throwsA(
        isA<ApiFailure>().having(
          (value) => value.kind,
          'kind',
          ApiFailureKind.server,
        ),
      ),
    );
    expect(hits, 1);
  });
}
