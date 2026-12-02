/// 一次聊天记账的后端回复。
class ChatReply {
  const ChatReply({required this.reply, this.parsed = const {}, this.error});

  final String reply;
  final Map<String, dynamic> parsed;
  final String? error;

  bool get ok => error == null || error!.isEmpty;

  factory ChatReply.fromJson(Map<String, dynamic> json) {
    final parsed = json['parsed'] is Map
        ? Map<String, dynamic>.from(json['parsed'] as Map)
        : const <String, dynamic>{};
    return ChatReply(
      reply: (json['reply'] ?? '').toString(),
      parsed: parsed,
      error: (json['error'] ?? parsed['error'])?.toString(),
    );
  }
}
