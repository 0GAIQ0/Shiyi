import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/layout/window_size_class.dart';
import '../../../core/widgets/shiyi_surface_card.dart';
import '../models/auth_models.dart';
import '../providers/auth_provider.dart';

enum _AuthTab { login, register }

class AuthScreen extends ConsumerStatefulWidget {
  const AuthScreen({super.key});

  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends ConsumerState<AuthScreen> {
  _AuthTab _tab = _AuthTab.login;
  bool _obscurePassword = true;
  bool _useRecoveryForMfa = false;
  bool _checkingServer = false;
  String? _serverStatusMsg;
  BootstrapStatus? _bootstrapStatus;

  final _serverCtrl = TextEditingController();
  final _usernameCtrl = TextEditingController();
  final _displayNameCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _inviteCtrl = TextEditingController();
  final _mfaCodeCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    Future.microtask(() async {
      final saved = await ref.read(localStorageProvider).getServerUrl();
      if (!mounted) return;
      _serverCtrl.text = saved;
    });
  }

  @override
  void dispose() {
    _serverCtrl.dispose();
    _usernameCtrl.dispose();
    _displayNameCtrl.dispose();
    _passwordCtrl.dispose();
    _inviteCtrl.dispose();
    _mfaCodeCtrl.dispose();
    super.dispose();
  }

  Future<void> _testServer() async {
    final url = _serverCtrl.text.trim();
    if (url.isEmpty) return;
    setState(() {
      _checkingServer = true;
      _serverStatusMsg = null;
    });
    await ref.read(authProvider.notifier).setServerUrl(url);
    try {
      final repo = ref.read(authRepositoryProvider);
      await repo.checkHealth();
      final boot = await repo.getBootstrapStatus();
      if (!mounted) return;
      setState(() {
        _bootstrapStatus = boot;
        _serverStatusMsg = boot.needsBootstrap
            ? '连接成功 · 尚未初始化管理员，可直接注册首位管理员账号'
            : '连接成功 · 服务器在线（邀请制注册）';
        if (boot.needsBootstrap) {
          _tab = _AuthTab.register;
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _serverStatusMsg = '连接失败：$e';
      });
    } finally {
      if (mounted) setState(() => _checkingServer = false);
    }
  }

  Future<void> _submitCredentials() async {
    await ref.read(authProvider.notifier).setServerUrl(_serverCtrl.text.trim());
    final notifier = ref.read(authProvider.notifier);
    if (_tab == _AuthTab.login) {
      await notifier.login(
        username: _usernameCtrl.text,
        password: _passwordCtrl.text,
      );
    } else {
      await notifier.register(
        username: _usernameCtrl.text,
        password: _passwordCtrl.text,
        displayName: _displayNameCtrl.text,
        inviteCode: _inviteCtrl.text,
      );
    }
  }

  Future<void> _submitMfa() async {
    final notifier = ref.read(authProvider.notifier);
    if (_useRecoveryForMfa) {
      await notifier.submitMfa(recoveryCode: _mfaCodeCtrl.text);
    } else {
      await notifier.submitMfa(totpCode: _mfaCodeCtrl.text);
    }
  }

  Future<void> _showPasswordResetDialog() async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => _ZeroEmailResetDialog(
        initialUsername: _usernameCtrl.text.trim(),
        serverUrl: _serverCtrl.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authProvider);
    final layout = AdaptiveLayoutInfo.of(context);
    final scheme = Theme.of(context).colorScheme;

    final formCard = ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 460),
      child: ShiyiSurfaceCard(
        padding: const EdgeInsets.all(24),
        child: auth.status == AuthStatus.mfaRequired
            ? _buildMfaForm(auth, scheme)
            : _buildMainAuthForm(auth, scheme),
      ),
    );

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: EdgeInsets.all(layout.horizontalPadding),
            child: layout.isLandscapeWide
                ? ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 960),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(child: _buildBrandHero(context, scheme)),
                        const SizedBox(width: 48),
                        Expanded(child: formCard),
                      ],
                    ),
                  )
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _buildBrandHero(context, scheme, compact: true),
                      const SizedBox(height: 24),
                      formCard,
                    ],
                  ),
          ),
        ),
      ),
    );
  }

  Widget _buildBrandHero(
    BuildContext context,
    ColorScheme scheme, {
    bool compact = false,
  }) {
    return Column(
      crossAxisAlignment:
          compact ? CrossAxisAlignment.center : CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: compact ? 56 : 68,
          height: compact ? 56 : 68,
          decoration: BoxDecoration(
            color: scheme.primaryContainer,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Icon(
            Icons.auto_stories_rounded,
            size: compact ? 30 : 36,
            color: scheme.onPrimaryContainer,
          ),
        ),
        const SizedBox(height: 16),
        Text(
          '拾遗 Shiyi',
          style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                fontWeight: FontWeight.w700,
                letterSpacing: -0.5,
              ),
        ),
        const SizedBox(height: 8),
        Text(
          '闪卡复习 · 纸质试卷 AI 判卷 · Obsidian 笔记查阅',
          textAlign: compact ? TextAlign.center : TextAlign.start,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
        ),
      ],
    );
  }

  Widget _buildMainAuthForm(AuthState auth, ColorScheme scheme) {
    final bool needsBootstrap = _bootstrapStatus?.needsBootstrap ?? false;
    final bool requireBootCode =
        _bootstrapStatus?.bootstrapCodeRequired ?? false;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        // Server URL config row
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _serverCtrl,
                decoration: const InputDecoration(
                  labelText: '自建服务器地址（HTTPS）',
                  hintText: 'https://shiyi.yourdomain.com',
                  prefixIcon: Icon(Icons.dns_outlined, size: 20),
                ),
                keyboardType: TextInputType.url,
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filledTonal(
              tooltip: '测试服务器连通性',
              onPressed: _checkingServer ? null : _testServer,
              icon: _checkingServer
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.network_check_rounded),
            ),
          ],
        ),
        if (_serverStatusMsg != null) ...[
          const SizedBox(height: 8),
          Text(
            _serverStatusMsg!,
            style: TextStyle(
              fontSize: 12.5,
              color: _serverStatusMsg!.startsWith('连接成功')
                  ? scheme.primary
                  : scheme.error,
            ),
          ),
        ],
        const SizedBox(height: 18),
        SegmentedButton<_AuthTab>(
          segments: [
            const ButtonSegment(value: _AuthTab.login, label: Text('登录')),
            ButtonSegment(
              value: _AuthTab.register,
              label: Text(needsBootstrap ? '初始化管理员' : '邀请注册'),
            ),
          ],
          selected: {_tab},
          onSelectionChanged: (s) => setState(() => _tab = s.first),
        ),
        const SizedBox(height: 18),
        TextField(
          controller: _usernameCtrl,
          decoration: const InputDecoration(
            labelText: '用户名',
            prefixIcon: Icon(Icons.person_outline_rounded),
          ),
          textInputAction: TextInputAction.next,
        ),
        if (_tab == _AuthTab.register) ...[
          const SizedBox(height: 12),
          TextField(
            controller: _displayNameCtrl,
            decoration: const InputDecoration(
              labelText: '昵称（可选）',
              prefixIcon: Icon(Icons.badge_outlined),
            ),
            textInputAction: TextInputAction.next,
          ),
        ],
        const SizedBox(height: 12),
        TextField(
          controller: _passwordCtrl,
          obscureText: _obscurePassword,
          decoration: InputDecoration(
            labelText: '密码',
            helperText:
                _tab == _AuthTab.register ? '至少 10 位，包含大小写/数字/符号中至少 3 类' : null,
            prefixIcon: const Icon(Icons.lock_outline_rounded),
            suffixIcon: IconButton(
              onPressed: () =>
                  setState(() => _obscurePassword = !_obscurePassword),
              icon: Icon(
                _obscurePassword
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined,
              ),
            ),
          ),
          onSubmitted: (_) {
            if (_tab == _AuthTab.login) _submitCredentials();
          },
        ),
        if (_tab == _AuthTab.register && (!needsBootstrap || requireBootCode)) ...[
          const SizedBox(height: 12),
          TextField(
            controller: _inviteCtrl,
            decoration: InputDecoration(
              labelText: needsBootstrap ? '初始化邀请码' : '邀请码',
              hintText: 'SY-XXXX-XXXX-XXXX',
              prefixIcon: const Icon(Icons.confirmation_number_outlined),
            ),
          ),
        ],
        if (auth.errorMessage != null) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: scheme.errorContainer,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              auth.errorMessage!,
              style: TextStyle(color: scheme.onErrorContainer, fontSize: 13),
            ),
          ),
        ],
        const SizedBox(height: 18),
        FilledButton(
          onPressed: auth.isBusy ? null : _submitCredentials,
          child: auth.isBusy
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(
                  _tab == _AuthTab.login
                      ? '登录拾遗'
                      : (needsBootstrap ? '创建管理员账号' : '完成注册'),
                ),
        ),
        const SizedBox(height: 10),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            TextButton(
              onPressed: _showPasswordResetDialog,
              child: const Text('忘记密码？'),
            ),
            TextButton.icon(
              onPressed: () =>
                  ref.read(authProvider.notifier).enterLocalPreviewMode(),
              icon: const Icon(Icons.palette_outlined, size: 18),
              label: const Text('离线外观预览'),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildMfaForm(AuthState auth, ColorScheme scheme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Icon(Icons.verified_user_outlined, color: scheme.primary),
            const SizedBox(width: 8),
            Text(
              '多重身份验证',
              style: Theme.of(context)
                  .textTheme
                  .titleLarge
                  ?.copyWith(fontWeight: FontWeight.w600),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          _useRecoveryForMfa
              ? '输入此前保存的 8 位一次性恢复码（使用后自动失效）。'
              : '请打开手机上的身份验证器（Google / Microsoft Authenticator），输入 6 位动态码。',
          style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 13.5),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _mfaCodeCtrl,
          autofocus: true,
          decoration: InputDecoration(
            labelText: _useRecoveryForMfa ? '一次性恢复码（XXXX-XXXX）' : '6 位动态验证码',
            prefixIcon: const Icon(Icons.pin_outlined),
          ),
          keyboardType: _useRecoveryForMfa
              ? TextInputType.text
              : TextInputType.number,
          onSubmitted: (_) => _submitMfa(),
        ),
        if (auth.errorMessage != null) ...[
          const SizedBox(height: 12),
          Text(auth.errorMessage!, style: TextStyle(color: scheme.error)),
        ],
        const SizedBox(height: 18),
        FilledButton(
          onPressed: auth.isBusy ? null : _submitMfa,
          child: const Text('验证并登录'),
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            TextButton(
              onPressed: () {
                _mfaCodeCtrl.clear();
                setState(() => _useRecoveryForMfa = !_useRecoveryForMfa);
              },
              child: Text(
                _useRecoveryForMfa ? '改用 6 位动态码' : '手机不在身边？用恢复码',
              ),
            ),
            TextButton(
              onPressed: () {
                _mfaCodeCtrl.clear();
                ref.read(authProvider.notifier).cancelMfa();
              },
              child: const Text('返回'),
            ),
          ],
        ),
      ],
    );
  }
}

class _ZeroEmailResetDialog extends ConsumerStatefulWidget {
  const _ZeroEmailResetDialog({
    required this.initialUsername,
    required this.serverUrl,
  });

  final String initialUsername;
  final String serverUrl;

  @override
  ConsumerState<_ZeroEmailResetDialog> createState() =>
      _ZeroEmailResetDialogState();
}

class _ZeroEmailResetDialogState extends ConsumerState<_ZeroEmailResetDialog> {
  bool _adminTokenMode = false;
  bool _submitting = false;
  String? _error;

  late final _userCtrl = TextEditingController(text: widget.initialUsername);
  final _totpCtrl = TextEditingController();
  final _recoveryCtrl = TextEditingController();
  final _tokenCtrl = TextEditingController();
  final _newPassCtrl = TextEditingController();

  @override
  void dispose() {
    _userCtrl.dispose();
    _totpCtrl.dispose();
    _recoveryCtrl.dispose();
    _tokenCtrl.dispose();
    _newPassCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      await ref.read(authProvider.notifier).setServerUrl(widget.serverUrl);
      final repo = ref.read(authRepositoryProvider);
      if (_adminTokenMode) {
        await repo.resetPasswordWithToken(
          username: _userCtrl.text,
          resetToken: _tokenCtrl.text,
          newPassword: _newPassCtrl.text,
        );
      } else {
        await repo.resetPasswordSelf(
          username: _userCtrl.text,
          totpCode: _totpCtrl.text,
          recoveryCode: _recoveryCtrl.text,
          newPassword: _newPassCtrl.text,
        );
      }
      if (!mounted) return;
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('密码已重置，请使用新密码登录')),
      );
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('无短信/无邮件找回密码'),
      content: SingleChildScrollView(
        child: SizedBox(
          width: 380,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(value: false, label: Text('自助（验证器+恢复码）')),
                  ButtonSegment(value: true, label: Text('管理员令牌')),
                ],
                selected: {_adminTokenMode},
                onSelectionChanged: (s) =>
                    setState(() => _adminTokenMode = s.first),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _userCtrl,
                decoration: const InputDecoration(labelText: '用户名'),
              ),
              const SizedBox(height: 10),
              if (!_adminTokenMode) ...[
                TextField(
                  controller: _totpCtrl,
                  decoration: const InputDecoration(labelText: '6 位 TOTP 动态码'),
                  keyboardType: TextInputType.number,
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _recoveryCtrl,
                  decoration:
                      const InputDecoration(labelText: '一次性恢复码（XXXX-XXXX）'),
                ),
              ] else
                TextField(
                  controller: _tokenCtrl,
                  decoration: const InputDecoration(
                    labelText: '管理员签发的 15 分钟重置令牌',
                    hintText: 'RST-XXXX-XXXX-XXXX-XXXX',
                  ),
                ),
              const SizedBox(height: 10),
              TextField(
                controller: _newPassCtrl,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: '新强密码（至少 10 位，含 3 类字符）',
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(
                  _error!,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.error,
                    fontSize: 13,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _submitting ? null : () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: _submitting ? null : _submit,
          child: const Text('确认重置'),
        ),
      ],
    );
  }
}
