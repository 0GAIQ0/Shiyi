import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/app_scaffold.dart';
import '../../../core/layout/window_size_class.dart';
import '../../../core/widgets/shiyi_surface_card.dart';
import '../data/app_updater_platform.dart';
import '../providers/app_update_provider.dart';

class AboutUpdateScreen extends ConsumerStatefulWidget {
  const AboutUpdateScreen({super.key});

  @override
  ConsumerState<AboutUpdateScreen> createState() => _AboutUpdateScreenState();
}

class _AboutUpdateScreenState extends ConsumerState<AboutUpdateScreen> {
  final _mirrorCtrl = TextEditingController();
  bool _mirrorInitialized = false;

  @override
  void dispose() {
    _mirrorCtrl.dispose();
    super.dispose();
  }

  String _formatBytes(int bytes) {
    if (bytes <= 0) return '0 B';
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(0)} KB';
    }
    return '${(bytes / 1024 / 1024).toStringAsFixed(1)} MB';
  }

  Future<void> _copyText(String label, String text) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('已复制 $label')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final update = ref.watch(appUpdateProvider);
    final notifier = ref.read(appUpdateProvider.notifier);
    final layout = AdaptiveLayoutInfo.of(context);
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isAndroid = PlatformAppUpdater.isAndroidNative;

    if (!_mirrorInitialized && update.mirrorPrefix.isNotEmpty) {
      _mirrorCtrl.text = update.mirrorPrefix;
      _mirrorInitialized = true;
    }

    final release = update.latestRelease;
    final progress = update.downloadProgress;
    final pctText = progress != null ? '${(progress * 100).round()}%' : '';

    return ShiyiWallpaperBackdrop(
      isDark: isDark,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(title: const Text('关于与检查更新')),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: AdaptiveLayoutInfo.maxSettingsContentWidth,
            ),
            child: ListView(
              padding: EdgeInsets.fromLTRB(
                layout.horizontalPadding,
                10,
                layout.horizontalPadding,
                36,
              ),
              children: [
                // 1. App Identity Card
                ShiyiSurfaceCard(
                  child: Column(
                    children: [
                      Container(
                        width: 68,
                        height: 68,
                        decoration: BoxDecoration(
                          color: scheme.primaryContainer,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Icon(
                          Icons.auto_stories_rounded,
                          size: 36,
                          color: scheme.onPrimaryContainer,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        '拾遗 Shiyi',
                        style: Theme.of(context)
                            .textTheme
                            .headlineSmall
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: scheme.secondaryContainer,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          'v${update.currentVersion} (Build ${update.currentBuild})',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: scheme.onSecondaryContainer,
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        '面向大学生的纸质卷 AI 判改 · FSRS-5 闪卡 · 只读 Obsidian 知识库',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 13,
                          color: scheme.onSurfaceVariant,
                          height: 1.45,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                // 2. Auto-Update Card
                ShiyiSurfaceCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Icon(
                            update.hasUpdate
                                ? Icons.system_update_rounded
                                : Icons.verified_rounded,
                            color: update.hasUpdate
                                ? scheme.primary
                                : scheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              '应用更新（GitHub Releases）',
                              style: Theme.of(context)
                                  .textTheme
                                  .titleMedium
                                  ?.copyWith(fontWeight: FontWeight.w700),
                            ),
                          ),
                          if (update.hasUpdate && release != null)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: scheme.primary,
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                release.tagName,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: scheme.onPrimary,
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      if (update.statusMessage != null)
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: update.phase == UpdatePhase.error
                                ? scheme.errorContainer.withValues(alpha: 0.7)
                                : update.phase == UpdatePhase.needsPermission
                                    ? scheme.tertiaryContainer
                                        .withValues(alpha: 0.7)
                                    : scheme.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            update.statusMessage!,
                            style: TextStyle(
                              fontSize: 13,
                              color: update.phase == UpdatePhase.error
                                  ? scheme.onErrorContainer
                                  : scheme.onSurface,
                              height: 1.45,
                            ),
                          ),
                        ),
                      if (update.phase == UpdatePhase.downloading) ...[
                        const SizedBox(height: 14),
                        LinearProgressIndicator(value: progress),
                        const SizedBox(height: 6),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              '${_formatBytes(update.receivedBytes)}'
                              '${update.totalBytes > 0 ? ' / ${_formatBytes(update.totalBytes)}' : ''}',
                              style: TextStyle(
                                fontSize: 12,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                            Text(
                              pctText,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: scheme.primary,
                              ),
                            ),
                          ],
                        ),
                      ],
                      if (update.hasUpdate && release != null) ...[
                        const SizedBox(height: 14),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: scheme.surfaceContainerLow,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: scheme.outlineVariant),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      release.title.isEmpty
                                          ? release.tagName
                                          : release.title,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 14,
                                      ),
                                    ),
                                  ),
                                  if (release.apkSizeBytes > 0)
                                    Text(
                                      _formatBytes(release.apkSizeBytes),
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: scheme.onSurfaceVariant,
                                      ),
                                    ),
                                ],
                              ),
                              if (release.body.isNotEmpty) ...[
                                const SizedBox(height: 8),
                                Text(
                                  release.body,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    color: scheme.onSurfaceVariant,
                                    height: 1.5,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 14),
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: [
                          if (update.phase == UpdatePhase.downloading)
                            OutlinedButton.icon(
                              onPressed: notifier.cancelDownload,
                              icon: const Icon(Icons.close_rounded),
                              label: const Text('取消下载'),
                            )
                          else if (update.hasUpdate && release != null) ...[
                            if (update.phase == UpdatePhase.readyToInstall ||
                                update.phase == UpdatePhase.needsPermission)
                              FilledButton.icon(
                                onPressed: notifier.installDownloadedApk,
                                icon: const Icon(Icons.install_mobile_rounded),
                                label: Text('立即安装 ${release.tagName}'),
                              )
                            else
                              FilledButton.icon(
                                onPressed: () => notifier.downloadAndInstall(),
                                icon: Icon(
                                  isAndroid
                                      ? Icons.download_rounded
                                      : Icons.open_in_new_rounded,
                                ),
                                label: Text(
                                  isAndroid
                                      ? '下载并安装 ${release.tagName}'
                                      : '下载 Android APK (${release.tagName})',
                                ),
                              ),
                            if (isAndroid &&
                                (update.phase == UpdatePhase.readyToInstall ||
                                    update.phase ==
                                        UpdatePhase.needsPermission))
                              OutlinedButton.icon(
                                onPressed: () => notifier.downloadAndInstall(
                                  forceRedownload: true,
                                ),
                                icon: const Icon(Icons.refresh_rounded),
                                label: const Text('重新下载'),
                              ),
                          ],
                          if (update.phase != UpdatePhase.downloading)
                            (update.hasUpdate
                                ? OutlinedButton.icon
                                : FilledButton.tonalIcon)(
                              onPressed: update.phase == UpdatePhase.checking
                                  ? null
                                  : () => notifier.checkForUpdates(),
                              icon: update.phase == UpdatePhase.checking
                                  ? const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Icon(Icons.sync_rounded),
                              label: Text(
                                update.phase == UpdatePhase.checking
                                    ? '检查中…'
                                    : '检查更新',
                              ),
                            ),
                        ],
                      ),
                      const Divider(height: 28),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('启动时自动检查新版本'),
                        subtitle: Text(
                          isAndroid
                              ? '发现新版本时在设置角标提醒，不会强制弹窗打扰'
                              : '网页端刷新即自动更新，此选项仅在 Android 客户端生效',
                          style: const TextStyle(fontSize: 12),
                        ),
                        value: update.autoCheckEnabled,
                        onChanged: notifier.setAutoCheckEnabled,
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _mirrorCtrl,
                        decoration: InputDecoration(
                          labelText: 'GitHub 下载加速镜像前缀（可选）',
                          hintText: '留空为 GitHub 直连，例如 https://gh-proxy.com/',
                          suffixIcon: IconButton(
                            tooltip: '保存镜像前缀',
                            icon: const Icon(Icons.check_rounded),
                            onPressed: () async {
                              await notifier.setMirrorPrefix(_mirrorCtrl.text);
                              if (!context.mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    _mirrorCtrl.text.trim().isEmpty
                                        ? '已恢复为 GitHub 官方直连'
                                        : '已保存下载加速镜像前缀',
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                        onSubmitted: (v) async {
                          await notifier.setMirrorPrefix(v);
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('已保存下载配置')),
                          );
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                // 3. About Repository & Tech Stack Card
                ShiyiSurfaceCard(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Column(
                    children: [
                      ListTile(
                        leading: const Icon(Icons.code_rounded),
                        title: const Text('客户端开源仓库'),
                        subtitle: const Text(kShiyiRepoUrl),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: '复制仓库地址',
                              icon: const Icon(Icons.copy_rounded, size: 19),
                              onPressed: () =>
                                  _copyText('仓库地址', kShiyiRepoUrl),
                            ),
                            IconButton(
                              tooltip: '打开仓库',
                              icon: const Icon(
                                Icons.open_in_new_rounded,
                                size: 19,
                              ),
                              onPressed: () => notifier.openUrl(kShiyiRepoUrl),
                            ),
                          ],
                        ),
                      ),
                      const Divider(indent: 56),
                      ListTile(
                        leading: const Icon(Icons.new_releases_outlined),
                        title: const Text('查看历史发行版（Releases）'),
                        subtitle: const Text('浏览全部版本更新日志与 APK 安装包'),
                        trailing: const Icon(Icons.open_in_new_rounded, size: 19),
                        onTap: () => notifier.openUrl(kShiyiReleasesUrl),
                      ),
                      const Divider(indent: 56),
                      const ListTile(
                        leading: Icon(Icons.shield_outlined),
                        title: Text('隐私与数据隔离承诺'),
                        subtitle: Text(
                          '自建服务端按账号隔离存储，Obsidian LiveSync 严格只读 GET 同步，BYOK 模型密钥 AES-256-GCM 加密。',
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
