import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/ui/detail_scaffold.dart';
import '../../../core/ui/error_text.dart';
import '../../../core/ui/liquid_glass.dart';
import '../../../core/ui/motion.dart';
import '../../../core/ui/user_avatar.dart';
import '../../auth/application/session.dart';
import '../../auth/data/auth_repository.dart';
import '../../auth/domain/user_profile.dart';

class UserSettingsScreen extends ConsumerStatefulWidget {
  const UserSettingsScreen({super.key});

  @override
  ConsumerState<UserSettingsScreen> createState() => _UserSettingsScreenState();
}

class _UserSettingsScreenState extends ConsumerState<UserSettingsScreen> {
  static const _avatars = ['', '🌿', '☀️', '🌙', '🍀', '🔥', '💧', '🏃'];

  FamilySnapshot? _family;
  InviteCodeResult? _invite;
  bool _loadingFamily = true;
  bool _creatingInvite = false;
  bool _savingProfile = false;
  String? _familyError;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadFamily());
  }

  Future<void> _loadFamily() async {
    if (!mounted) return;
    setState(() {
      _loadingFamily = true;
      _familyError = null;
    });
    try {
      final snapshot = await ref.read(authRepositoryProvider).family();
      if (!mounted) return;
      setState(() {
        _family = snapshot;
        _loadingFamily = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loadingFamily = false;
        _familyError = userFacingError(error, fallback: '家庭成员加载失败，请稍后再试');
      });
    }
  }

  Future<void> _createInvite() async {
    if (_creatingInvite) return;
    setState(() => _creatingInvite = true);
    try {
      final invite = await ref.read(authRepositoryProvider).createInvite();
      if (!mounted) return;
      setState(() {
        _invite = invite;
        _creatingInvite = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _creatingInvite = false);
      _showMessage(userFacingError(error, fallback: '邀请码生成失败，请稍后再试'));
    }
  }

  Future<void> _copyInvite() async {
    final code = _invite?.code;
    if (code == null || code.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: code));
    if (!mounted) return;
    _showMessage('邀请码已复制');
  }

  Future<void> _editName(String current) async {
    final controller = TextEditingController(text: current);
    final value = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('修改显示名称'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 24,
          decoration: const InputDecoration(labelText: '显示名称', counterText: ''),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(controller.text),
            child: const Text('保存'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (value == null || value.trim().isEmpty || !mounted) return;
    await _saveProfile(displayName: value.trim());
  }

  Future<void> _setAvatar(String avatar) async {
    final user = ref.read(sessionProvider).value?.user;
    if (user == null || user.avatar == avatar) return;
    await _saveProfile(avatar: avatar);
  }

  Future<void> _pickAvatar() async {
    try {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 192,
        maxHeight: 192,
        imageQuality: 60,
        requestFullMetadata: false,
      );
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      if (bytes.length > 100 * 1024) {
        if (!mounted) return;
        _showMessage('图片压缩后仍然过大，请换一张图片');
        return;
      }
      final name = picked.name.toLowerCase();
      final mime = name.endsWith('.png') ? 'image/png' : 'image/jpeg';
      await _saveProfile(avatar: 'data:$mime;base64,${base64Encode(bytes)}');
    } catch (error) {
      if (!mounted) return;
      _showMessage(userFacingError(error, fallback: '读取图片失败，请换一张图片'));
    }
  }

  Future<void> _saveProfile({String? displayName, String? avatar}) async {
    if (_savingProfile) return;
    setState(() => _savingProfile = true);
    final error = await ref
        .read(sessionProvider.notifier)
        .updateProfile(displayName: displayName, avatar: avatar);
    if (!mounted) return;
    setState(() => _savingProfile = false);
    if (error != null) _showMessage(error);
  }

  void _showMessage(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionProvider).value;
    final user = session?.user;
    if (user == null) {
      return const DetailScaffold(
        title: '用户',
        child: Center(child: Text('账号信息不可用')),
      );
    }
    return DetailScaffold(
      title: '用户',
      subtitle: '个人资料、家庭成员与邀请码',
      actions: [
        IconButton(
          tooltip: '刷新家庭成员',
          onPressed: _loadingFamily ? null : _loadFamily,
          icon: const Icon(Icons.refresh_rounded, size: 19),
        ),
      ],
      child: LifeScrollSmoother(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.page,
            AppSpacing.xs,
            AppSpacing.page,
            AppSpacing.xl,
          ),
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 760),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _ProfileEditor(
                      user: user,
                      avatars: _avatars,
                      busy: _savingProfile,
                      onEditName: () => _editName(user.displayName),
                      onAvatar: _setAvatar,
                      onPickImage: _pickAvatar,
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    _FamilyCard(
                      user: user,
                      family: _family,
                      loading: _loadingFamily,
                      error: _familyError,
                      onRetry: _loadFamily,
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    _InviteCard(
                      user: user,
                      invite: _invite,
                      busy: _creatingInvite,
                      onCreate: _createInvite,
                      onCopy: _copyInvite,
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

class _ProfileEditor extends StatelessWidget {
  const _ProfileEditor({
    required this.user,
    required this.avatars,
    required this.busy,
    required this.onEditName,
    required this.onAvatar,
    required this.onPickImage,
  });

  final UserProfile user;
  final List<String> avatars;
  final bool busy;
  final VoidCallback onEditName;
  final ValueChanged<String> onAvatar;
  final VoidCallback onPickImage;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return ContentSurface(
      role: ContentSurfaceRole.hero,
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              UserAvatar(
                name: user.displayName,
                avatar: user.avatar,
                size: 62,
                showStatus: true,
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            user.displayName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.titleLarge
                                ?.copyWith(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        IconButton(
                          tooltip: '修改显示名称',
                          onPressed: busy ? null : onEditName,
                          icon: const Icon(Icons.edit_outlined, size: 16),
                        ),
                      ],
                    ),
                    Text(
                      user.username.isEmpty
                          ? user.roleLabel
                          : '@${user.username}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(color: t.textMuted),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${user.familyName} · ${user.roleLabel}',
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
          const SizedBox(height: AppSpacing.md),
          Text(
            '头像',
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: t.textMuted, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: AppSpacing.xs),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _AvatarChoice(
                avatar: '',
                selected: user.avatar.isEmpty,
                onTap: () => onAvatar(''),
                icon: Icons.person_rounded,
              ),
              for (final avatar in avatars)
                if (avatar.isNotEmpty)
                  _AvatarChoice(
                    avatar: avatar,
                    selected: user.avatar == avatar,
                    onTap: () => onAvatar(avatar),
                  ),
              _AvatarChoice(
                avatar: '',
                selected: false,
                onTap: busy ? null : onPickImage,
                icon: Icons.add_a_photo_outlined,
                accent: true,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            isImageAvatar(user.avatar)
                ? '正在使用自定义照片，点右下角可以更换'
                : '可以从相册选择照片，或换一个图标',
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: t.textMuted),
          ),
        ],
      ),
    );
  }
}

class _AvatarChoice extends StatelessWidget {
  const _AvatarChoice({
    required this.avatar,
    required this.selected,
    required this.onTap,
    this.icon,
    this.accent = false,
  });

  final String avatar;
  final bool selected;
  final VoidCallback? onTap;
  final IconData? icon;
  final bool accent;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.pill),
      child: Container(
        width: 40,
        height: 40,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected
              ? t.accentSoft
              : accent
              ? t.accent.withValues(alpha: 0.1)
              : t.surfaceAlt,
          shape: BoxShape.circle,
          border: Border.all(
            color: selected
                ? t.accent
                : accent
                ? t.accent.withValues(alpha: 0.4)
                : t.border,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: icon != null
            ? Icon(icon, size: 18, color: accent ? t.accent : t.textMuted)
            : Text(
                avatar,
                style: TextStyle(
                  fontSize: 18,
                  color: t.text,
                  fontWeight: FontWeight.w600,
                ),
              ),
      ),
    );
  }
}

class _FamilyCard extends StatelessWidget {
  const _FamilyCard({
    required this.user,
    required this.family,
    required this.loading,
    required this.error,
    required this.onRetry,
  });

  final UserProfile user;
  final FamilySnapshot? family;
  final bool loading;
  final String? error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final members = family?.members ?? const <FamilyMember>[];
    return ContentSurface(
      role: ContentSurfaceRole.group,
      padding: const EdgeInsets.fromLTRB(16, 15, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const SurfaceIcon(
                icon: Icons.groups_2_outlined,
                size: 38,
                iconSize: 18,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      family?.family.name ?? user.familyName,
                      style: Theme.of(context).textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    Text(
                      loading
                          ? '正在读取成员'
                          : error != null
                          ? '成员列表暂时不可用'
                          : '${members.length} 位成员',
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(color: t.textMuted),
                    ),
                  ],
                ),
              ),
              if (error != null)
                TextButton(onPressed: onRetry, child: const Text('重试')),
            ],
          ),
          if (loading) ...[
            const SizedBox(height: AppSpacing.sm),
            const LifeBufferBar(height: 2),
          ],
          if (!loading && members.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.xs),
            for (var i = 0; i < members.length; i++) ...[
              if (i > 0) const Divider(height: 1),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 9),
                child: Row(
                  children: [
                    UserAvatar(
                      name: members[i].displayName,
                      avatar: members[i].avatar,
                      size: 34,
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            members[i].displayName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(fontWeight: FontWeight.w600),
                          ),
                          Text(
                            members[i].username.isEmpty
                                ? '家庭成员'
                                : '@${members[i].username}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: t.textMuted),
                          ),
                        ],
                      ),
                    ),
                    if (members[i].isOwner)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: t.amberSoft,
                          borderRadius: BorderRadius.circular(AppRadius.pill),
                        ),
                        child: Text(
                          '管理员',
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                color: t.amber,
                                fontWeight: FontWeight.w700,
                                fontSize: 10.5,
                              ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _InviteCard extends StatelessWidget {
  const _InviteCard({
    required this.user,
    required this.invite,
    required this.busy,
    required this.onCreate,
    required this.onCopy,
  });

  final UserProfile user;
  final InviteCodeResult? invite;
  final bool busy;
  final VoidCallback onCreate;
  final VoidCallback onCopy;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return ContentSurface(
      role: ContentSurfaceRole.data,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              SurfaceIcon(
                icon: Icons.key_rounded,
                size: 38,
                iconSize: 18,
                color: t.amber,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '家庭邀请码',
                      style: Theme.of(context).textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    Text(
                      user.isOwner ? '24 小时内有效，仅可使用一次' : '邀请码由家庭管理员生成',
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(color: t.textMuted),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (invite != null) ...[
            const SizedBox(height: AppSpacing.md),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
              decoration: BoxDecoration(
                color: t.amberSoft.withValues(alpha: 0.72),
                borderRadius: BorderRadius.circular(AppRadius.md),
                border: Border.all(color: t.amber.withValues(alpha: 0.18)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: SelectableText(
                      invite!.code,
                      style: TextStyle(
                        fontSize: 24,
                        height: 1.1,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 3,
                        color: t.amber,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: '复制邀请码',
                    onPressed: onCopy,
                    icon: const Icon(Icons.copy_rounded, size: 18),
                  ),
                ],
              ),
            ),
          ],
          if (user.isOwner) ...[
            const SizedBox(height: AppSpacing.md),
            FilledButton.tonalIcon(
              onPressed: busy ? null : onCreate,
              icon: busy
                  ? const LifeLoader(size: 16, strokeWidth: 2)
                  : const Icon(Icons.add_rounded, size: 18),
              label: Text(invite == null ? '生成邀请码' : '再生成一个'),
            ),
          ],
        ],
      ),
    );
  }
}
