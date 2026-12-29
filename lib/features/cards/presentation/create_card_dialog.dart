import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../providers/cards_provider.dart';

Future<void> showCreateCardDialog(
  BuildContext context, {
  String? initialDeckName,
}) async {
  await showDialog<void>(
    context: context,
    builder: (_) => _CreateCardDialog(initialDeckName: initialDeckName),
  );
}

class _CreateCardDialog extends ConsumerStatefulWidget {
  const _CreateCardDialog({this.initialDeckName});
  final String? initialDeckName;

  @override
  ConsumerState<_CreateCardDialog> createState() => _CreateCardDialogState();
}

class _CreateCardDialogState extends ConsumerState<_CreateCardDialog> {
  late final TextEditingController _deckCtrl;
  final _frontCtrl = TextEditingController();
  final _backCtrl = TextEditingController();
  final _extraCtrl = TextEditingController();
  final _tagsCtrl = TextEditingController();
  String _kind = 'basic';
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _deckCtrl = TextEditingController(
      text: widget.initialDeckName ?? '默认牌组',
    );
  }

  @override
  void dispose() {
    _deckCtrl.dispose();
    _frontCtrl.dispose();
    _backCtrl.dispose();
    _extraCtrl.dispose();
    _tagsCtrl.dispose();
    super.dispose();
  }

  void _insertClozeSnippet() {
    final text = _frontCtrl.text;
    final sel = _frontCtrl.selection;
    final start = sel.start >= 0 ? sel.start : text.length;
    final end = sel.end >= 0 ? sel.end : text.length;
    final selected = text.substring(start, end);
    final replacement =
        selected.isEmpty ? '{{c1::填空答案::提示}}' : '{{c1::$selected}}';
    final updated = text.replaceRange(start, end, replacement);
    _frontCtrl.value = TextEditingValue(
      text: updated,
      selection: TextSelection.collapsed(offset: start + replacement.length),
    );
  }

  Future<void> _submit() async {
    final deck = _deckCtrl.text.trim();
    final front = _frontCtrl.text.trim();
    if (deck.isEmpty || front.isEmpty) return;
    setState(() => _saving = true);
    final tags = _tagsCtrl.text
        .trim()
        .split(RegExp(r'[\s,，]+'))
        .where((e) => e.isNotEmpty)
        .toList();
    final ok = await ref.read(cardsProvider.notifier).createManualCard(
          deckName: deck,
          kind: _kind,
          front: front,
          back: _backCtrl.text.trim(),
          extra: _extraCtrl.text.trim(),
          tags: tags,
        );
    if (mounted) {
      setState(() => _saving = false);
      if (ok) Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isCloze = _kind == 'cloze';
    return AlertDialog(
      title: const Text('新建闪卡'),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: _deckCtrl,
                decoration: const InputDecoration(
                  labelText: '所属牌组（支持 :: 子牌组）',
                  hintText: '例如：期末复习::高等数学',
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                children: [
                  ChoiceChip(
                    label: const Text('基础问答'),
                    selected: _kind == 'basic',
                    onSelected: (_) => setState(() => _kind = 'basic'),
                  ),
                  ChoiceChip(
                    label: const Text('正反双向'),
                    selected: _kind == 'basic_reversed',
                    onSelected: (_) => setState(() => _kind = 'basic_reversed'),
                  ),
                  ChoiceChip(
                    label: const Text('Cloze 填空'),
                    selected: _kind == 'cloze',
                    onSelected: (_) => setState(() => _kind = 'cloze'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      isCloze ? '填空文本（支持 LaTeX 与 {{c1::答案}}）' : '正面（支持 LaTeX 公式）',
                      style: Theme.of(context).textTheme.labelMedium,
                    ),
                  ),
                  if (isCloze)
                    TextButton.icon(
                      onPressed: _insertClozeSnippet,
                      icon: const Icon(Icons.data_array_rounded, size: 16),
                      label: const Text('插入填空'),
                    ),
                ],
              ),
              TextField(
                controller: _frontCtrl,
                minLines: 3,
                maxLines: 6,
                decoration: InputDecoration(
                  hintText: isCloze
                      ? r'例如：欧拉公式为 \(e^{i\pi} + {{c1::1}} = 0\)'
                      : r'例如：写出高斯公式 \(\iiint_\Omega \nabla\cdot\mathbf{F}\,dV = ?\)',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _backCtrl,
                minLines: 2,
                maxLines: 5,
                decoration: InputDecoration(
                  labelText: isCloze ? '补充解析（可选）' : '背面答案（支持 LaTeX）',
                ),
              ),
              if (!isCloze) ...[
                const SizedBox(height: 10),
                TextField(
                  controller: _extraCtrl,
                  minLines: 1,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: '备注 / 易错点提示（可选）',
                  ),
                ),
              ],
              const SizedBox(height: 10),
              TextField(
                controller: _tagsCtrl,
                decoration: const InputDecoration(
                  labelText: '标签（空格分隔）',
                  hintText: '高数 错题提炼',
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: _saving ? null : _submit,
          child: _saving
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('保存卡片'),
        ),
      ],
    );
  }
}
