import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/app_frame.dart';
import '../../../core/api/api_failure.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/liquid_glass.dart';
import '../../../core/ui/motion.dart';
import '../../../core/ui/user_avatar.dart';
import '../../friends/data/friends_repository.dart';
import '../../friends/domain/friend_models.dart';

class DiscoverScreen extends ConsumerStatefulWidget {
  const DiscoverScreen({super.key});

  @override
  ConsumerState<DiscoverScreen> createState() => _DiscoverScreenState();
}

class _DiscoverScreenState extends ConsumerState<DiscoverScreen> {
  final _search = TextEditingController();
  Timer? _debounce;
  FriendsSnapshot? _snapshot;
  List<FriendSearchResult> _results = const [];
  final Set<String> _busy = {};
  bool _loading = true;
  bool _searching = false;
  String? _loadError;
  String? _searchError;
  int _searchGeneration = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final value = await ref.read(friendsRepositoryProvider).snapshot();
      if (!mounted) return;
      setState(() {
        _snapshot = value;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadError = _messageFor(error);
      });
    }
  }

  void _onSearchChanged(String value) {
    _debounce?.cancel();
    final query = value.trim();
    if (query.isEmpty) {
      _searchGeneration++;
      setState(() {
        _results = const [];
        _searching = false;
        _searchError = null;
      });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 360), _runSearch);
  }

  Future<void> _runSearch() async {
    final query = _search.text.trim();
    if (query.isEmpty) return;
    final generation = ++_searchGeneration;
    setState(() {
      _searching = true;
      _searchError = null;
    });
    try {
      final value = await ref.read(friendsRepositoryProvider).search(query);
      if (!mounted || generation != _searchGeneration) return;
      setState(() {
        _results = value;
        _searching = false;
      });
    } catch (error) {
      if (!mounted || generation != _searchGeneration) return;
      setState(() {
        _searching = false;
        _searchError = _messageFor(error);
      });
    }
  }

  Future<void> _sendRequest(FriendUser user) async {
    if (_busy.contains(user.id)) return;
    setState(() => _busy.add(user.id));
    try {
      await ref.read(friendsRepositoryProvider).sendRequest(user.id);
      if (!mounted) return;
      setState(() {
        _results = [
          for (final result in _results)
            if (result.user.id == user.id)
              FriendSearchResult(
                user: result.user,
                relation: 'outgoing',
                requestId: result.requestId,
              )
            else
              result,
        ];
      });
      _showMessage('好友请求已发送');
      await _load();
    } catch (error) {
      if (mounted) _showMessage(_messageFor(error));
    } finally {
      if (mounted) setState(() => _busy.remove(user.id));
    }
  }

  Future<void> _decide(
    FriendRequestItem request, {
    required bool accept,
  }) async {
    if (_busy.contains(request.id)) return;
    setState(() => _busy.add(request.id));
    try {
      final repository = ref.read(friendsRepositoryProvider);
      if (accept) {
        await repository.acceptRequest(request.id);
      } else {
        await repository.rejectRequest(request.id);
      }
      if (!mounted) return;
      _showMessage(accept ? '已经添加为好友' : '已拒绝好友请求');
      await _load();
      if (_search.text.trim().isNotEmpty) await _runSearch();
    } catch (error) {
      if (mounted) _showMessage(_messageFor(error));
    } finally {
      if (mounted) setState(() => _busy.remove(request.id));
    }
  }

  void _showMessage(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  String _messageFor(Object error) {
    if (error is ApiFailure) return error.message;
    return '操作没有完成，请稍后再试';
  }

  @override
  Widget build(BuildContext context) {
    final friends = _snapshot?.friends ?? const <FriendEntry>[];
    final incoming = _snapshot?.incoming ?? const <FriendRequestItem>[];
    final outgoing = _snapshot?.outgoing ?? const <FriendRequestItem>[];
    final hasQuery = _search.text.trim().isNotEmpty;

    return LifeScrollSmoother(
      child: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: EdgeInsets.fromLTRB(
            AppSpacing.page,
            AppFrame.topInset(context),
            AppSpacing.page,
            AppFrame.bottomInset(context),
          ),
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 760),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _FriendSummary(
                      friendCount: friends.length,
                      pendingCount: incoming.length,
                      loading: _loading,
                    ),
                    const SizedBox(height: AppSpacing.md),
                    _SearchSurface(
                      controller: _search,
                      searching: _searching,
                      onChanged: _onSearchChanged,
                      onSubmitted: (_) => _runSearch(),
                      onClear: () {
                        _search.clear();
                        _onSearchChanged('');
                      },
                    ),
                    if (_loadError != null) ...[
                      const SizedBox(height: AppSpacing.sm),
                      _ErrorRow(message: _loadError!, onRetry: _load),
                    ],
                    if (hasQuery) ...[
                      const SizedBox(height: AppSpacing.lg),
                      _SectionHeader(
                        title: '搜索结果',
                        detail: _searching ? '正在查找' : '${_results.length} 人',
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      if (_searching)
                        const _LoadingRows()
                      else if (_searchError != null)
                        _ErrorRow(message: _searchError!, onRetry: _runSearch)
                      else if (_results.isEmpty)
                        const _InlineEmpty(
                          icon: Icons.person_search_rounded,
                          text: '没有找到这个账号',
                        )
                      else
                        ContentSurface(
                          role: ContentSurfaceRole.data,
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          child: Column(
                            children: [
                              for (var i = 0; i < _results.length; i++) ...[
                                if (i > 0) const Divider(height: 1),
                                _SearchResultRow(
                                  result: _results[i],
                                  busy: _busy.contains(_results[i].user.id),
                                  onAdd: () => _sendRequest(_results[i].user),
                                ),
                              ],
                            ],
                          ),
                        ),
                    ],
                    if (incoming.isNotEmpty || outgoing.isNotEmpty) ...[
                      const SizedBox(height: AppSpacing.lg),
                      _SectionHeader(
                        title: '好友请求',
                        detail: '${incoming.length + outgoing.length} 条待处理',
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      ContentSurface(
                        role: ContentSurfaceRole.group,
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        child: Column(
                          children: [
                            for (var i = 0; i < incoming.length; i++) ...[
                              if (i > 0) const Divider(height: 1),
                              _IncomingRequestRow(
                                request: incoming[i],
                                busy: _busy.contains(incoming[i].id),
                                onAccept: () =>
                                    _decide(incoming[i], accept: true),
                                onReject: () =>
                                    _decide(incoming[i], accept: false),
                              ),
                            ],
                            for (var i = 0; i < outgoing.length; i++) ...[
                              if (incoming.isNotEmpty || i > 0)
                                const Divider(height: 1),
                              _OutgoingRequestRow(request: outgoing[i]),
                            ],
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: AppSpacing.lg),
                    _SectionHeader(
                      title: '我的好友',
                      detail: _loading ? '正在同步' : '${friends.length} 人',
                      trailing: IconButton(
                        tooltip: '刷新好友',
                        onPressed: _loading ? null : _load,
                        icon: const Icon(Icons.refresh_rounded, size: 18),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    if (_loading && _snapshot == null)
                      const _LoadingRows()
                    else if (friends.isEmpty)
                      const _InlineEmpty(
                        icon: Icons.group_add_rounded,
                        text: '搜索账号，添加第一个好友',
                      )
                    else
                      ContentSurface(
                        role: ContentSurfaceRole.group,
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        child: Column(
                          children: [
                            for (var i = 0; i < friends.length; i++) ...[
                              if (i > 0) const Divider(height: 1),
                              _FriendRow(friend: friends[i]),
                            ],
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FriendSummary extends StatelessWidget {
  const _FriendSummary({
    required this.friendCount,
    required this.pendingCount,
    required this.loading,
  });

  final int friendCount;
  final int pendingCount;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Row(
      children: [
        Expanded(
          child: _MetricPill(
            icon: Icons.people_alt_rounded,
            label: '好友',
            value: loading ? '…' : '$friendCount',
            color: t.accent,
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: _MetricPill(
            icon: Icons.mark_email_unread_rounded,
            label: '待处理',
            value: loading ? '…' : '$pendingCount',
            color: pendingCount > 0 ? t.amber : t.info,
          ),
        ),
      ],
    );
  }
}

class _MetricPill extends StatelessWidget {
  const _MetricPill({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return ContentSurface(
      role: ContentSurfaceRole.data,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          SurfaceIcon(icon: icon, size: 36, iconSize: 18, color: color),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  value,
                  style: Theme.of(context).textTheme.titleLarge
                      ?.copyWith(fontSize: 20, fontWeight: FontWeight.w800),
                ),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: t.textMuted),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SearchSurface extends StatelessWidget {
  const _SearchSurface({
    required this.controller,
    required this.searching,
    required this.onChanged,
    required this.onSubmitted,
    required this.onClear,
  });

  final TextEditingController controller;
  final bool searching;
  final ValueChanged<String> onChanged;
  final ValueChanged<String> onSubmitted;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return ContentSurface(
      role: ContentSurfaceRole.group,
      padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
      child: Row(
        children: [
          Icon(Icons.search_rounded, size: 20, color: t.textMuted),
          const SizedBox(width: AppSpacing.xs),
          Expanded(
            child: TextField(
              controller: controller,
              onChanged: onChanged,
              onSubmitted: onSubmitted,
              textInputAction: TextInputAction.search,
              maxLength: 40,
              decoration: const InputDecoration(
                hintText: '搜索账号或昵称',
                counterText: '',
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                filled: false,
                isDense: true,
                contentPadding: EdgeInsets.symmetric(vertical: 10),
              ),
            ),
          ),
          if (searching)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 12),
              child: LifeLoader(size: 18, strokeWidth: 2),
            )
          else if (controller.text.isNotEmpty)
            IconButton(
              tooltip: '清空',
              onPressed: onClear,
              icon: const Icon(Icons.close_rounded, size: 18),
            )
          else
            IconButton(
              tooltip: '搜索',
              onPressed: () => onSubmitted(controller.text),
              icon: const Icon(Icons.arrow_forward_rounded, size: 19),
            ),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.title,
    required this.detail,
    this.trailing,
  });

  final String title;
  final String detail;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Row(
      children: [
        Text(
          title,
          style: Theme.of(context).textTheme.titleMedium
              ?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(width: AppSpacing.xs),
        Expanded(
          child: Text(
            detail,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: t.textMuted),
          ),
        ),
        ?trailing,
      ],
    );
  }
}

class _SearchResultRow extends StatelessWidget {
  const _SearchResultRow({
    required this.result,
    required this.busy,
    required this.onAdd,
  });

  final FriendSearchResult result;
  final bool busy;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          UserAvatar(
            name: result.user.displayName,
            avatar: result.user.avatar,
            size: 40,
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(child: _PersonIdentity(user: result.user)),
          const SizedBox(width: AppSpacing.xs),
          if (result.relation == 'friend')
            _StateTag(icon: Icons.check_rounded, label: '好友', color: t.accent)
          else if (result.relation == 'outgoing')
            _StateTag(icon: Icons.schedule_rounded, label: '已发送', color: t.info)
          else if (result.relation == 'incoming')
            _StateTag(
              icon: Icons.mark_email_unread_rounded,
              label: '待接受',
              color: t.amber,
            )
          else
            FilledButton.tonalIcon(
              onPressed: busy ? null : onAdd,
              icon: busy
                  ? const LifeLoader(size: 15, strokeWidth: 2)
                  : const Icon(Icons.person_add_alt_1_rounded, size: 17),
              label: const Text('添加'),
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, 38),
                padding: const EdgeInsets.symmetric(horizontal: 12),
              ),
            ),
        ],
      ),
    );
  }
}

class _IncomingRequestRow extends StatelessWidget {
  const _IncomingRequestRow({
    required this.request,
    required this.busy,
    required this.onAccept,
    required this.onReject,
  });

  final FriendRequestItem request;
  final bool busy;
  final VoidCallback onAccept;
  final VoidCallback onReject;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          UserAvatar(
            name: request.user.displayName,
            avatar: request.user.avatar,
            size: 40,
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(child: _PersonIdentity(user: request.user)),
          IconButton(
            tooltip: '拒绝',
            onPressed: busy ? null : onReject,
            icon: Icon(Icons.close_rounded, size: 19, color: t.textMuted),
          ),
          IconButton.filledTonal(
            tooltip: '接受',
            onPressed: busy ? null : onAccept,
            icon: busy
                ? const LifeLoader(size: 15, strokeWidth: 2)
                : const Icon(Icons.check_rounded, size: 19),
          ),
        ],
      ),
    );
  }
}

class _OutgoingRequestRow extends StatelessWidget {
  const _OutgoingRequestRow({required this.request});

  final FriendRequestItem request;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          UserAvatar(
            name: request.user.displayName,
            avatar: request.user.avatar,
            size: 40,
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(child: _PersonIdentity(user: request.user)),
          _StateTag(icon: Icons.schedule_rounded, label: '等待回应', color: t.info),
        ],
      ),
    );
  }
}

class _FriendRow extends StatelessWidget {
  const _FriendRow({required this.friend});

  final FriendEntry friend;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          UserAvatar(
            name: friend.user.displayName,
            avatar: friend.user.avatar,
            size: 42,
            showStatus: friend.user.lastSeen != null,
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(child: _PersonIdentity(user: friend.user)),
          Icon(Icons.chevron_right_rounded, size: 20, color: t.textMuted),
        ],
      ),
    );
  }
}

class _PersonIdentity extends StatelessWidget {
  const _PersonIdentity({required this.user});

  final FriendUser user;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          user.displayName,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.bodyMedium
              ?.copyWith(fontWeight: FontWeight.w700),
        ),
        Text(
          user.username.isEmpty ? '好友' : '@${user.username}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.bodySmall
              ?.copyWith(color: t.textMuted),
        ),
      ],
    );
  }
}

class _StateTag extends StatelessWidget {
  const _StateTag({
    required this.icon,
    required this.label,
    required this.color,
  });

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 4),
          Text(
            label,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: color,
              fontWeight: FontWeight.w700,
              fontSize: 11,
            ),
          ),
        ],
      ),
    );
  }
}

class _InlineEmpty extends StatelessWidget {
  const _InlineEmpty({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return ContentSurface(
      role: ContentSurfaceRole.notice,
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 21, color: t.textMuted),
          const SizedBox(width: AppSpacing.sm),
          Flexible(
            child: Text(
              text,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: t.textMuted),
            ),
          ),
        ],
      ),
    );
  }
}

class _LoadingRows extends StatelessWidget {
  const _LoadingRows();

  @override
  Widget build(BuildContext context) {
    return const ContentSurface(
      role: ContentSurfaceRole.notice,
      padding: EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      child: Column(
        children: [
          LifeBufferBar(height: 2),
          SizedBox(height: AppSpacing.sm),
          Text('正在同步好友'),
        ],
      ),
    );
  }
}

class _ErrorRow extends StatelessWidget {
  const _ErrorRow({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return ContentSurface(
      role: ContentSurfaceRole.notice,
      padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
      child: Row(
        children: [
          Icon(Icons.cloud_off_rounded, size: 19, color: t.danger),
          const SizedBox(width: AppSpacing.xs),
          Expanded(
            child: Text(
              message,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: t.textMuted),
            ),
          ),
          TextButton(onPressed: onRetry, child: const Text('重试')),
        ],
      ),
    );
  }
}
