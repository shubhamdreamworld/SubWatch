import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../data/store.dart';
import '../l10n/strings.dart';
import '../services/insights.dart';
import '../ui/parts.dart';
import '../util/format.dart';

class InsightsScreen extends StatefulWidget {
  const InsightsScreen({super.key, required this.store});
  final SubscriptionStore store;

  @override
  State<InsightsScreen> createState() => _InsightsScreenState();
}

class _InsightsScreenState extends State<InsightsScreen> {
  /// The month picked on the 12-month chart; null shows the dearest.
  int? _picked;

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    return ListenableBuilder(
      listenable: Listenable.merge([store, Lang.current]),
      builder: (context, _) {
        final scheme = Theme.of(context).colorScheme;
        final tt = Theme.of(context).textTheme;
        final subs = store.items;
        final shares = byService(subs);
        final months = nextMonths(subs, store.today);
        final savings = yearlySavings(subs);
        var dearest = 0;
        for (var i = 1; i < months.length; i++) {
          if (months[i].amount > months[dearest].amount) dearest = i;
        }
        final pick = (_picked ?? dearest).clamp(0, months.length - 1);
        return Scaffold(
          body: CustomScrollView(
            slivers: [
              SliverAppBar.large(title: Text(t('tab_insights'))),
              if (shares.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Text(
                        t('insights_empty'),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
                  sliver: SliverList.list(
                    children: [
                      Text(
                        tp('per_month', {
                          'amount': rupeesRounded(store.monthlyTotal),
                        }),
                        key: const ValueKey('ins-total'),
                        style: tt.headlineSmall,
                      ),
                      Text(
                        tp('per_year_active', {
                          'amount': rupeesRounded(store.yearlyTotal),
                          'n': '${store.active.length}',
                        }),
                        style: tt.bodyMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      if (savings.isNotEmpty) ...[
                        const SizedBox(height: 20),
                        SectionHead(t('ins_save_title')),
                        for (final s in savings)
                          Container(
                            key: ValueKey('saving-${s.sub.id}'),
                            margin: const EdgeInsets.only(bottom: 8),
                            padding: const EdgeInsets.all(16),
                            decoration: surfaceBox(
                              scheme,
                              color: scheme.tertiaryContainer,
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.savings_outlined,
                                  color: scheme.onTertiaryContainer,
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        tp('ins_save_line', {
                                          'name': s.sub.name,
                                          'amount': rupeesRounded(s.saving),
                                        }),
                                        style: tt.titleSmall?.copyWith(
                                          color: scheme.onTertiaryContainer,
                                        ),
                                      ),
                                      Text(
                                        tp('ins_save_how', {
                                          'plan': s.yearlyPlan.name,
                                          'yearly': rupees(s.yearlyPlan.price),
                                          'monthly': rupees(s.sub.price * 12),
                                        }),
                                        style: tt.bodySmall?.copyWith(
                                          color: scheme.onTertiaryContainer,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                      const SizedBox(height: 20),
                      SectionHead(t('ins_where')),
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: surfaceBox(scheme),
                        child: Column(
                          children: [
                            SizedBox(
                              height: 180,
                              child: Stack(
                                alignment: Alignment.center,
                                children: [
                                  CustomPaint(
                                    size: const Size.square(180),
                                    painter: _Donut([
                                      for (final s in shares)
                                        (
                                          value: s.monthly,
                                          color: Color(
                                            s.color ??
                                                scheme.primary.toARGB32(),
                                          ),
                                        ),
                                    ], scheme.surfaceContainerLow),
                                  ),
                                  Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        rupeesRounded(store.monthlyTotal),
                                        style: tt.titleLarge,
                                      ),
                                      Text(
                                        t('unit_month'),
                                        style: tt.labelMedium?.copyWith(
                                          color: scheme.onSurfaceVariant,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 16),
                            Column(
                              key: const ValueKey('ins-services'),
                              children: [
                                for (final s in shares)
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 5,
                                    ),
                                    child: Row(
                                      children: [
                                        ServiceMark(
                                          name: s.name,
                                          color: Color(
                                            s.color ??
                                                scheme.primary.toARGB32(),
                                          ),
                                          size: 28,
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Text(
                                            s.name,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: tt.bodyMedium,
                                          ),
                                        ),
                                        Text(
                                          '${(s.monthly / store.monthlyTotal * 100).round()}%',
                                          style: tt.bodySmall?.copyWith(
                                            color: scheme.onSurfaceVariant,
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                        SizedBox(
                                          width: 76,
                                          child: Text(
                                            rupeesRounded(s.monthly),
                                            textAlign: TextAlign.end,
                                            style: tt.bodyMedium?.copyWith(
                                              fontWeight: FontWeight.w700,
                                              fontFeatures: const [
                                                FontFeature.tabularFigures(),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),
                      SectionHead(t('ins_next_months')),
                      Container(
                        padding: const EdgeInsets.fromLTRB(12, 16, 12, 12),
                        decoration: surfaceBox(scheme),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              tp('ins_month_pick', {
                                'month': monthYear(months[pick].month),
                                'amount': rupees(months[pick].amount),
                                'n': '${months[pick].count}',
                              }),
                              key: const ValueKey('ins-month-pick'),
                              style: tt.titleSmall,
                            ),
                            Text(
                              t('ins_next_months_body'),
                              style: tt.bodySmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: 12),
                            _Columns(
                              key: const ValueKey('ins-months'),
                              months: months,
                              picked: pick,
                              onPick: (i) => setState(() => _picked = i),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

/// A ring cut into each service's share, with a gap between pieces.
class _Donut extends CustomPainter {
  _Donut(this.parts, this.gapColor);
  final List<({double value, Color color})> parts;
  final Color gapColor;

  @override
  void paint(Canvas canvas, Size size) {
    final total = parts.fold<double>(0, (a, p) => a + p.value);
    if (total <= 0) return;
    const stroke = 26.0;
    final rect = Rect.fromCircle(
      center: size.center(Offset.zero),
      radius: size.shortestSide / 2 - stroke / 2,
    );
    final gap = parts.length > 1 ? 0.03 : 0.0;
    var start = -math.pi / 2;
    for (final p in parts) {
      final sweep = p.value / total * 2 * math.pi;
      final paint = Paint()
        ..color = p.color
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke;
      canvas.drawArc(
        rect,
        start + gap / 2,
        math.max(0.001, sweep - gap),
        false,
        paint,
      );
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(_Donut old) =>
      old.parts != parts || old.gapColor != gapColor;
}

/// Twelve columns on one scale; the picked month is filled, the rest tinted.
class _Columns extends StatelessWidget {
  const _Columns({
    super.key,
    required this.months,
    required this.picked,
    required this.onPick,
  });
  final List<MonthOutgo> months;
  final int picked;
  final ValueChanged<int> onPick;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final max = months.fold<double>(0, (m, x) => x.amount > m ? x.amount : m);
    const h = 120.0;
    return SizedBox(
      height: h + 22,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var i = 0; i < months.length; i++)
            Expanded(
              child: Semantics(
                button: true,
                label:
                    '${monthYear(months[i].month)} ${rupees(months[i].amount)}',
                child: InkWell(
                  key: ValueKey('ins-col-$i'),
                  borderRadius: BorderRadius.circular(6),
                  onTap: () => onPick(i),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Container(
                        height: max == 0
                            ? 2
                            : math.max(2, h * months[i].amount / max),
                        margin: const EdgeInsets.symmetric(horizontal: 3),
                        decoration: BoxDecoration(
                          color: i == picked
                              ? scheme.primary
                              : scheme.primary.withValues(alpha: 0.28),
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(6),
                            bottom: Radius.circular(2),
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        t('month_${months[i].month.month}'),
                        maxLines: 1,
                        overflow: TextOverflow.clip,
                        style: tt.labelSmall?.copyWith(
                          fontSize: 10,
                          color: i == picked
                              ? scheme.primary
                              : scheme.onSurfaceVariant,
                          fontWeight: i == picked
                              ? FontWeight.w700
                              : FontWeight.w400,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
