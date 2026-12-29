import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../auth/providers/auth_provider.dart';
import '../../cards/providers/cards_provider.dart';
import '../models/exam_models.dart';
import '../providers/exams_provider.dart';

Future<void> showMistakeToFlashcardDialog(
  BuildContext context, {
  required ExamQuestionModel question,
}) async {
  await showDialog<void>(
    context: context,
    builder: (_) => _MistakeToFlashcardDialog(question: question),
  );
}

class _MistakeToFlashcardDialog extends ConsumerStatefulWidget {
  const _MistakeToFlashcardDialog({required this.question});
  final ExamQuestionModel question;

  @override
  ConsumerState<_MistakeToFlashcardDialog> createState() =>
      _MistakeToFlashcardDialogState();
}

class _MistakeToFlashcardDialogState
    extends ConsumerState<_MistakeToFlashcardDialog> {
  late final TextEditingController _deckCtrl;
  late final TextEditingController _frontCtrl;
  late final TextEditingController _backCtrl;
  late final TextEditingController _extraCtrl;
  late final TextEditingController _tagsCtrl;
  String _kind = 'basic';
  bool _attachImage = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final q = widget.question;
    final suggested = q.attempts.firstOrNull?.suggestedFlashcard;
    final sub = q.subject.isNotEmpty ? q.subject : '综合';
    _deckCtrl = TextEditingController(text: '错题本::$sub');
    _kind = suggested?.kind ?? 'basic';
    _frontCtrl = TextEditingController(
      text: suggested?.front.isNotEmpty == true
          ? suggested!.front
          : (q.ocrMarkdown.isNotEmpty
              ? q.ocrMarkdown
              : '【$sub】第 ${q.questionNo} 题易错点与核心解法？'),
    );
    _backCtrl = TextEditingController(
      text: suggested?.back.isNotEmpty == true
          ? suggested!.back
          : (q.attempts.firstOrNull?.standardSolutionMd.isNotEmpty == true
              ? q.attempts.first.standardSolutionMd
              : q.referenceAnswer),
    );
    _extraCtrl = TextEditingController(
      text: suggested?.extra ?? q.attempts.firstOrNull?.summary ?? '',
    );
    final initTags = suggested?.tags.isNotEmpty == true
        ? suggested!.tags
        : [sub, ...q.mistakeTags, '错题提炼'];
    _tagsCtrl = TextEditingController(text: initTags.toSet().join(' '));

    // If not in preview mode and no cached suggested draft, fetch from backend
    if (suggested == null && !ref.read(authProvider).isPreviewMode) {
      Future.microtask(_loadDraftFromServer);
    }
  }

  Future<void> _loadDraftFromServer() async {
    try {
      final draft = await ref
          .read(examsRepositoryProvider)
          .fetchFlashcardDraft(widget.question.id);
      if (!mounted) return;
      setState(() {
        _kind = draft.kind;
        if (draft.front.isNotEmpty) _frontCtrl.text = draft.front;
        if (draft.back.isNotEmpty) _backCtrl.text = draft.back;
        if (draft.extra.isNotEmpty) _extraCtrl.text = draft.extra;
        if (draft.tags.isNotEmpty) _tagsCtrl.text = draft.tags.join(' ');
      });
    } catch (_) {}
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

  Future<void> _submit() async {
    if (_deckCtrl.text.trim().isEmpty || _frontCtrl.text.trim().isEmpty) return;
    setState(() => _saving = true);
    final tags = _tagsCtrl.text
        .trim()
        .split(RegExp(r'[\s,，]+'))
        .where((e) => e.isNotEmpty)
        .toList();
    final ok = await ref.read(examsProvider.notifier).convertToFlashcard(
          questionId: widget.question.id,
          deckName: _deckCtrl.text.trim(),
          kind: _kind,
          front: _frontCtrl.text.trim(),
          back: _backCtrl.text.trim(),
          extra: _extraCtrl.text.trim(),
          tags: tags,
          attachQuestionImage: _attachImage,
        );
    if (mounted) {
      setState(() => _saving = false);
      if (ok) Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final decks = ref.watch(cardsProvider).decks;
    return AlertDialog(
      title: const Text('一键提炼为拾遗 FSRS 闪卡'),
      content: SizedBox(
        width: 540,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: _deckCtrl,
                decoration: const InputDecoration(
                  labelText: '目标牌组（支持 :: 层级，自动创建）',
                ),
              ),
              if (decks.isNotEmpty) ...[
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    for (final d in decks.take(5))
                      ActionChip(
                        visualDensity: VisualDensity.compact,
                        label: Text(d.name, style: const TextStyle(fontSize: 11.5)),
                        onPressed: () => setState(() => _deckCtrl.text = d.name),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                children: [
                  ChoiceChip(
                    label: const Text('基础卡'),
                    selected: _kind == 'basic',
                    onSelected: (_) => setState(() => _kind = 'basic'),
                  ),
                  ChoiceChip(
                    label: const Text('Cloze 填空'),
                    selected: _kind == 'cloze',
                    onSelected: (_) => setState(() => _kind = 'cloze'),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _frontCtrl,
                minLines: 3,
                maxLines: 6,
                decoration: InputDecoration(
                  labelText: _kind == 'cloze' ? '填空文本（MathJax + {{c1::...}}）' : '闪卡正面（考点/易错提问）',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _backCtrl,
                minLines: 3,
                maxLines: 6,
                decoration: const InputDecoration(
                  labelText: '闪卡背面（标准推导与防错要点）',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _extraCtrl,
                minLines: 1,
                maxLines: 3,
                decoration: const InputDecoration(labelText: '补充说明'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _tagsCtrl,
                decoration: const InputDecoration(labelText: '标签（空格分隔）'),
              ),
              if (widget.question.croppedImageUrls.isNotEmpty) ...[
                const SizedBox(height: 6),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('附带原题高清裁剪截图到闪卡正面'),
                  value: _attachImage,
                  onChanged: (v) => setState(() => _attachImage = v),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton.icon(
          onPressed: _saving ? null : _submit,
          icon: _saving
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.auto_awesome_rounded, size: 17),
          label: const Text('加入 FSRS 复习队列'),
        ),
      ],
    );
  }
}
