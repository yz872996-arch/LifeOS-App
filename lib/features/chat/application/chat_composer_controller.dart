import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_failure.dart';
import '../data/chat_repository.dart';
import '../domain/chat_reply.dart';

/// 发送状态：为未来聊天输入框提供 `sending`，用于置灰发送按钮。
class ChatComposerState {
  const ChatComposerState({this.sending = false, this.notice});

  final bool sending;
  final String? notice;
}

final chatComposerProvider =
    NotifierProvider<ChatComposerController, ChatComposerState>(
      ChatComposerController.new,
    );

class ChatComposerController extends Notifier<ChatComposerState> {
  /// 首次 + 最多自动重试 1 次，重试复用同一 request_id（后端幂等）。
  static const maxAttempts = 2;

  @override
  ChatComposerState build() => const ChatComposerState();

  /// 返回 null 表示本次没有发出请求（重复点击）或最终失败（见 notice）。
  Future<ChatReply?> send(String message) {
    final text = message.trim();
    if (text.isEmpty || state.sending) {
      return Future<ChatReply?>.value();
    }
    return _send(text);
  }

  Future<ChatReply?> _send(String message) async {
    state = const ChatComposerState(sending: true);
    final requestId = newChatRequestId();
    try {
      for (var attempt = 1; attempt <= maxAttempts; attempt++) {
        try {
          final reply = await ref
              .read(chatRepositoryProvider)
              .send(message, requestId: requestId);
          state = const ChatComposerState();
          return reply;
        } on ApiFailure catch (error) {
          final retryable =
              error.kind == ApiFailureKind.timeout ||
              error.kind == ApiFailureKind.network;
          if (!retryable || attempt == maxAttempts) {
            state = ChatComposerState(notice: error.message);
            return null;
          }
        }
      }
      return null;
    } finally {
      if (state.sending) {
        state = const ChatComposerState();
      }
    }
  }
}
