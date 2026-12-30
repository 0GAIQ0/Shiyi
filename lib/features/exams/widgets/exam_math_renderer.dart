import 'package:material_ui/material_ui.dart';

import '../models/exam_models.dart';
import 'exam_math_renderer_mobile.dart'
    if (dart.library.js_interop) 'exam_math_renderer_web.dart';

String _colorToHex(Color c) {
  final r = (c.r * 255).round().toRadixString(16).padLeft(2, '0');
  final g = (c.g * 255).round().toRadixString(16).padLeft(2, '0');
  final b = (c.b * 255).round().toRadixString(16).padLeft(2, '0');
  return '#$r$g$b';
}

String _colorToRgba(Color c, double alpha) {
  final r = (c.r * 255).round();
  final g = (c.g * 255).round();
  final b = (c.b * 255).round();
  return 'rgba($r, $g, $b, ${alpha.toStringAsFixed(2)})';
}

Map<String, dynamic> buildExamMathThemePayload(
  BuildContext context, {
  Color? backgroundColor,
  double fontSize = 14.5,
}) {
  final theme = Theme.of(context);
  final scheme = theme.colorScheme;
  final isDark = theme.brightness == Brightness.dark;
  return {
    'bg': backgroundColor == null ? 'transparent' : _colorToHex(backgroundColor),
    'fg': _colorToHex(scheme.onSurface),
    'fgMuted': _colorToHex(scheme.onSurfaceVariant),
    'primary': _colorToHex(scheme.primary),
    'primarySoft': _colorToRgba(scheme.primary, isDark ? 0.22 : 0.11),
    'surfaceSubtle': _colorToHex(scheme.surfaceContainerLow),
    'border': _colorToHex(scheme.outlineVariant),
    'fontSize': fontSize,
    'isDark': isDark,
  };
}

/// Renders Markdown + LaTeX (`\(...\)`, `\[...\]`, `$...$`, `$$...$$`, mhchem)
/// using the bundled offline KaTeX engine with auto-measured intrinsic height.
class ExamMathMarkdownView extends StatelessWidget {
  const ExamMathMarkdownView({
    super.key,
    required this.markdown,
    this.backgroundColor,
    this.fontSize = 14.5,
  });

  final String markdown;
  final Color? backgroundColor;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final payload = {
      ...buildExamMathThemePayload(
        context,
        backgroundColor: backgroundColor,
        fontSize: fontSize,
      ),
      'mode': 'markdown',
      'markdown': markdown,
    };
    return PlatformExamMathRenderer(
      payload: payload,
      fallbackBuilder: (_) => SelectableText(
        markdown,
        style: TextStyle(fontSize: fontSize, height: 1.55),
      ),
    );
  }
}

/// Renders an entire AI grading or direct-solve attempt (summary, transcribed answer,
/// step-by-step analysis cards, standard solution, and follow-up Q&A bubbles)
/// in a single auto-height offline KaTeX view for crisp math and 60fps scrolling.
class ExamAttemptMathBody extends StatelessWidget {
  const ExamAttemptMathBody({
    super.key,
    required this.attempt,
    this.backgroundColor,
  });

  final ExamAttemptModel attempt;
  final Color? backgroundColor;

  @override
  Widget build(BuildContext context) {
    final isSolved = attempt.verdict == 'solved';
    final payload = {
      ...buildExamMathThemePayload(
        context,
        backgroundColor: backgroundColor,
        fontSize: 14.5,
      ),
      'mode': 'exam_report',
      'isSolved': isSolved,
      'summary': attempt.summary,
      'transcribedAnswer': attempt.aiTranscribedAnswer,
      'steps': [
        for (final s in attempt.stepsAnalysis)
          {
            'step': s.step,
            'status': s.status,
            'studentWork': s.studentWork,
            'comment': s.comment,
          },
      ],
      'standardSolutionMd': attempt.standardSolutionMd,
      'followups': [
        for (final f in attempt.followups)
          {
            'role': f.role,
            'content': f.content,
          },
      ],
    };

    return PlatformExamMathRenderer(
      payload: payload,
      fallbackBuilder: (ctx) => _FallbackAttemptBody(
        attempt: attempt,
        isSolved: isSolved,
      ),
    );
  }
}

/// Compact plain-text cleaner for 2-3 line previews (e.g. Wrong Book list cards)
/// so list scrolling remains instant without spawning per-row WebViews.
String cleanLatexPreview(String raw) {
  var s = raw.trim();
  if (s.isEmpty) return '';
  s = s
      .replaceAll(r'\[', ' ')
      .replaceAll(r'\]', ' ')
      .replaceAll(r'\(', '')
      .replaceAll(r'\)', '')
      .replaceAll(r'$$', ' ')
      .replaceAll(r'$', '')
      .replaceAll(r'\int', '∫')
      .replaceAll(r'\sum', '∑')
      .replaceAll(r'\infty', '∞')
      .replaceAll(r'\cdot', '·')
      .replaceAll(r'\times', '×')
      .replaceAll(r'\le', '≤')
      .replaceAll(r'\ge', '≥')
      .replaceAll(r'\neq', '≠')
      .replaceAll(r'\approx', '≈')
      .replaceAll(r'\Rightarrow', '⇒')
      .replaceAll(r'\rightarrow', '→')
      .replaceAll(r'\,', ' ')
      .replaceAll(r'\;', ' ')
      .replaceAll(RegExp(r'\\text\{([^}]*)\}'), r'$1')
      .replaceAll(RegExp(r'\\frac\{([^}]*)\}\{([^}]*)\}'), r'($1)/($2)')
      .replaceAll(RegExp(r'\s+'), ' ');
  return s.trim();
}

class _FallbackAttemptBody extends StatelessWidget {
  const _FallbackAttemptBody({
    required this.attempt,
    required this.isSolved,
  });

  final ExamAttemptModel attempt;
  final bool isSolved;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (attempt.summary.isNotEmpty) ...[
          Text(
            attempt.summary,
            style: const TextStyle(fontSize: 14, height: 1.5),
          ),
          const SizedBox(height: 10),
        ],
        if (!isSolved && attempt.aiTranscribedAnswer.isNotEmpty) ...[
          Text(
            'AI 读取到的手写作答（防幻觉核对）',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: scheme.onSurface,
            ),
          ),
          const SizedBox(height: 4),
          SelectableText(
            attempt.aiTranscribedAnswer,
            style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 10),
        ],
        if (attempt.stepsAnalysis.isNotEmpty) ...[
          Text(
            isSolved ? '分步推导详解' : '逐步骤推导批注',
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
          ),
          const SizedBox(height: 6),
          for (final step in attempt.stepsAnalysis) ...[
            Text(
              step.step,
              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
            ),
            if (step.studentWork.isNotEmpty)
              Text(step.studentWork, style: const TextStyle(fontSize: 12.5)),
            if (step.comment.isNotEmpty)
              Text(step.comment, style: const TextStyle(fontSize: 12.5)),
            const SizedBox(height: 6),
          ],
        ],
        if (attempt.standardSolutionMd.isNotEmpty) ...[
          const Text(
            '规范标准解答',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
          ),
          const SizedBox(height: 4),
          SelectableText(attempt.standardSolutionMd),
        ],
        if (attempt.followups.isNotEmpty) ...[
          const SizedBox(height: 10),
          for (final msg in attempt.followups)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(
                '${msg.role == 'user' ? '我的追问' : 'AI 助教解答'}：${msg.content}',
                style: const TextStyle(fontSize: 13),
              ),
            ),
        ],
      ],
    );
  }
}
