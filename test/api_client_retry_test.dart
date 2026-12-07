import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lifeos_app/core/api/api_client.dart';
import 'package:lifeos_app/core/api/api_failure.dart';
import 'package:lifeos_app/core/auth/token_store.dart';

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

  test('空闲超过阈值后会换一条新连接', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final remotePorts = <int>[];
    server.listen((request) async {
      remotePorts.add(request.connectionInfo!.remotePort);
      request.response.headers.contentType = ContentType.json;
      request.response.write('{"ok":true}');
      await request.response.close();
    });
    addTearDown(() => server.close(force: true));

    final client = ApiClient(
      baseUrl: 'http://127.0.0.1:${server.port}',
      idlePoolReset: const Duration(milliseconds: 80),
    );
    addTearDown(client.close);

    await client.getJson('/probe');
    await Future<void>.delayed(const Duration(milliseconds: 120));
    await client.getJson('/probe');

    expect(remotePorts, hasLength(2));
    expect(remotePorts[1], isNot(remotePorts[0]));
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

  test('401 会带上失败请求实际使用的令牌', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      request.response.statusCode = 401;
      await request.response.close();
    });
    addTearDown(() => server.close(force: true));

    final store = TokenStore(MemorySecureKeyValueStore());
    await store.init();
    await store.saveSession(
      token: 'old-token',
      serverUrl: 'http://127.0.0.1:${server.port}',
      label: 'test',
      platform: 'ios',
      userJson: '{"id":"user-a"}',
    );
    final client = ApiClient(
      baseUrl: 'http://127.0.0.1:${server.port}',
      tokenStore: store,
    );
    addTearDown(client.close);

    try {
      await client.getJson('/probe');
      fail('expected an unauthorized failure');
    } on ApiFailure catch (failure) {
      expect(failure.isUnauthorized, isTrue);
      expect(failure.authToken, 'old-token');
      expect(failure.sessionEpoch, store.sessionEpoch);
      expect(failure.sessionTokenHash, store.tokenHash);
    }
  });
}
