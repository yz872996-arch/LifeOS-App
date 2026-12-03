import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/data/auth_repository.dart';
import '../domain/chat_reply.dart';

/// 聊天记账传输层：只负责发一次 HTTP，不做重试。
/// 重试与 request_id 复用由发送控制器统一控制。
abstract interface class ChatDataSource {
  Future<ChatReply> send(String message, {required String requestId});
}

final chatRepositoryProvider = Provider<ChatDataSource>(
  (ref) => ChatRepository(ref),
);

class ChatRepository implements ChatDataSource {
  ChatRepository(this._ref);

  final Ref _ref;

  @override
  Future<ChatReply> send(String message, {required String requestId}) async {
    final json = await _ref
        .read(apiClientProvider)
        .postJson(
          '/api/chat',
          data: {'message': message, 'request_id': requestId},
          receiveTimeout: const Duration(seconds: 60),
        );
    return ChatReply.fromJson(json);
  }
}

/// 生成一次逻辑发送的幂等键：重试必须复用同一个值。
String newChatRequestId([Random? random]) {
  final rnd = random ?? Random.secure();
  final suffix = List.generate(
    8,
    (_) => rnd.nextInt(36).toRadixString(36),
  ).join();
  return 'chat-${DateTime.now().microsecondsSinceEpoch}-$suffix';
}
