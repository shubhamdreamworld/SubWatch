import 'package:flutter/material.dart';

import '../data/store.dart';
import '../l10n/strings.dart';
import '../models/subscription.dart';
import '../ui/parts.dart';
import '../ui/theme.dart';
import '../util/format.dart';
import 'edit_screen.dart';

/// Every renewal in [month] (its first day), by day.
Map<int, List<Subscription>> renewalsIn(
  List<Subscription> subs,
  DateTime month,
) {
  final start = DateTime(month.year, month.month);
  final end = DateTime(month.year, month.month + 1);
  final out = <int, List<Subscription>>{};
  for (final s in subs) {
    if (!s.active) continue;
    var r = s.nextRenewal(start);
    while (r.isBefore(end)) {
      if (!r.isBefore(start)) (out[r.day] ??= []).add(s);
      r = s.nextRenewal(r.add(const Duration(days: 1)));
    }
  }
  return out;
}

/// A month of renewals: coloured dots on the days, the day's list below.
class CalendarScreen extends StatefulWidget {
  const CalendarScreen({super.key, required this.store});
  final SubscriptionStore store;

  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen> {
  static double _side(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    return w > 520 ? (w - 520) / 2 : 0;
  }

  late DateTime _month;
  late DateTime _day;

  @override
  void initState() {
    super.initState();
    final today = widget.store.today;
    _month = DateTime(today.year, today.month);
    _day = today;
  }

  void _shift(int months) => setState(() {
    _month = DateTime(_month.year, _month.month + months);
    final today = widget.store.today;
    _day = _month.year == today.year && _month.month == today.month
        ? today
        : _month;
  });

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([widget.store, Lang.current]),
      builder: (context, _) {
        final scheme = Theme.of(context).colorScheme;
        final tt = Theme.of(context).textTheme;
        final today = widget.store.today;
        final byDay = renewalsIn(widget.store.items, _month);
        final total = byDay.values
            .expand((l) => l)
            .fold<double>(0, (a, s) => a + s.price);
        final first = DateTime(_month.year, _month.month);
        final days = DateTime(_month.year, _month.month + 1, 0).day;
        final lead = first.weekday - 1; // Monday first
        final cells = lead + days;
        final picked = _day.month == _month.month && _day.year == _month.year
            ? byDay[_day.day] ?? const <Subscription>[]
            : const <Subscription>[];
        final atStart =
            _month.year == today.year && _month.month == today.month;
        return Scaffold(
          appBar: AppBar(title: Text(t('calendar_title'))),
          body: ListView(
            // A phone-sized month, centred on tablets.
            padding: EdgeInsets.fromLTRB(
              16 + _side(context),
              0,
              16 + _side(context),
              24,
            ),
            children: [
              Row(
                children: [
                  IconButton(
                    key: const ValueKey('cal-prev'),
                    onPressed: atStart ? null : () => _shift(-1),
                    icon: const Icon(Icons.chevron_left),
                  ),
                  Expanded(
                    child: Column(
                      children: [
                        Text(
                          monthYear(_month),
                          key: const ValueKey('cal-month'),
                          style: tt.titleLarge,
                        ),
                        Text(
                          tp('cal_month_total', {'amount': rupees(total)}),
                          key: const ValueKey('cal-total'),
                          style: tt.bodyMedium,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    key: const ValueKey('cal-next'),
                    onPressed: () => _shift(1),
                    icon: const Icon(Icons.chevron_right),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  for (var w = 1; w <= 7; w++)
                    Expanded(
                      child: Center(
                        child: Text(
                          t('wd_$w'),
                          style: tt.labelMedium?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 4),
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 7,
                  childAspectRatio: 0.82,
                ),
                itemCount: (cells / 7).ceil() * 7,
                itemBuilder: (_, i) {
                  final d = i - lead + 1;
                  if (d < 1 || d > days) return const SizedBox.shrink();
                  final date = DateTime(_month.year, _month.month, d);
                  final subs = byDay[d] ?? const <Subscription>[];
                  final selected = date == _day;
                  final isToday = date == today;
                  return Padding(
                    padding: const EdgeInsets.all(2),
                    child: Material(
                      color: selected
                          ? scheme.primary
                          : (subs.isEmpty
                                ? Colors.transparent
                                : scheme.surfaceContainerHigh),
                      borderRadius: BorderRadius.circular(Radii.s),
                      child: InkWell(
                        key: ValueKey('cal-day-$d'),
                        borderRadius: BorderRadius.circular(Radii.s),
                        onTap: () => setState(() => _day = date),
                        child: Container(
                          decoration: isToday && !selected
                              ? BoxDecoration(
                                  border: Border.all(
                                    color: scheme.primary,
                                    width: 1.5,
                                  ),
                                  borderRadius: BorderRadius.circular(Radii.s),
                                )
                              : null,
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                '$d',
                                style: tt.bodyMedium?.copyWith(
                                  color: selected
                                      ? scheme.onPrimary
                                      : scheme.onSurface,
                                  fontWeight: subs.isEmpty
                                      ? FontWeight.w400
                                      : FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 4),
                              SizedBox(
                                height: 6,
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    for (final s in subs.take(3))
                                      Container(
                                        width: 6,
                                        height: 6,
                                        margin: const EdgeInsets.symmetric(
                                          horizontal: 1,
                                        ),
                                        decoration: BoxDecoration(
                                          color: serviceColor(s, scheme),
                                          shape: BoxShape.circle,
                                          border: selected
                                              ? Border.all(
                                                  color: scheme.onPrimary,
                                                  width: 1,
                                                )
                                              : null,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(height: 16),
              Text(ddmmyyyy(_day), style: tt.titleMedium),
              const SizedBox(height: 8),
              if (picked.isEmpty)
                Text(
                  t('cal_none'),
                  key: const ValueKey('cal-none'),
                  style: tt.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                )
              else
                for (final s in picked)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Material(
                      color: scheme.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(Radii.m),
                      child: ListTile(
                        key: ValueKey('cal-sub-${s.id}'),
                        leading: ServiceMark(
                          name: s.name,
                          color: serviceColor(s, scheme),
                          size: 36,
                        ),
                        title: Text(s.name),
                        subtitle: Text(priceLine(s)),
                        trailing: Text(rupees(s.price), style: tt.titleMedium),
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) =>
                                EditScreen(store: widget.store, existing: s),
                          ),
                        ),
                      ),
                    ),
                  ),
            ],
          ),
        );
      },
    );
  }
}
