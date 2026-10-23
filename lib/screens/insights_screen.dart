import 'package:flutter/material.dart';

import '../data/store.dart';
import '../l10n/strings.dart';
import '../services/insights.dart';
import '../util/format.dart';

class InsightsScreen extends StatelessWidget {
  const InsightsScreen({super.key, required this.store});
  final SubscriptionStore store;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([store, Lang.current]),
      builder: (context, _) {
        final subs = store.items;
        final shares = byService(subs);
        final months = nextMonths(subs, store.today);
        final savings = yearlySavings(subs);
        final tt = Theme.of(context).textTheme;
        return Scaffold(
          appBar: AppBar(title: Text(t('tab_insights'))),
          body: shares.isEmpty
              ? Center(child: Padding(padding: const EdgeInsets.all(32), child: Text(t('insights_empty'), textAlign: TextAlign.center)))
              : ListView(padding: const EdgeInsets.all(16), children: [
                  Text(tp('per_month', {'amount': rupeesRounded(store.monthlyTotal)}),
                      key: const ValueKey('ins-total'), style: tt.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
                  Text(tp('per_year_active', {'amount': rupeesRounded(store.yearlyTotal), 'n': '${store.active.length}'})),
                  if (savings.isNotEmpty) ...[
                    const SizedBox(height: 20),
                    Text(t('ins_save_title'), style: tt.titleMedium),
                    const SizedBox(height: 4),
                    for (final s in savings)
                      Card(
                        key: ValueKey('saving-${s.sub.id}'),
                        child: ListTile(
                          leading: const Icon(Icons.savings_outlined),
                          title: Text(tp('ins_save_line', {'name': s.sub.name, 'amount': rupeesRounded(s.saving)})),
                          subtitle: Text(tp('ins_save_how', {
                            'plan': s.yearlyPlan.name,
                            'yearly': rupees(s.yearlyPlan.price),
                            'monthly': rupees(s.sub.price * 12),
                          })),
                        ),
                      ),
                  ],
                  const SizedBox(height: 20),
                  Text(t('ins_by_service'), style: tt.titleMedium),
                  const SizedBox(height: 8),
                  _Bars(
                    key: const ValueKey('ins-services'),
                    rows: [for (final s in shares) (label: s.name, value: s.monthly, text: rupeesRounded(s.monthly), color: s.color)],
                  ),
                  const SizedBox(height: 24),
                  Text(t('ins_next_months'), style: tt.titleMedium),
                  Text(t('ins_next_months_body'), style: tt.bodySmall),
                  const SizedBox(height: 8),
                  _Bars(
                    key: const ValueKey('ins-months'),
                    rows: [
                      for (final m in months)
                        (label: monthYear(m.month), value: m.amount, text: m.amount == 0 ? '—' : rupeesRounded(m.amount), color: null),
                    ],
                  ),
                ]),
        );
      },
    );
  }
}

/// Horizontal bars on one scale: a label, the bar, the figure.
class _Bars extends StatelessWidget {
  const _Bars({super.key, required this.rows});
  final List<({String label, double value, String text, int? color})> rows;

  @override
  Widget build(BuildContext context) {
    final max = rows.fold<double>(0, (m, r) => r.value > m ? r.value : m);
    final scheme = Theme.of(context).colorScheme;
    return Column(children: [
      for (final r in rows)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(children: [
            SizedBox(width: 110, child: Text(r.label, overflow: TextOverflow.ellipsis)),
            Expanded(
              child: LayoutBuilder(
                builder: (context, c) => Align(
                  alignment: Alignment.centerLeft,
                  child: Container(
                    height: 14,
                    width: max == 0 ? 0 : c.maxWidth * (r.value / max),
                    decoration: BoxDecoration(
                      color: r.color == null ? scheme.primary : Color(r.color!),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            SizedBox(width: 72, child: Text(r.text, textAlign: TextAlign.end)),
          ]),
        ),
    ]);
  }
}
