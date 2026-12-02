import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lifeos_app/core/theme/app_theme.dart';
import 'package:lifeos_app/features/discover/presentation/discover_screen.dart';
import 'package:lifeos_app/features/friends/data/friends_repository.dart';
import 'package:lifeos_app/features/friends/domain/friend_models.dart';

class _FakeFriendsRepository implements FriendsDataSource {
  _FakeFriendsRepository({required this.snapshotValue, this.searchResults});

  FriendsSnapshot snapshotValue;
  final List<FriendSearchResult>? searchResults;
  String? sentUserId;
  String? acceptedRequestId;

  @override
  Future<FriendsSnapshot> snapshot() async => snapshotValue;

  @override
  Future<List<FriendSearchResult>> search(String query) async {
    return searchResults ?? const [];
  }

  @override
  Future<void> sendRequest(String userId) async {
    sentUserId = userId;
  }

  @override
  Future<void> acceptRequest(String requestId) async {
    acceptedRequestId = requestId;
    final request = snapshotValue.incoming.firstWhere(
      (item) => item.id == requestId,
    );
    snapshotValue = FriendsSnapshot(
      friends: [
        ...snapshotValue.friends,
        FriendEntry(user: request.user),
      ],
      incoming: snapshotValue.incoming
          .where((item) => item.id != requestId)
          .toList(growable: false),
      outgoing: snapshotValue.outgoing,
    );
  }

  @override
  Future<void> rejectRequest(String requestId) async {}
}

Widget _app(FriendsDataSource repository) {
  return ProviderScope(
    overrides: [friendsRepositoryProvider.overrideWithValue(repository)],
    child: MaterialApp(
      theme: AppTheme.light(),
      home: const Scaffold(body: DiscoverScreen()),
    ),
  );
}

const _self = FriendUser(
  id: 'friend-1',
  username: 'lin',
  displayName: '小林',
  avatar: '',
);

void main() {
  testWidgets('好友页展示请求并接受', (tester) async {
    final repository = _FakeFriendsRepository(
      snapshotValue: const FriendsSnapshot(
        friends: [
          FriendEntry(
            user: FriendUser(
              id: 'friend-2',
              username: 'mama',
              displayName: '妈妈',
              avatar: '🌿',
            ),
          ),
        ],
        incoming: [FriendRequestItem(id: 'request-1', user: _self)],
        outgoing: [],
      ),
    );

    await tester.pumpWidget(_app(repository));
    await tester.pumpAndSettle();

    expect(find.text('妈妈'), findsOneWidget);
    expect(find.text('小林'), findsOneWidget);
    expect(find.byTooltip('接受'), findsOneWidget);

    await tester.tap(find.byTooltip('接受'));
    await tester.pumpAndSettle();

    expect(repository.acceptedRequestId, 'request-1');
    expect(find.text('已经添加为好友'), findsOneWidget);
    expect(find.text('妈妈'), findsOneWidget);
    expect(find.text('小林'), findsOneWidget);
  });

  testWidgets('搜索账号并发送好友请求', (tester) async {
    final repository = _FakeFriendsRepository(
      snapshotValue: const FriendsSnapshot(
        friends: [],
        incoming: [],
        outgoing: [],
      ),
      searchResults: const [FriendSearchResult(user: _self, relation: 'none')],
    );

    await tester.pumpWidget(_app(repository));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'lin');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();

    expect(find.text('小林'), findsOneWidget);
    expect(find.text('@lin'), findsOneWidget);
    await tester.tap(find.text('添加'));
    await tester.pumpAndSettle();

    expect(repository.sentUserId, 'friend-1');
    expect(find.text('好友请求已发送'), findsOneWidget);
  });
}
