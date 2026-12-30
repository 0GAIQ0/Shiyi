import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/app_scaffold.dart';
import '../../../core/layout/window_size_class.dart';
import '../../../core/widgets/shiyi_surface_card.dart';
import '../../auth/providers/auth_provider.dart';
import '../../exams/models/exam_models.dart';
import '../../exams/providers/exams_provider.dart';

class AiSettingsScreen extends ConsumerStatefulWidget {
  const AiSettingsScreen({super.key});

  @override
  ConsumerState<AiSettingsScreen> createState() => _AiSettingsScreenState();
}

class _AiSettingsScreenState extends ConsumerState<AiSettingsScreen> {
  Future<void> _showProviderDialog({AiProviderModel? existing}) async {
    final isEditing = existing != null;
    final nameCtrl = TextEditingController(
      text: existing?.name ?? 'DeepSeek',
    );
    final baseUrlCtrl = TextEditingController(
      text: existing?.baseUrl ?? 'https://api.deepseek.com',
    );
    final keyCtrl = TextEditingController();
    final cropModelCtrl = TextEditingController(
      text: existing?.modelRouting['crop'] ?? '',
    );
    final gradeModelCtrl = TextEditingController(
      text: existing?.modelRouting['grade'] ?? '',
    );
    final cardModelCtrl = TextEditingController(
      text: existing?.modelRouting['flashcard'] ?? '',
    );

    String protocol = existing?.protocol ?? 'openai';
    bool isDefault = existing?.isDefault ?? true;
    bool isShared = existing?.isShared ?? false;
    List<String> fetchedModels = List<String>.from(
      existing?.availableModels ?? const [],
    );
    bool probing = false;
    bool? probeOk;
    String? probeMessage;
    bool saving = false;
    final isAdmin = ref.read(authProvider).user?.isAdmin == true;

    void applyPreset(String preset) {
      probeOk = null;
      probeMessage = null;
      fetchedModels = [];
      cropModelCtrl.clear();
      gradeModelCtrl.clear();
      cardModelCtrl.clear();
      if (preset == 'deepseek') {
        protocol = 'openai';
        nameCtrl.text = 'DeepSeek 官方';
        baseUrlCtrl.text = 'https://api.deepseek.com';
      } else if (preset == 'gemini') {
        protocol = 'gemini';
        nameCtrl.text = 'Google Gemini 官方';
        baseUrlCtrl.text = 'https://generativelanguage.googleapis.com';
      } else if (preset == 'openai') {
        protocol = 'openai';
        nameCtrl.text = 'OpenAI 兼容中转';
        baseUrlCtrl.text = 'https://api.openai.com/v1';
      } else if (preset == 'siliconflow') {
        protocol = 'openai';
        nameCtrl.text = '硅基流动 SiliconFlow';
        baseUrlCtrl.text = 'https://api.siliconflow.cn/v1';
      } else if (preset == 'dashscope') {
        protocol = 'openai';
        nameCtrl.text = '阿里云百炼 (Qwen)';
        baseUrlCtrl.text = 'https://dashscope.aliyuncs.com/compatible-mode/v1';
      } else if (preset == 'openrouter') {
        protocol = 'openai';
        nameCtrl.text = 'OpenRouter';
        baseUrlCtrl.text = 'https://openrouter.ai/api/v1';
      }
    }

    Future<void> runProbe(void Function(void Function()) setLocal) async {
      final url = baseUrlCtrl.text.trim();
      final key = keyCtrl.text.trim();
      if (url.isEmpty) {
        setLocal(() {
          probeOk = false;
          probeMessage = '请先填写 API Base URL';
        });
        return;
      }
      if (!isEditing && key.isEmpty) {
        setLocal(() {
          probeOk = false;
          probeMessage = '请先填写 API Key';
        });
        return;
      }
      setLocal(() {
        probing = true;
        probeMessage = '正在测试连通性并拉取可用模型列表…';
        probeOk = null;
      });
      final res = await ref.read(aiProvidersProvider.notifier).probeProvider(
            protocol: protocol,
            baseUrl: url,
            apiKey: key,
            providerId: existing?.id,
          );
      setLocal(() {
        probing = false;
        probeOk = res.ok;
        probeMessage = res.message;
        if (res.ok && res.models.isNotEmpty) {
          fetchedModels = res.models;
          final bestVision = pickPreferredVisionModel(
            res.models,
            protocol: protocol,
          );
          final fallback = bestVision.isNotEmpty ? bestVision : res.models.first;
          if (cropModelCtrl.text.trim().isEmpty ||
              !res.models.contains(cropModelCtrl.text.trim()) ||
              classifyModelVision(cropModelCtrl.text.trim(), protocol: protocol) !=
                  ModelVisionSupport.vision) {
            cropModelCtrl.text = fallback;
          }
          if (gradeModelCtrl.text.trim().isEmpty ||
              !res.models.contains(gradeModelCtrl.text.trim()) ||
              classifyModelVision(gradeModelCtrl.text.trim(), protocol: protocol) !=
                  ModelVisionSupport.vision) {
            gradeModelCtrl.text = fallback;
          }
          if (cardModelCtrl.text.trim().isEmpty ||
              !res.models.contains(cardModelCtrl.text.trim())) {
            cardModelCtrl.text = fallback;
          }
        }
      });
    }

    Widget buildModelField({
      required String label,
      required TextEditingController ctrl,
      required void Function(void Function()) setLocal,
    }) {
      if (fetchedModels.isEmpty) {
        return TextField(
          controller: ctrl,
          decoration: InputDecoration(
            labelText: label,
            hintText: '可留空，先拉取模型列表或稍后在判卷页选择',
            isDense: true,
          ),
        );
      }
      final current = ctrl.text.trim();
      final sortedFetched = List<String>.from(fetchedModels)
        ..sort((a, b) {
          int score(String m) => switch (classifyModelVision(m, protocol: protocol)) {
                ModelVisionSupport.vision => 0,
                ModelVisionSupport.unknown => 1,
                ModelVisionSupport.textOnly => 2,
                ModelVisionSupport.nonChat => 3,
              };
          final s = score(a).compareTo(score(b));
          return s != 0 ? s : a.compareTo(b);
        });
      final options = <String>[
        if (current.isNotEmpty && !sortedFetched.contains(current)) current,
        ...sortedFetched.where(
          (m) =>
              m == current ||
              classifyModelVision(m, protocol: protocol) !=
                  ModelVisionSupport.nonChat,
        ),
      ];
      final selectedVal =
          options.contains(current) ? current : options.first;
      String badgeFor(String m) => switch (classifyModelVision(m, protocol: protocol)) {
            ModelVisionSupport.vision => '👁️ 识图 · $m',
            ModelVisionSupport.textOnly => '📝 纯文本 · $m',
            _ => m,
          };
      return DropdownButtonFormField<String>(
        initialValue: selectedVal,
        isExpanded: true,
        decoration: InputDecoration(
          labelText: label,
          isDense: true,
        ),
        items: [
          for (final m in options)
            DropdownMenuItem(
              value: m,
              child: Text(badgeFor(m), overflow: TextOverflow.ellipsis),
            ),
        ],
        onChanged: (v) {
          if (v != null) {
            setLocal(() => ctrl.text = v);
          }
        },
      );
    }

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) {
          final scheme = Theme.of(ctx).colorScheme;
          return AlertDialog(
            title: Text(isEditing ? '编辑 AI 模型接口' : '添加 BYOK AI 模型接口'),
            content: SizedBox(
              width: 540,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (!isEditing) ...[
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          ActionChip(
                            label: const Text('DeepSeek'),
                            onPressed: () =>
                                setLocal(() => applyPreset('deepseek')),
                          ),
                          ActionChip(
                            label: const Text('Gemini 官方'),
                            onPressed: () =>
                                setLocal(() => applyPreset('gemini')),
                          ),
                          ActionChip(
                            label: const Text('OpenAI / 中转'),
                            onPressed: () =>
                                setLocal(() => applyPreset('openai')),
                          ),
                          ActionChip(
                            label: const Text('硅基流动'),
                            onPressed: () =>
                                setLocal(() => applyPreset('siliconflow')),
                          ),
                          ActionChip(
                            label: const Text('阿里云百炼'),
                            onPressed: () =>
                                setLocal(() => applyPreset('dashscope')),
                          ),
                          ActionChip(
                            label: const Text('OpenRouter'),
                            onPressed: () =>
                                setLocal(() => applyPreset('openrouter')),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                    ],
                    Text(
                      '第 1 步：填写接口地址与密钥，先测试连通并拉取模型',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: scheme.primary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: nameCtrl,
                      decoration: const InputDecoration(
                        labelText: '配置名称',
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 10),
                    SegmentedButton<String>(
                      segments: const [
                        ButtonSegment(
                          value: 'openai',
                          label: Text('OpenAI 兼容接口'),
                        ),
                        ButtonSegment(
                          value: 'gemini',
                          label: Text('Gemini 原生'),
                        ),
                      ],
                      selected: {protocol},
                      onSelectionChanged: (s) => setLocal(() {
                        final next = s.first;
                        if (next == protocol) return;
                        protocol = next;
                        probeOk = null;
                        probeMessage = null;
                        if (next == 'gemini' &&
                            baseUrlCtrl.text.contains('api.openai.com')) {
                          baseUrlCtrl.text =
                              'https://generativelanguage.googleapis.com';
                        } else if (next == 'openai' &&
                            baseUrlCtrl.text
                                .contains('generativelanguage.googleapis.com')) {
                          baseUrlCtrl.text = 'https://api.openai.com/v1';
                        }
                      }),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: baseUrlCtrl,
                      decoration: InputDecoration(
                        labelText: 'API Base URL',
                        hintText: protocol == 'gemini'
                            ? 'https://generativelanguage.googleapis.com'
                            : 'https://api.deepseek.com（带或不带 /v1 均可）',
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: keyCtrl,
                      obscureText: true,
                      decoration: InputDecoration(
                        labelText: isEditing
                            ? '新 API Key（留空保持原密钥 ${existing.apiKeyHint}）'
                            : 'API Key（服务端 AES-256-GCM 加密存储）',
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 12),
                    FilledButton.tonalIcon(
                      onPressed: probing ? null : () => runProbe(setLocal),
                      icon: probing
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.radar_rounded, size: 18),
                      label: Text(
                        probing ? '正在连通测试并拉取模型…' : '测试连通性并拉取模型列表',
                      ),
                    ),
                    if (probeMessage != null) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: probeOk == true
                              ? scheme.primaryContainer.withValues(alpha: 0.55)
                              : probeOk == false
                                  ? scheme.errorContainer
                                  : scheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          probeMessage!,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: probeOk == false
                                ? scheme.onErrorContainer
                                : scheme.onSurface,
                            height: 1.4,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            fetchedModels.isEmpty
                                ? '第 2 步：默认模型（可留空，保存后在判卷页随时选）'
                                : '第 2 步：从已拉取的 ${fetchedModels.length} 个模型中选择',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: scheme.primary,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    buildModelField(
                      label: '手写分步判卷模型 (grade)',
                      ctrl: gradeModelCtrl,
                      setLocal: setLocal,
                    ),
                    const SizedBox(height: 8),
                    buildModelField(
                      label: '智能切题模型 (crop)',
                      ctrl: cropModelCtrl,
                      setLocal: setLocal,
                    ),
                    const SizedBox(height: 8),
                    buildModelField(
                      label: '闪卡提炼模型 (flashcard)',
                      ctrl: cardModelCtrl,
                      setLocal: setLocal,
                    ),
                    const SizedBox(height: 8),
                    SwitchListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: const Text('设为默认模型接口'),
                      value: isDefault,
                      onChanged: (v) => setLocal(() => isDefault = v),
                    ),
                    if (isAdmin)
                      SwitchListTile(
                        dense: true,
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
                onPressed: saving ? null : () => Navigator.of(ctx).pop(),
                child: const Text('取消'),
              ),
              FilledButton(
                onPressed: saving
                    ? null
                    : () async {
                        if (nameCtrl.text.trim().isEmpty ||
                            baseUrlCtrl.text.trim().isEmpty ||
                            (!isEditing && keyCtrl.text.trim().isEmpty)) {
                          setLocal(() {
                            probeOk = false;
                            probeMessage = '请填写配置名称、API Base URL 与 API Key';
                          });
                          return;
                        }
                        setLocal(() => saving = true);
                        final routing = {
                          'crop': cropModelCtrl.text.trim(),
                          'grade': gradeModelCtrl.text.trim(),
                          'flashcard': cardModelCtrl.text.trim(),
                        };
                        final notifier =
                            ref.read(aiProvidersProvider.notifier);
                        final ok = isEditing
                            ? await notifier.updateProvider(
                                existing.id,
                                name: nameCtrl.text.trim(),
                                protocol: protocol,
                                baseUrl: baseUrlCtrl.text.trim(),
                                apiKey: keyCtrl.text.trim(),
                                modelRouting: routing,
                                availableModels: fetchedModels,
                                isDefault: isDefault,
                                isShared: isShared,
                              )
                            : await notifier.addProvider(
                                name: nameCtrl.text.trim(),
                                protocol: protocol,
                                baseUrl: baseUrlCtrl.text.trim(),
                                apiKey: keyCtrl.text.trim(),
                                modelRouting: routing,
                                availableModels: fetchedModels,
                                isDefault: isDefault,
                                isShared: isShared,
                              );
                        if (ok && ctx.mounted) {
                          Navigator.of(ctx).pop();
                        } else if (ctx.mounted) {
                          setLocal(() => saving = false);
                        }
                      },
                child: Text(isEditing ? '保存修改' : '加密保存'),
              ),
            ],
          );
        },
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
              onPressed: isPreview ? null : () => _showProviderDialog(),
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
                          '推荐流程：添加接口后先点击「测试连通性并拉取模型列表」，验证通过后再保存，即可在刷题判卷界面随时切换接口与具体模型。所有 API Key 均经 AES-256-GCM 加密存储。',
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
                if (state.lastSelfTest != null) ...[
                  const SizedBox(height: 12),
                  _SelfTestResultCard(result: state.lastSelfTest!),
                ],
                if (state.lastVisionDetect != null) ...[
                  const SizedBox(height: 12),
                  _VisionDetectResultCard(result: state.lastVisionDetect!),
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
                        Icon(
                          Icons.smart_toy_outlined,
                          size: 40,
                          color: scheme.primary,
                        ),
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
                          '支持 DeepSeek、Gemini、硅基流动、阿里云百炼及任意 OpenAI 兼容中转站，先测连通自动拉取模型列表。',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 13,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 14),
                        FilledButton.icon(
                          onPressed:
                              isPreview ? null : () => _showProviderDialog(),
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
                                const Chip(
                                  visualDensity: VisualDensity.compact,
                                  label: Text(
                                    '默认',
                                    style: TextStyle(fontSize: 11),
                                  ),
                                ),
                              if (p.isShared) ...[
                                const SizedBox(width: 6),
                                const Chip(
                                  visualDensity: VisualDensity.compact,
                                  label: Text(
                                    '小圈子共享',
                                    style: TextStyle(fontSize: 11),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            '协议：${p.protocol.toUpperCase()} · Key：${p.apiKeyHint}'
                            '${p.availableModels.isNotEmpty ? ' · 已拉取 ${p.availableModels.length} 个模型' : ''}',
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
                                  '判卷: ${p.gradeModel}',
                                  style: const TextStyle(fontSize: 11.5),
                                ),
                              ),
                              Chip(
                                visualDensity: VisualDensity.compact,
                                label: Text(
                                  '切题: ${p.cropModel}',
                                  style: const TextStyle(fontSize: 11.5),
                                ),
                              ),
                              Chip(
                                visualDensity: VisualDensity.compact,
                                label: Text(
                                  '闪卡: ${p.flashcardModel}',
                                  style: const TextStyle(fontSize: 11.5),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            crossAxisAlignment: WrapCrossAlignment.center,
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
                                          strokeWidth: 2,
                                        ),
                                      )
                                    : const Icon(
                                        Icons.network_check_rounded,
                                        size: 16,
                                      ),
                                label: const Text('测试并拉取模型'),
                              ),
                              FilledButton.icon(
                                onPressed: (isPreview ||
                                        state.selfTestingId == p.id)
                                    ? null
                                    : () => ref
                                        .read(aiProvidersProvider.notifier)
                                        .selfTestProvider(p.id),
                                icon: state.selfTestingId == p.id
                                    ? const SizedBox(
                                        width: 14,
                                        height: 14,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      )
                                    : const Icon(
                                        Icons.biotech_outlined,
                                        size: 16,
                                      ),
                                label: Text(
                                  state.selfTestingId == p.id
                                      ? '识图判卷自测中…'
                                      : '识图与判卷自测',
                                ),
                              ),
                              OutlinedButton.icon(
                                onPressed: (isPreview ||
                                        state.detectingVisionId == p.id)
                                    ? null
                                    : () => ref
                                        .read(aiProvidersProvider.notifier)
                                        .detectVisionModels(p.id),
                                icon: state.detectingVisionId == p.id
                                    ? const SizedBox(
                                        width: 14,
                                        height: 14,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      )
                                    : const Icon(
                                        Icons.visibility_outlined,
                                        size: 16,
                                      ),
                                label: Text(
                                  state.detectingVisionId == p.id
                                      ? '自动探测中…'
                                      : '筛选可用切题模型',
                                ),
                              ),
                              if (p.isOwner && !isPreview)
                                OutlinedButton.icon(
                                  onPressed: () =>
                                      _showProviderDialog(existing: p),
                                  icon: const Icon(
                                    Icons.edit_outlined,
                                    size: 16,
                                  ),
                                  label: const Text('编辑'),
                                ),
                              if (p.isOwner && !p.isDefault && !isPreview)
                                TextButton(
                                  onPressed: () => ref
                                      .read(aiProvidersProvider.notifier)
                                      .updateProvider(p.id, isDefault: true),
                                  child: const Text('设为默认'),
                                ),
                              if (p.isOwner && !isPreview)
                                IconButton(
                                  tooltip: '删除配置',
                                  onPressed: () => ref
                                      .read(aiProvidersProvider.notifier)
                                      .deleteProvider(p.id),
                                  icon: Icon(
                                    Icons.delete_outline,
                                    color: scheme.error,
                                  ),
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

class _SelfTestResultCard extends StatelessWidget {
  const _SelfTestResultCard({required this.result});
  final AiSelfTestResultModel result;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (accent, title) = result.ok && result.visionSupported
        ? (Colors.green.shade700, '识图 + 分步判卷自测全部通过')
        : result.ok && result.gradingJsonOk
            ? (Colors.orange.shade800, '仅支持纯文本解题/判卷（不支持图片识图）')
            : (scheme.error, 'AI 识图与判卷自测未通过');

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: accent.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                result.ok && result.visionSupported
                    ? Icons.verified_rounded
                    : result.ok
                        ? Icons.warning_amber_rounded
                        : Icons.error_outline_rounded,
                size: 20,
                color: accent,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                    color: accent,
                  ),
                ),
              ),
              if (result.latencyMs > 0)
                Text(
                  '${(result.latencyMs / 1000).toStringAsFixed(1)}s',
                  style: TextStyle(
                    fontSize: 12,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              Chip(
                visualDensity: VisualDensity.compact,
                label: Text(
                  result.visionSupported ? '✅ 图片视觉识别' : '❌ 图片视觉识别',
                  style: const TextStyle(fontSize: 11.5),
                ),
              ),
              Chip(
                visualDensity: VisualDensity.compact,
                label: Text(
                  result.gradingJsonOk ? '✅ 判卷/解题 JSON' : '❌ 判卷/解题 JSON',
                  style: const TextStyle(fontSize: 11.5),
                ),
              ),
              if (result.modelTested.isNotEmpty)
                Chip(
                  visualDensity: VisualDensity.compact,
                  label: Text(
                    '模型：${result.modelTested}',
                    style: const TextStyle(fontSize: 11.5),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            result.summary,
            style: const TextStyle(fontSize: 13, height: 1.48),
          ),
          if (result.visionError.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              '识图接口返回详情：${result.visionError}',
              style: TextStyle(
                fontSize: 11.5,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _VisionDetectResultCard extends StatelessWidget {
  const _VisionDetectResultCard({required this.result});
  final DetectVisionModelsResultModel result;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final accent = result.ok ? Colors.green.shade700 : scheme.error;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: accent.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                result.ok
                    ? Icons.visibility_rounded
                    : Icons.visibility_off_outlined,
                size: 19,
                color: accent,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  result.ok ? '视觉切题模型自动筛选结果' : '未探测到可用视觉切题模型',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                    color: accent,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(result.message, style: const TextStyle(fontSize: 13, height: 1.45)),
          if (result.probed.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final item in result.probed)
                  Chip(
                    visualDensity: VisualDensity.compact,
                    label: Text(
                      '${item.visionSupported ? '✅' : '❌'} ${item.model}'
                      '${item.latencyMs > 0 ? ' (${(item.latencyMs / 1000).toStringAsFixed(1)}s)' : ''}',
                      style: const TextStyle(fontSize: 11.5),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
