import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lifeos_app/core/api/api_failure.dart';
import 'package:lifeos_app/features/chat/application/chat_composer_controller.dart';
import 'package:lifeos_app/features/chat/data/chat_repository.dart';
import 'package:lifeos_app/features/chat/domain/chat_reply.dart';

class _FakeChatDataSource implements ChatDataSource {
  _FakeChatDataSource(this.handler);

  final Future<ChatReply> Function(String message, String requestId) handler;
  final List<String> requestIds = [];

  @override
  Future<ChatReply> send(String message, {required String requestId}) {
    requestIds.add(requestId);
    return handler(message, requestId);
  }
}

const _reply = ChatReply(reply: '记好了', parsed: {'mode': 'log'});

void main() {
  test('超时重试一次且复用同一个 request_id', () async {
    var calls = 0;
    final fake = _FakeChatDataSource((message, requestId) async {
      calls += 1;
      if (calls == 1) {
        throw const ApiFailure(ApiFailureKind.timeout, '连接超时');
      }
      return _reply;
    });
    final container = ProviderContainer(
      overrides: [chatRepositoryProvider.overrideWithValue(fake)],
    );
    addTearDown(container.dispose);

    final result = await container
        .read(chatComposerProvider.notifier)
        .send('午饭 24 块');
    expect(result, isNotNull);
    expect(result!.reply, '记好了');
    expect(calls, 2);
    expect(fake.requestIds, hasLength(2));
    expect(fake.requestIds.first, fake.requestIds.last);
    expect(container.read(chatComposerProvider).sending, isFalse);
  });

  test('请求进行中重复点击不会发出第二个请求', () async {
    final gate = Completer<ChatReply>();
    final fake = _FakeChatDataSource((message, requestId) => gate.future);
    final container = ProviderContainer(
      overrides: [chatRepositoryProvider.overrideWithValue(fake)],
    );
    addTearDown(container.dispose);
    final controller = container.read(chatComposerProvider.notifier);

    final first = controller.send('午饭 24 块');
    expect(container.read(chatComposerProvider).sending, isTrue);
    final second = await controller.send('午饭 24 块');
    expect(second, isNull);
    expect(fake.requestIds, hasLength(1));

    gate.complete(_reply);
    expect(await first, isNotNull);
    expect(container.read(chatComposerProvider).sending, isFalse);
  });

  test('非超时错误不重试', () async {
    var calls = 0;
    final fake = _FakeChatDataSource((message, requestId) async {
      calls += 1;
      throw const ApiFailure(ApiFailureKind.forbidden, '没有权限');
    });
    final container = ProviderContainer(
      overrides: [chatRepositoryProvider.overrideWithValue(fake)],
    );
    addTearDown(container.dispose);

    final result = await container
        .read(chatComposerProvider.notifier)
        .send('午饭 24 块');
    expect(result, isNull);
    expect(calls, 1);
    expect(container.read(chatComposerProvider).notice, '没有权限');
  });

  test('request_id 长度满足后端 8-64 且互不相同', () {
    final ids = List.generate(20, (_) => newChatRequestId());
    expect(ids.toSet(), hasLength(20));
    for (final id in ids) {
      expect(id.length, inInclusiveRange(8, 64));
    }
  });
}
