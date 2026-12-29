import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/app_scaffold.dart';
import '../../../core/layout/window_size_class.dart';
import '../../../core/theme/theme_controller.dart';
import '../../../core/widgets/shiyi_surface_card.dart';
import '../../auth/providers/auth_provider.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authProvider);
    final theme = ref.watch(themeControllerProvider).config;
    final layout = AdaptiveLayoutInfo.of(context);
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return ShiyiWallpaperBackdrop(
      isDark: isDark,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(title: const Text('设置')),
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
                // Profile header
                ShiyiSurfaceCard(
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 26,
                        backgroundColor: scheme.primaryContainer,
                        foregroundColor: scheme.onPrimaryContainer,
                        child: Text(
                          (auth.user?.displayName.isNotEmpty == true
                                  ? auth.user!.displayName.characters.first
                                  : '拾')
                              .toUpperCase(),
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              auth.user?.displayName ?? '未登录',
                              style: Theme.of(context)
                                  .textTheme
                                  .titleMedium
                                  ?.copyWith(fontWeight: FontWeight.w600),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              auth.isPreviewMode
                                  ? '离线外观与自适应布局预览模式'
                                  : '@${auth.user?.username ?? ''} · ${auth.user?.isAdmin == true ? '管理员' : '成员'}',
                              style: TextStyle(
                                fontSize: 13,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                ShiyiSurfaceCard(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Column(
                    children: [
                      ListTile(
                        leading: const Icon(Icons.palette_outlined),
                        title: const Text('外观、主题色与液态玻璃底栏'),
                        subtitle: Text(
                          '${theme.navBarStyle.label} · ${theme.brightnessMode.label} · ${theme.seedColorHex}',
                        ),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () => context.push('/settings/appearance'),
                      ),
                      const Divider(indent: 56),
                      ListTile(
                        leading: const Icon(Icons.verified_user_outlined),
                        title: const Text('账号安全、TOTP 验证与设备管理'),
                        subtitle: Text(
                          auth.user?.totpEnabled == true
                              ? '已开启多重验证'
                              : '支持免费验证器、恢复码与邀请码管理',
                        ),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () => context.push('/settings/security'),
                      ),
                      const Divider(indent: 56),
                      ListTile(
                        leading: const Icon(Icons.smart_toy_outlined),
                        title: const Text('AI 模型与接口（BYOK）'),
                        subtitle: const Text(
                          '配置 Gemini / OpenAI 兼容 Key 及切题/判卷分流模型',
                        ),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () => context.push('/settings/ai'),
                      ),
                      const Divider(indent: 56),
                      ListTile(
                        leading: const Icon(Icons.dns_outlined),
                        title: const Text('当前服务器节点'),
                        subtitle: Text(
                          auth.serverUrl.isEmpty ? '未配置' : auth.serverUrl,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: scheme.error,
                    side: BorderSide(color: scheme.error.withValues(alpha: 0.4)),
                  ),
                  onPressed: () async {
                    await ref.read(authProvider.notifier).logout();
                  },
                  icon: const Icon(Icons.logout_rounded),
                  label: Text(auth.isPreviewMode ? '退出预览并返回登录页' : '退出登录'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
