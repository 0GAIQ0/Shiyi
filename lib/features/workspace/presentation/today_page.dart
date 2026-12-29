import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/layout/window_size_class.dart';
import '../../../core/theme/theme_controller.dart';
import '../../../core/theme/theme_models.dart';
import '../../../core/widgets/shiyi_surface_card.dart';
import '../../cards/providers/cards_provider.dart';
import '../../cards/widgets/heatmap_and_forecast_card.dart';
import '../../exams/providers/exams_provider.dart';
import '../../notes/providers/notes_provider.dart';

class TodayPage extends ConsumerWidget {
  const TodayPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final layout = AdaptiveLayoutInfo.of(context);
    final theme = ref.watch(themeControllerProvider).config;
    final cardsState = ref.watch(cardsProvider);
    final notesState = ref.watch(notesProvider);
    final examsState = ref.watch(examsProvider);
    final scheme = Theme.of(context).colorScheme;
    final bool hasFloatingBottom = (layout.isCompact ||
            (layout.isMedium &&
                theme.tabletMediumNav == TabletMediumNavMode.bottomBar)) &&
        theme.navBarStyle == ShiyiNavBarStyle.liquidGlass;

    final dueCount = cardsState.totalDueCount;
    final noteTotal =
        notesState.sources.fold<int>(0, (sum, s) => sum + s.noteCount);

    final cards = <Widget>[
      _TodayHeroCard(
        layout: layout,
        theme: theme,
        dueCount: dueCount,
        reviewedToday: cardsState.stats.reviewedToday,
        streakDays: cardsState.stats.streakDays,
        onStartReview: () => context.push('/cards/review'),
      ),
      _QuickStatCard(
        icon: Icons.style_outlined,
        title: '今日到期闪卡（FSRS-5 离线调度）',
        subtitle:
            '共 ${cardsState.decks.length} 个牌组 · ${cardsState.allCards.length} 张闪卡，支持原生 CSV 清洗与 .apkg',
        badge: '待复习 $dueCount',
        onTap: () => context.go('/cards'),
      ),
      _QuickStatCard(
        icon: Icons.menu_book_outlined,
        title: 'Obsidian 只读笔记库',
        subtitle: '同机内网直连 LiveSync CouchDB（严格只读）+ 离线 KaTeX 公式',
        badge: noteTotal > 0 ? '$noteTotal 篇笔记' : '去导入',
        onTap: () => context.go('/notes'),
      ),
      _QuickStatCard(
        icon: Icons.document_scanner_outlined,
        title: '纸质卷切题与 AI 分步判卷',
        subtitle:
            '已归档 ${examsState.papers.length} 份试卷 · 去阴影拖框切题 → 手写判卷 → 一键转闪卡',
        badge: '错题本 ${examsState.mistakes.length}',
        onTap: () => context.go('/exams'),
      ),
    ];

    final bottomPad = hasFloatingBottom ? 104.0 : 24.0;

    return ListView(
      padding: EdgeInsets.fromLTRB(
        layout.horizontalPadding,
        8,
        layout.horizontalPadding,
        bottomPad,
      ),
      children: [
        if (layout.gridColumns == 1)
          for (final card in cards) ...[
            card,
            const SizedBox(height: 14),
          ]
        else
          LayoutBuilder(
            builder: (context, constraints) {
              const spacing = 16.0;
              final cols = layout.gridColumns;
              final itemWidth =
                  (constraints.maxWidth - spacing * (cols - 1)) / cols;
              return Wrap(
                spacing: spacing,
                runSpacing: spacing,
                children: [
                  SizedBox(width: constraints.maxWidth, child: cards.first),
                  for (final card in cards.skip(1))
                    SizedBox(width: itemWidth, child: card),
                ],
              );
            },
          ),
        if (cardsState.stats.heatmap90d.isNotEmpty ||
            cardsState.stats.forecast7d.isNotEmpty) ...[
          const SizedBox(height: 14),
          HeatmapAndForecastCard(stats: cardsState.stats, compact: layout.isCompact),
        ],
        const SizedBox(height: 14),
        ShiyiSurfaceCard(
          padding: const EdgeInsets.all(18),
          child: Row(
            children: [
              Icon(Icons.palette_outlined, color: scheme.primary),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      '定制你的主题色、壁纸与液态玻璃底栏',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '当前：${theme.navBarStyle.label} · 种子色 ${theme.seedColorHex}',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              FilledButton.tonal(
                onPressed: () => context.push('/settings/appearance'),
                child: const Text('去调节'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _TodayHeroCard extends StatelessWidget {
  const _TodayHeroCard({
    required this.layout,
    required this.theme,
    required this.dueCount,
    required this.reviewedToday,
    required this.streakDays,
    required this.onStartReview,
  });

  final AdaptiveLayoutInfo layout;
  final ShiyiThemeConfig theme;
  final int dueCount;
  final int reviewedToday;
  final int streakDays;
  final VoidCallback onStartReview;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ShiyiSurfaceCard(
      padding: const EdgeInsets.all(22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 6,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: scheme.primaryContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  '连续学习 $streakDays 天 · 今日已复习 $reviewedToday 次',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: scheme.onPrimaryContainer,
                  ),
                ),
              ),
              Text(
                '${layout.displayLabel} · ${layout.size.width.round()}×${layout.size.height.round()}dp',
                style: TextStyle(
                  fontSize: 12,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            '拾遗 · 学过不散，做错不漏',
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
          ),
          const SizedBox(height: 6),
          Text(
            dueCount > 0
                ? '今天有 $dueCount 张闪卡处于 FSRS-5 最佳遗忘临界点，点击下方按钮立即开始离线复习（支持平板键盘 Space 翻面与 1~4 评分）。'
                : '当前自适应布局「${layout.displayLabel}」。今日闪卡已全部清空，可以导入新牌组或浏览 Obsidian 笔记。',
            style: TextStyle(
              fontSize: 13.5,
              color: scheme.onSurfaceVariant,
              height: 1.5,
            ),
          ),
          if (dueCount > 0) ...[
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: onStartReview,
              icon: const Icon(Icons.play_arrow_rounded),
              label: Text('立即开始今日复习（$dueCount 张）'),
            ),
          ],
        ],
      ),
    );
  }
}

class _QuickStatCard extends StatelessWidget {
  const _QuickStatCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.badge,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String badge;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ShiyiSurfaceCard(
      onTap: onTap,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: scheme.primary),
              const Spacer(),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  badge,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            title,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 6),
          Text(
            subtitle,
            style: TextStyle(
              fontSize: 13,
              color: scheme.onSurfaceVariant,
              height: 1.45,
            ),
          ),
        ],
      ),
    );
  }
}
