import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_client.dart';
import '../../../core/platform/device_info.dart';
import '../../../core/platform/lan_discovery.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/brand_mark.dart';
import '../../../core/ui/liquid_glass.dart';
import '../../../core/ui/motion.dart';
import '../application/session.dart';
import '../data/auth_repository.dart';

enum _AuthMode { login, register }

class AuthScreen extends ConsumerStatefulWidget {
  const AuthScreen({super.key});

  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends ConsumerState<AuthScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _server;
  late final TextEditingController _username;
  late final TextEditingController _password;
  late final TextEditingController _displayName;
  late final TextEditingController _inviteCode;
  late final TextEditingController _deviceName;

  _AuthMode _mode = _AuthMode.login;
  bool _submitting = false;
  bool _discovering = false;
  bool _obscurePassword = true;
  String? _error;
  String? _serverNotice;
  String? _plaintextConfirmedFor;

  @override
  void initState() {
    super.initState();
    _server = TextEditingController(text: ref.read(serverUrlProvider));
    _username = TextEditingController();
    _password = TextEditingController();
    _displayName = TextEditingController();
    _inviteCode = TextEditingController();
    _deviceName = TextEditingController(text: defaultDeviceLabel());
  }

  @override
  void dispose() {
    _server.dispose();
    _username.dispose();
    _password.dispose();
    _displayName.dispose();
    _inviteCode.dispose();
    _deviceName.dispose();
    super.dispose();
  }

  /// 服务器地址在 iOS 上是隐藏项：点击品牌胶囊才弹出，不占首页版面。
  Future<void> _showServerPanel() async {
    final action = await showDialog<String>(
      context: context,
      builder: (context) {
        final t = context.tokens;
        final plaintext = ApiClient.isPlaintextUrl(_server.text);
        return AlertDialog(
          title: const Text('服务器'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SelectableText(
                _server.text.replaceFirst(RegExp(r'^https?://'), ''),
                style: Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              Text(
                plaintext ? '当前为明文局域网连接' : '当前为加密连接',
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: t.textMuted),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: _discovering
                  ? null
                  : () => Navigator.of(context).pop('scan'),
              child: const Text('查找服务器'),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop('edit'),
              child: const Text('修改地址'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('关闭'),
            ),
          ],
        );
      },
    );
    if (!mounted) return;
    if (action == 'edit') {
      await _editServer();
    } else if (action == 'scan') {
      await _discoverServer();
    }
  }

  Future<void> _editServer() async {
    final value = await showDialog<String>(
      context: context,
      builder: (context) => _ServerAddressDialog(initial: _server.text),
    );
    if (value == null || !mounted) return;
    final normalized = ApiClient.normalizeBaseUrl(value);
    if (normalized.isEmpty) return;
    // 地址一改，凭据和健康数据就发往另一台机器，必须显式确认一次。
    if (normalized != ApiClient.normalizeBaseUrl(_server.text)) {
      final host = normalized.replaceFirst(RegExp(r'^https?://'), '');
      final trusted = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('确认服务器'),
          content: Text(
            '接下来会连接到：\n\n$host\n\n'
            '这台服务器会收到你的账号密码和全部健康数据。'
            '如果它不是你自己搭建、或你完全信任的服务器，请不要连接。',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('确认连接'),
            ),
          ],
        ),
      );
      if (trusted != true || !mounted) return;
    }
    await ref.read(serverUrlProvider.notifier).save(normalized);
    if (!mounted) return;
    setState(() {
      _server.text = normalized;
      _serverNotice = null;
      _plaintextConfirmedFor = null;
    });
  }

  Future<void> _discoverServer() async {
    if (_discovering) return;
    setState(() {
      _discovering = true;
      _serverNotice = null;
    });
    try {
      final servers = await const LanDiscoveryService().discover();
      if (!mounted) return;
      if (servers.isEmpty) {
        setState(() => _serverNotice = '没有发现在线服务器');
        return;
      }
      final server = await _pickDiscoveredServer(servers);
      if (server == null || !mounted) return;
      final trusted = await _confirmDiscoveredServer(server);
      if (trusted != true || !mounted) return;
      final normalized = ApiClient.normalizeBaseUrl(server.baseUrl);
      _server.text = normalized;
      await ref.read(serverUrlProvider.notifier).save(normalized);
      if (!mounted) return;
      setState(() {
        _serverNotice = '已连接 ${server.name}';
        _plaintextConfirmedFor = ApiClient.isPlaintextUrl(normalized)
            ? normalized
            : null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _serverNotice = '局域网发现失败，请检查网络权限或手动填写地址');
    } finally {
      if (mounted) setState(() => _discovering = false);
    }
  }

  Future<DiscoveredServer?> _pickDiscoveredServer(
    List<DiscoveredServer> servers,
  ) {
    return showDialog<DiscoveredServer>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('选择服务器'),
        content: SizedBox(
          width: 380,
          child: ListView.separated(
            shrinkWrap: true,
            itemCount: servers.length,
            separatorBuilder: (_, _) => const Divider(height: 1),
            itemBuilder: (context, index) {
              final server = servers[index];
              return ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(server.name),
                subtitle: Text(
                  '${server.baseUrl}\nID ${server.serverId}'
                  '${server.version.isEmpty ? '' : ' · v${server.version}'}',
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => Navigator.of(context).pop(server),
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('取消'),
          ),
        ],
      ),
    );
  }

  Future<bool?> _confirmDiscoveredServer(DiscoveredServer server) {
    final plaintext = ApiClient.isPlaintextUrl(server.baseUrl);
    return showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('确认服务器'),
        content: Text(
          '将连接到：\n\n${server.name}\n${server.baseUrl}\n'
          '服务器 ID：${server.serverId}\n\n'
          '这台服务器会收到你的账号密码和全部健康数据。'
          '请确认服务器 ID 与你电脑上显示的一致。'
          '${plaintext ? '\n\n注意：这是明文 HTTP，同一 Wi-Fi 下的其他设备可能截获数据。' : ''}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('确认连接'),
          ),
        ],
      ),
    );
  }

  Future<void> _submit() async {
    if (_submitting) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final normalized = ApiClient.normalizeBaseUrl(_server.text);
    if (ApiClient.isPlaintextUrl(normalized) &&
        _plaintextConfirmedFor != normalized) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('连接未加密'),
          content: const Text(
            '当前使用明文 HTTP。登录密码、会话令牌和健康数据可能被同一 '
            'Wi-Fi 下的其他设备截获。只在你信任的家庭局域网继续。',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('仍要连接'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
      _plaintextConfirmedFor = normalized;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _submitting = true;
      _error = null;
    });

    final session = ref.read(sessionProvider.notifier);
    final error = _mode == _AuthMode.login
        ? await session.login(
            baseUrl: _server.text,
            username: _username.text,
            password: _password.text,
            deviceName: _deviceName.text,
          )
        : await session.register(
            baseUrl: _server.text,
            username: _username.text,
            password: _password.text,
            displayName: _displayName.text,
            inviteCode: _inviteCode.text,
            deviceName: _deviceName.text,
          );
    if (!mounted) return;
    // 成功时让系统密码管理器保存；失败时不要把错密码存进钥匙串。
    TextInput.finishAutofillContext(shouldSave: error == null);
    setState(() {
      _submitting = false;
      _error = error;
      // 失败后清空密码，避免明文密码一直留在输入框里。
      if (error != null && _mode == _AuthMode.login) _password.clear();
    });
  }

  void _switchMode(_AuthMode mode) {
    if (_submitting || mode == _mode) return;
    setState(() {
      _mode = mode;
      _error = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final notice = ref.watch(sessionProvider).value?.notice;
    final isRegister = _mode == _AuthMode.register;
    final plaintext = ApiClient.isPlaintextUrl(_server.text);
    final isIOS = Theme.of(context).platform == TargetPlatform.iOS;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: LifeScrollSmoother(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 22, 20, 36),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: PageReveal(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: AppSpacing.sm,
                          runSpacing: AppSpacing.sm,
                          children: [
                            if (isIOS)
                              LiquidGlass(
                                padding: const EdgeInsets.fromLTRB(
                                  7,
                                  7,
                                  14,
                                  7,
                                ),
                                borderRadius: BorderRadius.circular(
                                  AppRadius.pill,
                                ),
                                child: GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onTap: _showServerPanel,
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const _AppIconBadge(size: 26),
                                      const SizedBox(width: 9),
                                      Text(
                                        'LifeOS',
                                        style: TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w700,
                                          color: t.text,
                                          letterSpacing: 0,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              )
                            else ...[
                              LiquidGlass(
                                padding: const EdgeInsets.fromLTRB(
                                  10,
                                  8,
                                  14,
                                  8,
                                ),
                                borderRadius: BorderRadius.circular(
                                  AppRadius.pill,
                                ),
                                child: const BrandMark(size: 28),
                              ),
                              _ServerPill(
                                address: _server.text,
                                busy: _discovering,
                                onEdit: _editServer,
                                onDiscover: _discoverServer,
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 32),
                        Text(
                          isRegister
                              ? '建立你的家庭空间'
                              : (isIOS ? '欢迎' : '欢迎回来'),
                          style: Theme.of(context).textTheme.headlineMedium
                              ?.copyWith(
                                fontSize: 32,
                                height: 1.16,
                                fontWeight: FontWeight.w800,
                              ),
                        ),
                        if (!isIOS || isRegister) ...[
                          const SizedBox(height: AppSpacing.sm),
                          Text(
                            isRegister
                                ? '第一台电脑创建家庭，之后用邀请码把家人接进来。'
                                : '用家庭账号登录，健康、记账和计划会在所有设备同步。',
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(color: t.textMuted, height: 1.65),
                          ),
                        ],
                        if (plaintext) ...[
                          const SizedBox(height: AppSpacing.md),
                          _AuthBanner(
                            icon: Icons.wifi_tethering_error_rounded,
                            text:
                                '当前为明文局域网连接，密码和会话可能被同一 '
                                'Wi-Fi 下其他设备截获。建议改用 HTTPS 地址。',
                            color: t.amber,
                          ),
                        ],
                        const SizedBox(height: 22),
                        if (notice != null && notice.isNotEmpty) ...[
                          _AuthBanner(
                            icon: Icons.info_outline_rounded,
                            text: notice,
                            color: t.info,
                          ),
                          const SizedBox(height: AppSpacing.md),
                        ],
                        ContentSurface(
                          role: ContentSurfaceRole.hero,
                          padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
                          child: Form(
                            key: _formKey,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                if (!isIOS) ...[
                                  SegmentedButton<_AuthMode>(
                                    segments: const [
                                      ButtonSegment(
                                        value: _AuthMode.login,
                                        label: Text('登录'),
                                        icon: Icon(
                                          Icons.login_rounded,
                                          size: 17,
                                        ),
                                      ),
                                      ButtonSegment(
                                        value: _AuthMode.register,
                                        label: Text('注册'),
                                        icon: Icon(
                                          Icons.person_add_alt_1_rounded,
                                          size: 17,
                                        ),
                                      ),
                                    ],
                                    selected: {_mode},
                                    showSelectedIcon: false,
                                    onSelectionChanged: (value) =>
                                        _switchMode(value.first),
                                  ),
                                  const SizedBox(height: 18),
                                ],
                                if (isRegister) ...[
                                  TextFormField(
                                    controller: _displayName,
                                    textInputAction: TextInputAction.next,
                                    maxLength: 24,
                                    decoration: const InputDecoration(
                                      labelText: '显示名称',
                                      hintText: '家人看到的名字',
                                      counterText: '',
                                      prefixIcon: Icon(
                                        Icons.badge_outlined,
                                        size: 19,
                                      ),
                                    ),
                                    validator: (value) {
                                      if ((value ?? '').trim().isEmpty) {
                                        return '请填写显示名称';
                                      }
                                      return null;
                                    },
                                  ),
                                  const SizedBox(height: AppSpacing.sm),
                                ],
                                TextFormField(
                                  controller: _username,
                                  autocorrect: false,
                                  enableSuggestions: false,
                                  autofillHints: const [AutofillHints.username],
                                  textInputAction: TextInputAction.next,
                                  maxLength: 24,
                                  decoration: const InputDecoration(
                                    labelText: '登录账号',
                                    hintText: '文字、数字或下划线',
                                    counterText: '',
                                    prefixIcon: Icon(
                                      Icons.alternate_email_rounded,
                                      size: 19,
                                    ),
                                  ),
                                  validator: (value) {
                                    final text = (value ?? '').trim();
                                    if (text.length < 3) return '账号至少 3 个字符';
                                    return null;
                                  },
                                ),
                                const SizedBox(height: AppSpacing.sm),
                                TextFormField(
                                  controller: _password,
                                  obscureText: _obscurePassword,
                                  autofillHints: [
                                    isRegister
                                        ? AutofillHints.newPassword
                                        : AutofillHints.password,
                                  ],
                                  textInputAction: isRegister
                                      ? TextInputAction.next
                                      : TextInputAction.done,
                                  decoration: InputDecoration(
                                    labelText: '密码',
                                    hintText: isRegister ? '至少 8 位' : null,
                                    prefixIcon: const Icon(
                                      Icons.lock_outline_rounded,
                                      size: 19,
                                    ),
                                    suffixIcon: IconButton(
                                      tooltip: _obscurePassword
                                          ? '显示密码'
                                          : '隐藏密码',
                                      onPressed: () => setState(
                                        () => _obscurePassword =
                                            !_obscurePassword,
                                      ),
                                      icon: Icon(
                                        _obscurePassword
                                            ? Icons.visibility_outlined
                                            : Icons.visibility_off_outlined,
                                        size: 19,
                                      ),
                                    ),
                                  ),
                                  validator: (value) {
                                    final text = value ?? '';
                                    if (text.isEmpty) return '请输入密码';
                                    if (isRegister && text.length < 8) {
                                      return '密码至少 8 位';
                                    }
                                    return null;
                                  },
                                  onFieldSubmitted: (_) {
                                    if (!isRegister) _submit();
                                  },
                                ),
                                if (isRegister) ...[
                                  const SizedBox(height: AppSpacing.sm),
                                  TextFormField(
                                    controller: _inviteCode,
                                    autocorrect: false,
                                    textCapitalization:
                                        TextCapitalization.characters,
                                    textInputAction: TextInputAction.done,
                                    maxLength: 16,
                                    style: const TextStyle(
                                      fontSize: 17,
                                      letterSpacing: 1.6,
                                      fontWeight: FontWeight.w600,
                                    ),
                                    inputFormatters: [
                                      FilteringTextInputFormatter.allow(
                                        RegExp('[a-zA-Z0-9]'),
                                      ),
                                      TextInputFormatter.withFunction(
                                        (oldValue, newValue) =>
                                            newValue.copyWith(
                                              text: newValue.text.toUpperCase(),
                                            ),
                                      ),
                                    ],
                                    decoration: const InputDecoration(
                                      labelText: '家庭邀请码',
                                      hintText: '首次创建家庭可留空',
                                      counterText: '',
                                      prefixIcon: Icon(
                                        Icons.key_rounded,
                                        size: 19,
                                      ),
                                    ),
                                    onFieldSubmitted: (_) => _submit(),
                                  ),
                                  const SizedBox(height: AppSpacing.xs),
                                  Text(
                                    '只有第一次在家庭电脑上注册会创建新家庭；'
                                    '已有家庭必须填写管理员生成的邀请码。',
                                    style: Theme.of(context).textTheme.bodySmall
                                        ?.copyWith(
                                          color: t.textMuted,
                                          height: 1.5,
                                        ),
                                  ),
                                ],
                                if (_error != null) ...[
                                  const SizedBox(height: AppSpacing.md),
                                  _AuthBanner(
                                    icon: Icons.error_outline_rounded,
                                    text: _error!,
                                    color: t.danger,
                                  ),
                                ],
                                const SizedBox(height: AppSpacing.lg),
                                SpringActionButton(
                                  label: isRegister ? '创建账号' : '登录',
                                  icon: isRegister
                                      ? Icons.arrow_forward_rounded
                                      : Icons.login_rounded,
                                  loading: _submitting,
                                  onPressed: _submitting ? null : _submit,
                                ),
                                const SizedBox(height: AppSpacing.sm),
                                TextButton(
                                  onPressed: _submitting
                                      ? null
                                      : () => _switchMode(
                                          isRegister
                                              ? _AuthMode.login
                                              : _AuthMode.register,
                                        ),
                                  child: Text(
                                    isRegister
                                        ? '已经有账号，去登录'
                                        : (isIOS
                                              ? '第一次使用，创建账户'
                                              : '第一次使用，创建家庭账号'),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        if (_serverNotice != null) ...[
                          const SizedBox(height: AppSpacing.sm),
                          Text(
                            _serverNotice!,
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: t.textMuted),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ServerPill extends StatelessWidget {
  const _ServerPill({
    required this.address,
    required this.busy,
    required this.onEdit,
    required this.onDiscover,
  });

  final String address;
  final bool busy;
  final VoidCallback onEdit;
  final VoidCallback onDiscover;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return LiquidGlass(
      padding: const EdgeInsets.fromLTRB(8, 5, 5, 5),
      borderRadius: BorderRadius.circular(AppRadius.pill),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Tooltip(
            message: '查找同一 Wi-Fi 下的服务器',
            child: IconButton(
              onPressed: busy ? null : onDiscover,
              icon: busy
                  ? LifeLoader(size: 16, strokeWidth: 2, color: t.textMuted)
                  : const Icon(Icons.radar_rounded, size: 18),
            ),
          ),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 170),
            child: Text(
              address.replaceFirst(RegExp(r'^https?://'), ''),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: t.textMuted, fontWeight: FontWeight.w600),
            ),
          ),
          IconButton(
            tooltip: '修改服务器地址',
            onPressed: onEdit,
            icon: const Icon(Icons.tune_rounded, size: 17),
          ),
        ],
      ),
    );
  }
}

class _AppIconBadge extends StatelessWidget {
  const _AppIconBadge({this.size = 26});

  final double size;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(size * 0.24),
      child: Image.asset(
        'assets/branding/app_icon.png',
        width: size,
        height: size,
        filterQuality: FilterQuality.high,
      ),
    );
  }
}

class _AuthBanner extends StatelessWidget {
  const _AuthBanner({
    required this.icon,
    required this.text,
    required this.color,
  });

  final IconData icon;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: AppSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border.all(color: color.withValues(alpha: 0.12)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: AppSpacing.xs),
          Expanded(
            child: Text(
              text,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: color, height: 1.45),
            ),
          ),
        ],
      ),
    );
  }
}

/// The dialog owns its controller so the route's exit animation can finish
/// before the text field is torn down.
class _ServerAddressDialog extends StatefulWidget {
  const _ServerAddressDialog({required this.initial});

  final String initial;

  @override
  State<_ServerAddressDialog> createState() => _ServerAddressDialogState();
}

class _ServerAddressDialogState extends State<_ServerAddressDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initial);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('服务器地址'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        autocorrect: false,
        keyboardType: TextInputType.url,
        decoration: const InputDecoration(
          hintText: '192.168.1.10:8000',
          helperText: '同一家庭的所有设备都连接这个地址',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_controller.text),
          child: const Text('保存'),
        ),
      ],
    );
  }
}
