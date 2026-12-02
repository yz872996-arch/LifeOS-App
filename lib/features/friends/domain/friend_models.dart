import 'package:flutter/foundation.dart';

@immutable
class FriendUser {
  const FriendUser({
    required this.id,
    required this.username,
    required this.displayName,
    required this.avatar,
    this.lastSeen,
  });

  final String id;
  final String username;
  final String displayName;
  final String avatar;
  final String? lastSeen;

  factory FriendUser.fromJson(Map<String, dynamic> json) {
    return FriendUser(
      id: (json['id'] ?? '').toString(),
      username: (json['username'] ?? '').toString(),
      displayName: (json['display_name'] ?? '好友').toString(),
      avatar: (json['avatar'] ?? '').toString(),
      lastSeen: json['last_seen']?.toString(),
    );
  }
}

@immutable
class FriendEntry {
  const FriendEntry({required this.user, this.friendsSince});

  final FriendUser user;
  final String? friendsSince;

  factory FriendEntry.fromJson(Map<String, dynamic> json) {
    final user = json['user'];
    if (user is! Map) {
      throw const FormatException('好友资料不完整');
    }
    return FriendEntry(
      user: FriendUser.fromJson(Map<String, dynamic>.from(user)),
      friendsSince: json['friends_since']?.toString(),
    );
  }
}

@immutable
class FriendRequestItem {
  const FriendRequestItem({
    required this.id,
    required this.user,
    this.createdAt,
  });

  final String id;
  final FriendUser user;
  final String? createdAt;

  factory FriendRequestItem.fromJson(Map<String, dynamic> json) {
    final user = json['user'];
    if (user is! Map) {
      throw const FormatException('好友请求资料不完整');
    }
    return FriendRequestItem(
      id: (json['id'] ?? '').toString(),
      user: FriendUser.fromJson(Map<String, dynamic>.from(user)),
      createdAt: json['created_at']?.toString(),
    );
  }
}

@immutable
class FriendSearchResult {
  const FriendSearchResult({
    required this.user,
    required this.relation,
    this.requestId,
  });

  final FriendUser user;
  final String relation;
  final String? requestId;

  factory FriendSearchResult.fromJson(Map<String, dynamic> json) {
    return FriendSearchResult(
      user: FriendUser.fromJson(json),
      relation: (json['relation'] ?? 'none').toString(),
      requestId: json['request_id']?.toString(),
    );
  }
}

@immutable
class FriendsSnapshot {
  const FriendsSnapshot({
    required this.friends,
    required this.incoming,
    required this.outgoing,
  });

  final List<FriendEntry> friends;
  final List<FriendRequestItem> incoming;
  final List<FriendRequestItem> outgoing;

  int get pendingCount => incoming.length;
}
