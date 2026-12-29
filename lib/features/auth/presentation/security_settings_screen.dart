import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../app/app_scaffold.dart';
import '../../../core/layout/window_size_class.dart';
import '../../../core/widgets/shiyi_surface_card.dart';
import '../models/auth_models.dart';
import '../providers/auth_provider.dart';

class SecuritySettingsScreen extends ConsumerStatefulWidget {
  const SecuritySettingsScreen({super.key});

  @override
  ConsumerState<SecuritySettingsScreen> createState() =>
      _SecuritySettingsScreenState();
}

class _SecuritySettingsScreenState
    extends ConsumerState<SecuritySettingsScreen> {
  List<SessionInfo> _sessions = const [];
  List<InviteCodeInfo> _invites = const [];
  List<AdminUserSummary> _users = const [];
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    Future.microtask(_loadSecurityData);
  }

  Future<void> _loadSecurityData() async {
    final auth = ref.read(authProvider);
    if (auth.status != AuthStatus.authenticated) return;
    setState(() => _loading = true);
    try {
      final repo = ref.read(authRepositoryProvider);
      final sessions = await repo.listSessions();
      List<InviteCodeInfo> invites = const [];
      List<AdminUserSummary> users = const [];
      if (auth.user?.isAdmin == true) {
        invites = await repo.listInvites();
        users = await repo.listUsers();
      }
      if (!mounted) return;
      setState(() {
        _sessions = sessions;
        _invites = invites;
        _users = users;
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('加载安全数据失败：$e')),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _startTotpSetup() async {
    try {
      final setup = await ref.read(authRepositoryProvider).setupTotp();
      if (!mounted) return;
      final codeCtrl = TextEditingController();
      final confirmed = await showDialog<List<String>>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => AlertDialog(
          title: const Text('绑定身份验证器（TOTP）'),
          content: SingleChildScrollView(
            child: SizedBox(
              width: 340,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    '使用 Google / Microsoft Authenticator 或 Bitwarden 扫描下方二维码（免费纯离线）：',
                    style: TextStyle(fontSize: 13),
                  ),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: QrImageView(
                      data: setup.otpauthUri,
                      version: QrVersions.auto,
                      size: 180,
                    ),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: setup.secret));
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('已复制手动密钥')),
                      );
                    },
                    icon: const Icon(Icons.copy_rounded, size: 16),
                    label: Text('复制密钥：${setup.secret.substring(0, 8)}...'),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: codeCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: '输入验证器生成的 6 位动态码以确认',
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () async {
                try {
                  final codes = await ref
                      .read(authRepositoryProvider)
                      .confirmTotp(codeCtrl.text);
                  if (ctx.mounted) Navigator.of(ctx).pop(codes);
                } catch (e) {
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(e.toString())),
                    );
                  }
                }
              },
              child: const Text('确认开启'),
            ),
          ],
        ),
      );
      codeCtrl.dispose();
      if (confirmed != null && mounted) {
        await ref.read(authProvider.notifier).refreshProfile();
        await _showRecoveryCodesDialog(confirmed);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString())),
        );
      }
    }
  }

  Future<void> _showRecoveryCodesDialog(List<String> codes) async {
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Text('请务必妥善保存一次性恢复码'),
        content: SizedBox(
          width: 340,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                '这些恢复码仅展示这一次。更换或丢失手机时，可凭恢复码登录或重置密码：',
                style: TextStyle(fontSize: 13),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Theme.of(ctx).colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  children: [
                    for (final c in codes)
                      Text(
                        c,
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontWeight: FontWeight.w600,
                          fontSize: 14,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
        actions: [
          OutlinedButton.icon(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: codes.join('\n')));
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('已复制全部 10 组恢复码')),
              );
            },
            icon: const Icon(Icons.copy_all_rounded, size: 18),
            label: const Text('全部复制'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('我已妥善保存'),
          ),
        ],
      ),
    );
  }

  Future<void> _createInviteCode() async {
    final noteCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('生成小圈子邀请码'),
        content: TextField(
          controller: noteCtrl,
          decoration: const InputDecoration(
            labelText: '备注（如：室友/同学昵称）',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('生成（72 小时有效 / 1 次）'),
          ),
        ],
      ),
    );
    if (ok != true) {
      noteCtrl.dispose();
      return;
    }
    try {
      final inv = await ref
          .read(authRepositoryProvider)
          .createInvite(note: noteCtrl.text.trim());
      noteCtrl.dispose();
      await Clipboard.setData(ClipboardData(text: inv.code));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('已生成并复制邀请码：${inv.code}')),
        );
      }
      await _loadSecurityData();
    } catch (e) {
      noteCtrl.dispose();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString())),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authProvider);
    final user = auth.user;
    final layout = AdaptiveLayoutInfo.of(context);
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return ShiyiWallpaperBackdrop(
      isDark: isDark,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          title: const Text('账号安全与多端设备'),
          actions: [
            if (!auth.isPreviewMode)
              IconButton(
                onPressed: _loading ? null : _loadSecurityData,
                icon: const Icon(Icons.refresh_rounded),
              ),
          ],
        ),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: AdaptiveLayoutInfo.maxSettingsContentWidth,
            ),
            child: ListView(
              padding: EdgeInsets.fromLTRB(
                layout.horizontalPadding,
                8,
                layout.horizontalPadding,
                32,
              ),
              children: [
                if (auth.isPreviewMode)
                  ShiyiSurfaceCard(
                    child: Text(
                      '当前处于离线外观预览模式。登录你的自建服务器后，即可在此绑定免费 TOTP 验证器、保存 10 组恢复码、管理已登录设备及签发小圈子邀请码。',
                      style: TextStyle(color: scheme.onSurfaceVariant),
                    ),
                  )
                else ...[
                  // 1. TOTP MFA Card
                  ShiyiSurfaceCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              user?.totpEnabled == true
                                  ? Icons.verified_user_rounded
                                  : Icons.shield_outlined,
                              color: user?.totpEnabled == true
                                  ? scheme.primary
                                  : scheme.onSurfaceVariant,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                '多重验证（TOTP 动态口令 · 零成本）',
                                style: Theme.of(context)
                                    .textTheme
                                    .titleMedium
                                    ?.copyWith(fontWeight: FontWeight.w600),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          user?.totpEnabled == true
                              ? '已开启多重验证，剩余可用一次性恢复码：${user!.recoveryCodesRemaining} 组。'
                              : '未开启。开启后登录需配合免费身份验证器，并获赠 10 组一次性恢复码防丢机。',
                          style: TextStyle(
                            fontSize: 13.5,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 14),
                        if (user?.totpEnabled != true)
                          FilledButton.icon(
                            onPressed: _startTotpSetup,
                            icon: const Icon(Icons.qr_code_2_rounded),
                            label: const Text('立即绑定验证器'),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // 2. Active Device Sessions
                  ShiyiSurfaceCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                '已登录设备（${_sessions.length}）',
                                style: Theme.of(context)
                                    .textTheme
                                    .titleMedium
                                    ?.copyWith(fontWeight: FontWeight.w600),
                              ),
                            ),
                            if (_sessions.length > 1)
                              TextButton(
                                onPressed: () async {
                                  await ref
                                      .read(authRepositoryProvider)
                                      .revokeOtherSessions();
                                  await _loadSecurityData();
                                },
                                child: const Text('下线其他设备'),
                              ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        for (final s in _sessions)
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: Icon(
                              s.platform.contains('tablet')
                                  ? Icons.tablet_android_rounded
                                  : (s.platform == 'web'
                                      ? Icons.computer_rounded
                                      : Icons.smartphone_rounded),
                            ),
                            title: Row(
                              children: [
                                Text(s.deviceName),
                                if (s.isCurrent) ...[
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: scheme.primaryContainer,
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Text(
                                      '本机',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: scheme.onPrimaryContainer,
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            subtitle: Text('${s.platform} · IP ${s.ipAddress}'),
                            trailing: s.isCurrent
                                ? null
                                : IconButton(
                                    tooltip: '下线该设备',
                                    onPressed: () async {
                                      await ref
                                          .read(authRepositoryProvider)
                                          .revokeSession(s.id);
                                      await _loadSecurityData();
                                    },
                                    icon: const Icon(Icons.logout_rounded),
                                  ),
                          ),
                      ],
                    ),
                  ),

                  // 3. Admin Invite Codes & Reset Tokens
                  if (user?.isAdmin == true) ...[
                    const SizedBox(height: 16),
                    ShiyiSurfaceCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '管理员 · 邀请码与协助重置',
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleMedium
                                      ?.copyWith(fontWeight: FontWeight.w600),
                                ),
                              ),
                              FilledButton.tonalIcon(
                                onPressed: _createInviteCode,
                                icon: const Icon(Icons.add_rounded, size: 18),
                                label: const Text('生成邀请码'),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          for (final inv in _invites.take(8))
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              title: Text(
                                inv.code,
                                style: const TextStyle(
                                  fontFamily: 'monospace',
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              subtitle: Text(
                                '${inv.note.isEmpty ? '无备注' : inv.note} · 已用 ${inv.usedCount}/${inv.maxUses}${inv.isRevoked ? '（已作废）' : ''}',
                              ),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    tooltip: '复制邀请码',
                                    onPressed: () {
                                      Clipboard.setData(
                                        ClipboardData(text: inv.code),
                                      );
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        const SnackBar(content: Text('已复制邀请码')),
                                      );
                                    },
                                    icon: const Icon(Icons.copy_rounded, size: 18),
                                  ),
                                  if (!inv.isRevoked)
                                    IconButton(
                                      tooltip: '作废邀请码',
                                      onPressed: () async {
                                        await ref
                                            .read(authRepositoryProvider)
                                            .revokeInvite(inv.id);
                                        await _loadSecurityData();
                                      },
                                      icon: const Icon(Icons.block_rounded, size: 18),
                                    ),
                                ],
                              ),
                            ),
                          if (_users.length > 1) ...[
                            const Divider(height: 24),
                            Text(
                              '成员列表（忘记密码时可签发 15 分钟重置令牌）',
                              style: TextStyle(
                                fontSize: 12.5,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                            for (final u in _users)
                              if (u.id != user!.id)
                                ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  title: Text('${u.displayName} (@${u.username})'),
                                  trailing: OutlinedButton(
                                    onPressed: () async {
                                      final token = await ref
                                          .read(authRepositoryProvider)
                                          .issueResetToken(u.id);
                                      await Clipboard.setData(
                                        ClipboardData(text: token),
                                      );
                                      if (!context.mounted) return;
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            '已签发并复制 15 分钟重置令牌：$token',
                                          ),
                                        ),
                                      );
                                    },
                                    child: const Text('签发重置令牌'),
                                  ),
                                ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
