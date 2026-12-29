import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/app_scaffold.dart';
import '../../../core/layout/window_size_class.dart';
import '../../../core/widgets/shiyi_surface_card.dart';
import '../../auth/providers/auth_provider.dart';
import '../../exams/providers/exams_provider.dart';

class AiSettingsScreen extends ConsumerStatefulWidget {
  const AiSettingsScreen({super.key});

  @override
  ConsumerState<AiSettingsScreen> createState() => _AiSettingsScreenState();
}

class _AiSettingsScreenState extends ConsumerState<AiSettingsScreen> {
  Future<void> _showAddProviderDialog() async {
    final nameCtrl = TextEditingController(text: '我的 Gemini 模型');
    final baseUrlCtrl = TextEditingController(
      text: 'https://generativelanguage.googleapis.com',
    );
    final keyCtrl = TextEditingController();
    final cropModelCtrl = TextEditingController(text: 'gemini-2.5-flash');
    final gradeModelCtrl = TextEditingController(text: 'gemini-2.5-pro');
    final cardModelCtrl = TextEditingController(text: 'gemini-2.5-flash');
    String protocol = 'gemini';
    bool isDefault = true;
    bool isShared = false;
    final isAdmin = ref.read(authProvider).user?.isAdmin == true;

    void applyPreset(String preset) {
      if (preset == 'gemini') {
        protocol = 'gemini';
        nameCtrl.text = 'Google Gemini 官方';
        baseUrlCtrl.text = 'https://generativelanguage.googleapis.com';
        cropModelCtrl.text = 'gemini-2.5-flash';
        gradeModelCtrl.text = 'gemini-2.5-pro';
        cardModelCtrl.text = 'gemini-2.5-flash';
      } else if (preset == 'openai') {
        protocol = 'openai';
        nameCtrl.text = 'OpenAI 兼容网关';
        baseUrlCtrl.text = 'https://api.openai.com/v1';
        cropModelCtrl.text = 'gpt-4o-mini';
        gradeModelCtrl.text = 'gpt-4o';
        cardModelCtrl.text = 'gpt-4o-mini';
      } else if (preset == 'openrouter') {
        protocol = 'openai';
        nameCtrl.text = 'OpenRouter 多模型';
        baseUrlCtrl.text = 'https://openrouter.ai/api/v1';
        cropModelCtrl.text = 'google/gemini-2.5-flash';
        gradeModelCtrl.text = 'google/gemini-2.5-pro';
        cardModelCtrl.text = 'google/gemini-2.5-flash';
      }
    }

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('添加 BYOK AI 模型接口'),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      ActionChip(
                        label: const Text('Gemini 官方模板'),
                        onPressed: () => setLocal(() => applyPreset('gemini')),
                      ),
                      ActionChip(
                        label: const Text('OpenAI / 兼容中转'),
                        onPressed: () => setLocal(() => applyPreset('openai')),
                      ),
                      ActionChip(
                        label: const Text('OpenRouter 模板'),
                        onPressed: () =>
                            setLocal(() => applyPreset('openrouter')),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: nameCtrl,
                    decoration: const InputDecoration(labelText: '配置名称'),
                  ),
                  const SizedBox(height: 10),
                  SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(value: 'gemini', label: Text('Gemini 原生')),
                      ButtonSegment(
                        value: 'openai',
                        label: Text('OpenAI 兼容接口'),
                      ),
                    ],
                    selected: {protocol},
                    onSelectionChanged: (s) =>
                        setLocal(() => protocol = s.first),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: baseUrlCtrl,
                    decoration: const InputDecoration(
                      labelText: 'API Base URL',
                      hintText: 'https://api.openai.com/v1',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: keyCtrl,
                    obscureText: true,
                    decoration: const InputDecoration(
                      labelText: 'API Key（服务端 AES-256-GCM 加密存储）',
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    '按任务分流模型（轻重分离，节省 Token 成本）',
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: cropModelCtrl,
                    decoration: const InputDecoration(
                      labelText: '智能切题模型 (crop)',
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: gradeModelCtrl,
                    decoration: const InputDecoration(
                      labelText: '手写分步判卷模型 (grade，建议多模态强推理模型)',
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: cardModelCtrl,
                    decoration: const InputDecoration(
                      labelText: '闪卡提炼模型 (flashcard)',
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 10),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('设为默认模型配置'),
                    value: isDefault,
                    onChanged: (v) => setLocal(() => isDefault = v),
                  ),
                  if (isAdmin)
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('向小圈子成员共享此接口'),
                      subtitle: const Text('开启后，未填自己 Key 的好友也可使用'),
                      value: isShared,
                      onChanged: (v) => setLocal(() => isShared = v),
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
                if (nameCtrl.text.trim().isEmpty ||
                    baseUrlCtrl.text.trim().isEmpty ||
                    keyCtrl.text.trim().isEmpty) {
                  return;
                }
                final ok =
                    await ref.read(aiProvidersProvider.notifier).addProvider(
                          name: nameCtrl.text.trim(),
                          protocol: protocol,
                          baseUrl: baseUrlCtrl.text.trim(),
                          apiKey: keyCtrl.text.trim(),
                          modelRouting: {
                            'crop': cropModelCtrl.text.trim(),
                            'grade': gradeModelCtrl.text.trim(),
                            'flashcard': cardModelCtrl.text.trim(),
                          },
                          isDefault: isDefault,
                          isShared: isShared,
                        );
                if (ok && ctx.mounted) Navigator.of(ctx).pop();
              },
              child: const Text('加密保存'),
            ),
          ],
        ),
      ),
    );

    nameCtrl.dispose();
    baseUrlCtrl.dispose();
    keyCtrl.dispose();
    cropModelCtrl.dispose();
    gradeModelCtrl.dispose();
    cardModelCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final layout = AdaptiveLayoutInfo.of(context);
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final state = ref.watch(aiProvidersProvider);
    final isPreview = ref.watch(authProvider).isPreviewMode;

    return ShiyiWallpaperBackdrop(
      isDark: isDark,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          title: const Text('AI 模型与接口（BYOK）'),
          actions: [
            FilledButton.tonalIcon(
              onPressed: isPreview ? null : _showAddProviderDialog,
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('添加接口'),
            ),
            const SizedBox(width: 12),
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
                10,
                layout.horizontalPadding,
                32,
              ),
              children: [
                ShiyiSurfaceCard(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.key_outlined, color: scheme.primary),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          '拾遗采用 BYOK（自带密钥）模式，所有 API Key 均在服务端使用 AES-256-GCM 加密存储，不会明文回传客户端。你可以同时接入 Gemini 官方或任意 OpenAI 兼容网关，并为「切题」「判卷」「转闪卡」分别指定最划算的模型。',
                          style: TextStyle(
                            fontSize: 13,
                            color: scheme.onSurfaceVariant,
                            height: 1.5,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (state.testResultMessage != null) ...[
                  const SizedBox(height: 12),
                  ShiyiSurfaceCard(
                    padding: const EdgeInsets.all(14),
                    child: Text(
                      state.testResultMessage!,
                      style: const TextStyle(fontSize: 13),
                    ),
                  ),
                ],
                if (state.errorMessage != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: scheme.errorContainer,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Text(
                      state.errorMessage!,
                      style: TextStyle(color: scheme.onErrorContainer),
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                if (state.loading && state.providers.isEmpty)
                  const Center(child: CircularProgressIndicator())
                else if (state.providers.isEmpty)
                  ShiyiSurfaceCard(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      children: [
                        Icon(Icons.smart_toy_outlined,
                            size: 40, color: scheme.primary),
                        const SizedBox(height: 10),
                        const Text(
                          '尚未配置任何 AI 模型接口',
                          style: TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '配置完成后即可在「刷题」模块启用 VLM 智能切题、手写作答分步判卷与追问解答。',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 13,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 14),
                        FilledButton.icon(
                          onPressed: isPreview ? null : _showAddProviderDialog,
                          icon: const Icon(Icons.add_rounded),
                          label: const Text('立即配置 BYOK Key'),
                        ),
                      ],
                    ),
                  )
                else
                  for (final p in state.providers) ...[
                    ShiyiSurfaceCard(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  p.name,
                                  style: const TextStyle(
                                    fontSize: 15.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              if (p.isDefault)
                                Chip(
                                  visualDensity: VisualDensity.compact,
                                  label: const Text('默认',
                                      style: TextStyle(fontSize: 11)),
                                ),
                              if (p.isShared) ...[
                                const SizedBox(width: 6),
                                Chip(
                                  visualDensity: VisualDensity.compact,
                                  label: const Text('小圈子共享',
                                      style: TextStyle(fontSize: 11)),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            '协议：${p.protocol.toUpperCase()} · Key：${p.apiKeyHint}',
                            style: TextStyle(
                              fontSize: 12.5,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                          Text(
                            p.baseUrl,
                            style: TextStyle(
                              fontSize: 12,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              Chip(
                                visualDensity: VisualDensity.compact,
                                label: Text(
                                  '切题: ${p.modelRouting['crop'] ?? '-'}',
                                  style: const TextStyle(fontSize: 11.5),
                                ),
                              ),
                              Chip(
                                visualDensity: VisualDensity.compact,
                                label: Text(
                                  '判卷: ${p.modelRouting['grade'] ?? '-'}',
                                  style: const TextStyle(fontSize: 11.5),
                                ),
                              ),
                              Chip(
                                visualDensity: VisualDensity.compact,
                                label: Text(
                                  '闪卡: ${p.modelRouting['flashcard'] ?? '-'}',
                                  style: const TextStyle(fontSize: 11.5),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              FilledButton.tonalIcon(
                                onPressed: (isPreview || state.testingId == p.id)
                                    ? null
                                    : () => ref
                                        .read(aiProvidersProvider.notifier)
                                        .testProvider(p.id),
                                icon: state.testingId == p.id
                                    ? const SizedBox(
                                        width: 14,
                                        height: 14,
                                        child: CircularProgressIndicator(
                                            strokeWidth: 2),
                                      )
                                    : const Icon(Icons.network_check_rounded,
                                        size: 16),
                                label: const Text('测试连通性'),
                              ),
                              const Spacer(),
                              if (p.isOwner && !isPreview)
                                IconButton(
                                  tooltip: '删除配置',
                                  onPressed: () => ref
                                      .read(aiProvidersProvider.notifier)
                                      .deleteProvider(p.id),
                                  icon: Icon(Icons.delete_outline,
                                      color: scheme.error),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
