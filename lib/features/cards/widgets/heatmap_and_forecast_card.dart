import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/shiyi_surface_card.dart';
import '../models/card_models.dart';

class HeatmapAndForecastCard extends StatelessWidget {
  const HeatmapAndForecastCard({
    super.key,
    required this.stats,
    this.compact = false,
  });

  final FlashcardStatsModel stats;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final maxDue = stats.forecast7d.fold<int>(
      1,
      (prev, item) => math.max(prev, item.dueCount),
    );

    return ShiyiSurfaceCard(
      padding: EdgeInsets.all(compact ? 16 : 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.insights_outlined, size: 18, color: scheme.primary),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  '学习热力图与到期预测',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: scheme.primaryContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  '连续 ${stats.streakDays} 天',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: scheme.onPrimaryContainer,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          // Clean 4-column equal-width summary strip
          Container(
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: scheme.outlineVariant.withValues(alpha: 0.45),
              ),
            ),
            child: Row(
              children: [
                _StatColumn(label: '今日复习', value: '${stats.reviewedToday}'),
                _StatDivider(color: scheme.outlineVariant),
                _StatColumn(
                  label: '待复习',
                  value: '${stats.dueToday}',
                  highlight: stats.dueToday > 0,
                ),
                _StatDivider(color: scheme.outlineVariant),
                _StatColumn(label: '已成熟', value: '${stats.matureCards}'),
                _StatDivider(color: scheme.outlineVariant),
                _StatColumn(label: '总闪卡', value: '${stats.totalCards}'),
              ],
            ),
          ),

          if (stats.heatmap90d.isNotEmpty) ...[
            const SizedBox(height: 16),
            Row(
              children: [
                Text(
                  '近 90 天复习热力图',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const Spacer(),
                Text(
                  '少',
                  style: TextStyle(
                    fontSize: 11,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(width: 4),
                for (final sample in const [0, 3, 10, 20, 35]) ...[
                  Container(
                    width: 10,
                    height: 10,
                    margin: const EdgeInsets.symmetric(horizontal: 1.5),
                    decoration: BoxDecoration(
                      color: _heatColor(scheme, sample),
                      borderRadius: BorderRadius.circular(2.5),
                    ),
                  ),
                ],
                const SizedBox(width: 4),
                Text(
                  '多',
                  style: TextStyle(
                    fontSize: 11,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            // Full-width responsive heatmap grid filling 100% of available card width
            LayoutBuilder(
              builder: (context, constraints) {
                final days = stats.heatmap90d;
                final totalCols = (days.length / 7).ceil();
                const gap = 4.0;
                final rawCell =
                    (constraints.maxWidth - gap * (totalCols - 1)) / totalCols;
                final cellSize = rawCell.clamp(10.0, 26.0);
                final radius = (cellSize * 0.24).clamp(2.5, 5.5);

                return Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (int col = 0; col < totalCols; col++)
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (int row = 0; row < 7; row++) ...[
                            if (col * 7 + row < days.length)
                              Tooltip(
                                message:
                                    '${days[col * 7 + row].date}: ${days[col * 7 + row].reviews} 次复习',
                                child: Container(
                                  width: cellSize,
                                  height: cellSize,
                                  margin: EdgeInsets.only(
                                    bottom: row < 6 ? gap : 0,
                                  ),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(radius),
                                    color: _heatColor(
                                      scheme,
                                      days[col * 7 + row].reviews,
                                    ),
                                  ),
                                ),
                              )
                            else
                              SizedBox(
                                width: cellSize,
                                height: cellSize + (row < 6 ? gap : 0),
                              ),
                          ],
                        ],
                      ),
                  ],
                );
              },
            ),
          ],

          if (stats.forecast7d.isNotEmpty) ...[
            const SizedBox(height: 18),
            Text(
              '未来 7 天到期负载',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 92,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (int i = 0; i < stats.forecast7d.length; i++)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            Text(
                              '${stats.forecast7d[i].dueCount}',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: i == 0
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                color: i == 0
                                    ? scheme.primary
                                    : scheme.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: 5),
                            Expanded(
                              child: Align(
                                alignment: Alignment.bottomCenter,
                                child: FractionallySizedBox(
                                  heightFactor: stats.forecast7d[i].dueCount == 0
                                      ? 0.10
                                      : (stats.forecast7d[i].dueCount / maxDue)
                                          .clamp(0.16, 1.0),
                                  child: ConstrainedBox(
                                    constraints:
                                        const BoxConstraints(maxWidth: 30),
                                    child: Container(
                                      width: double.infinity,
                                      decoration: BoxDecoration(
                                        color: i == 0
                                            ? scheme.primary
                                            : scheme.primary
                                                .withValues(alpha: 0.38),
                                        borderRadius: BorderRadius.circular(7),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              i == 0
                                  ? '今日'
                                  : stats.forecast7d[i].date.substring(5),
                              style: TextStyle(
                                fontSize: 11,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Color _heatColor(ColorScheme scheme, int reviews) {
    if (reviews <= 0) {
      return scheme.surfaceContainerHighest.withValues(alpha: 0.85);
    }
    if (reviews <= 5) return scheme.primary.withValues(alpha: 0.28);
    if (reviews <= 15) return scheme.primary.withValues(alpha: 0.52);
    if (reviews <= 30) return scheme.primary.withValues(alpha: 0.78);
    return scheme.primary;
  }
}

class _StatColumn extends StatelessWidget {
  const _StatColumn({
    required this.label,
    required this.value,
    this.highlight = false,
  });

  final String label;
  final String value;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Expanded(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            value,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: highlight ? scheme.primary : scheme.onSurface,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _StatDivider extends StatelessWidget {
  const _StatDivider({required this.color});
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 1,
      height: 24,
      color: color.withValues(alpha: 0.45),
    );
  }
}
