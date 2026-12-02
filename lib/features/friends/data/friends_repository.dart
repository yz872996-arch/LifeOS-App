import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_failure.dart';
import '../../auth/data/auth_repository.dart';
import '../domain/friend_models.dart';

abstract interface class FriendsDataSource {
  Future<FriendsSnapshot> snapshot();

  Future<List<FriendSearchResult>> search(String query);

  Future<void> sendRequest(String userId);

  Future<void> acceptRequest(String requestId);

  Future<void> rejectRequest(String requestId);
}

final friendsRepositoryProvider = Provider<FriendsDataSource>(
  (ref) => FriendsRepository(ref),
);

class FriendsRepository implements FriendsDataSource {
  FriendsRepository(this._ref);

  final Ref _ref;

  @override
  Future<FriendsSnapshot> snapshot() async {
    final json = await _ref.read(apiClientProvider).getJson('/api/v1/friends');
    return FriendsSnapshot(
      friends: _list(json['friends'], FriendEntry.fromJson),
      incoming: _list(json['incoming'], FriendRequestItem.fromJson),
      outgoing: _list(json['outgoing'], FriendRequestItem.fromJson),
    );
  }

  @override
  Future<List<FriendSearchResult>> search(String query) async {
    final value = query.trim();
    if (value.isEmpty) return const [];
    final json = await _ref
        .read(apiClientProvider)
        .getJson('/api/v1/friends/search', query: {'q': value});
    return _list(json['users'], FriendSearchResult.fromJson);
  }

  @override
  Future<void> sendRequest(String userId) async {
    await _ref
        .read(apiClientProvider)
        .postJson('/api/v1/friends/requests', data: {'user_id': userId});
  }

  @override
  Future<void> acceptRequest(String requestId) async {
    await _ref
        .read(apiClientProvider)
        .postJson(friendRequestActionPath(requestId, 'accept'));
  }

  @override
  Future<void> rejectRequest(String requestId) async {
    await _ref
        .read(apiClientProvider)
        .postJson(friendRequestActionPath(requestId, 'reject'));
  }

  List<T> _list<T>(Object? raw, T Function(Map<String, dynamic>) parse) {
    if (raw == null) return const [];
    if (raw is! List) {
      throw const ApiFailure(ApiFailureKind.badResponse, '好友数据格式不正确');
    }
    return raw
        .whereType<Map>()
        .map((item) => parse(Map<String, dynamic>.from(item)))
        .toList(growable: false);
  }
}

String friendRequestActionPath(String requestId, String action) {
  final encoded = Uri.encodeComponent(requestId);
  return '/api/v1/friends/requests/$encoded/$action';
}
