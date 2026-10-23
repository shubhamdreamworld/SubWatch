import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../data/store.dart';
import '../l10n/strings.dart';
import '../services/insights.dart';
import '../ui/parts.dart';
import '../ui/theme.dart';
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

  /// The slice tapped on the donut; null for none.
  int? _slice;

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    return ListenableBuilder(
      listenable: Listenable.merge([store, Lang.current]),
      builder: (context, _) {
        final scheme = Theme.of(context).colorScheme;
        final tones = Theme.of(context).tones;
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
        final slice = _slice != null && _slice! < shares.length ? _slice : null;
        final active = store.active.length;
        final avg = active == 0 ? 0.0 : store.monthlyTotal / active;
        Color colorOf(ServiceShare s) =>
            Color(s.color ?? scheme.primary.toARGB32());
        return Scaffold(
          body: CustomScrollView(
            slivers: [
              SliverSafeArea(
                bottom: false,
                sliver: SliverToBoxAdapter(
                  child: ScreenHead(
                    eyebrow: t('ins_overview'),
                    title: t('tab_insights'),
                  ),
                ),
              ),
              if (shares.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.donut_large_rounded,
                            size: 44,
                            color: scheme.outline,
                          ),
                          const SizedBox(height: 14),
                          Text(
                            t('insights_empty'),
                            textAlign: TextAlign.center,
                            style: tt.bodyLarge?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                  sliver: SliverList.list(
                    children: [
                      // The headline figures, four tiles.
                      Row(
                        children: [
                          Expanded(
                            child: KpiTile(
                              valueKey: const ValueKey('ins-total'),
                              value: tp('per_month', {
                                'amount': rupeesRounded(store.monthlyTotal),
                              }),
                              caption: tp('per_year_active', {
                                'amount': rupeesRounded(store.yearlyTotal),
                                'n': '$active',
                              }),
                              icon: Icons.account_balance_wallet_rounded,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: KpiTile(
                              value: '$active',
                              caption: t('kpi_services'),
                              icon: Icons.apps_rounded,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: KpiTile(
                              value: rupeesRounded(avg),
                              caption: t('kpi_avg'),
                              icon: Icons.functions_rounded,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: KpiTile(
                              value: t('month_${months[dearest].month.month}'),
                              caption: t('kpi_dearest'),
                              icon: Icons.trending_up_rounded,
                              color: tones.onSoon,
                            ),
                          ),
                        ],
                      ),
                      if (savings.isNotEmpty) ...[
                        const SizedBox(height: 22),
                        SectionHead(t('ins_save_title')),
                        for (final s in savings)
                          Padding(
                            key: ValueKey('saving-${s.sub.id}'),
                            padding: const EdgeInsets.only(bottom: 10),
                            child: Panel(
                              color: tones.good,
                              border: false,
                              child: Row(
                                children: [
                                  Container(
                                    width: 40,
                                    height: 40,
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                      color: tones.onGood.withValues(
                                        alpha: 0.12,
                                      ),
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Icon(
                                      Icons.savings_rounded,
                                      color: tones.onGood,
                                    ),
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
                                            color: tones.onGood,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          tp('ins_save_how', {
                                            'plan': s.yearlyPlan.name,
                                            'yearly': rupees(
                                              s.yearlyPlan.price,
                                            ),
                                            'monthly': rupees(s.sub.price * 12),
                                          }),
                                          style: tt.bodySmall?.copyWith(
                                            color: tones.onGood.withValues(
                                              alpha: 0.85,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                      const SizedBox(height: 22),
                      SectionHead(t('ins_where')),
                      Panel(
                        child: Column(
                          children: [
                            SizedBox(
                              height: 200,
                              child: Stack(
                                alignment: Alignment.center,
                                children: [
                                  GestureDetector(
                                    onTapUp: (d) {
                                      final hit = _Donut.sliceAt(
                                        d.localPosition,
                                        const Size.square(200),
                                        [for (final s in shares) s.monthly],
                                      );
                                      setState(
                                        () =>
                                            _slice = hit == slice ? null : hit,
                                      );
                                    },
                                    child: CustomPaint(
                                      size: const Size.square(200),
                                      painter: _Donut([
                                        for (final s in shares)
                                          (value: s.monthly, color: colorOf(s)),
                                      ], highlight: slice),
                                    ),
                                  ),
                                  IgnorePointer(
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          slice == null
                                              ? rupeesRounded(
                                                  store.monthlyTotal,
                                                )
                                              : rupeesRounded(
                                                  shares[slice].monthly,
                                                ),
                                          style: tt.headlineSmall,
                                        ),
                                        Text(
                                          slice == null
                                              ? t('unit_month')
                                              : shares[slice].name,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: tt.labelMedium?.copyWith(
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
                            Column(
                              key: const ValueKey('ins-services'),
                              children: [
                                for (var i = 0; i < shares.length; i++)
                                  InkWell(
                                    borderRadius: BorderRadius.circular(
                                      Radii.xs,
                                    ),
                                    onTap: () => setState(
                                      () => _slice = slice == i ? null : i,
                                    ),
                                    child: AnimatedContainer(
                                      duration: Motion.fast,
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 7,
                                        horizontal: 6,
                                      ),
                                      decoration: BoxDecoration(
                                        color: slice == i
                                            ? scheme.surfaceContainer
                                            : Colors.transparent,
                                        borderRadius: BorderRadius.circular(
                                          Radii.xs,
                                        ),
                                      ),
                                      child: Row(
                                        children: [
                                          ServiceMark(
                                            name: shares[i].name,
                                            color: colorOf(shares[i]),
                                            size: 30,
                                            glow: false,
                                          ),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  shares[i].name,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: tt.titleSmall,
                                                ),
                                                const SizedBox(height: 4),
                                                ClipRRect(
                                                  borderRadius:
                                                      BorderRadius.circular(99),
                                                  child: LinearProgressIndicator(
                                                    value:
                                                        shares[i].monthly /
                                                        store.monthlyTotal,
                                                    minHeight: 5,
                                                    color: colorOf(shares[i]),
                                                    backgroundColor: scheme
                                                        .surfaceContainerHigh,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          const SizedBox(width: 12),
                                          Text(
                                            '${(shares[i].monthly / store.monthlyTotal * 100).round()}%',
                                            style: tt.labelMedium?.copyWith(
                                              color: scheme.onSurfaceVariant,
                                            ),
                                          ),
                                          const SizedBox(width: 10),
                                          SizedBox(
                                            width: 72,
                                            child: Text(
                                              rupeesRounded(shares[i].monthly),
                                              textAlign: TextAlign.end,
                                              style: tt.titleSmall,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 22),
                      SectionHead(t('ins_next_months')),
                      Panel(
                        padding: const EdgeInsets.fromLTRB(14, 16, 14, 12),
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
                            const SizedBox(height: 2),
                            Text(
                              t('ins_next_months_body'),
                              style: tt.bodySmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: 16),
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

/// A ring cut into each service's share, with a gap between pieces; the
/// highlighted piece stands a little proud of the rest.
class _Donut extends CustomPainter {
  _Donut(this.parts, {this.highlight});
  final List<({double value, Color color})> parts;
  final int? highlight;

  static const double stroke = 28;

  /// Which piece sits under [p], or null for the hole or outside.
  static int? sliceAt(Offset p, Size size, List<double> values) {
    final c = size.center(Offset.zero);
    final d = (p - c).distance;
    final r = size.shortestSide / 2;
    if (d > r || d < r - stroke - 8) return null;
    final total = values.fold<double>(0, (a, v) => a + v);
    if (total <= 0) return null;
    var angle = math.atan2(p.dy - c.dy, p.dx - c.dx) + math.pi / 2;
    if (angle < 0) angle += 2 * math.pi;
    var start = 0.0;
    for (var i = 0; i < values.length; i++) {
      final sweep = values[i] / total * 2 * math.pi;
      if (angle >= start && angle < start + sweep) return i;
      start += sweep;
    }
    return values.length - 1;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final total = parts.fold<double>(0, (a, p) => a + p.value);
    if (total <= 0) return;
    final gap = parts.length > 1 ? 0.035 : 0.0;
    var start = -math.pi / 2;
    for (var i = 0; i < parts.length; i++) {
      final p = parts[i];
      final sweep = p.value / total * 2 * math.pi;
      final proud = highlight == i;
      final dim = highlight != null && !proud;
      final rect = Rect.fromCircle(
        center: size.center(Offset.zero),
        radius: size.shortestSide / 2 - stroke / 2 - (proud ? 0 : 4),
      );
      final paint = Paint()
        ..color = dim ? p.color.withValues(alpha: 0.35) : p.color
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.butt
        ..strokeWidth = proud ? stroke + 6 : stroke;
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
      old.parts != parts || old.highlight != highlight;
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
    final tones = Theme.of(context).tones;
    final tt = Theme.of(context).textTheme;
    final reduce = MediaQuery.of(context).disableAnimations;
    final max = months.fold<double>(0, (m, x) => x.amount > m ? x.amount : m);
    const h = 128.0;
    return SizedBox(
      height: h + 24,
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
                      AnimatedContainer(
                        duration: reduce ? Duration.zero : Motion.normal,
                        curve: Motion.ease,
                        height: max == 0
                            ? 3
                            : math.max(3, h * months[i].amount / max),
                        margin: const EdgeInsets.symmetric(horizontal: 3),
                        decoration: BoxDecoration(
                          gradient: i == picked
                              ? LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [tones.heroTop, tones.heroBottom],
                                )
                              : null,
                          color: i == picked
                              ? null
                              : scheme.primary.withValues(alpha: 0.22),
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(7),
                            bottom: Radius.circular(3),
                          ),
                        ),
                      ),
                      const SizedBox(height: 7),
                      Text(
                        t(
                          'month_${months[i].month.month}',
                        ).characters.take(1).toString(),
                        maxLines: 1,
                        overflow: TextOverflow.clip,
                        style: tt.labelSmall?.copyWith(
                          color: i == picked
                              ? scheme.onSurface
                              : scheme.onSurfaceVariant,
                          fontWeight: i == picked
                              ? FontWeight.w800
                              : FontWeight.w500,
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
