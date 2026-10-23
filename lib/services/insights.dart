/// What the Insights screen shows, worked out from the subscriptions alone.
library;

import '../data/presets.dart';
import '../models/subscription.dart';

class ServiceShare {
  const ServiceShare(this.name, this.monthly, this.color);
  final String name;
  final double monthly;
  final int? color;
}

class MonthOutgo {
  const MonthOutgo(this.month, this.amount, this.count);

  /// The first day of the month.
  final DateTime month;
  final double amount;
  final int count;
}

class YearlySaving {
  const YearlySaving({
    required this.sub,
    required this.yearlyPlan,
    required this.saving,
  });
  final Subscription sub;
  final PresetPlan yearlyPlan;

  /// Rupees a year saved by paying yearly instead.
  final double saving;
}

/// Active subscriptions by their monthly share, largest first.
List<ServiceShare> byService(List<Subscription> subs) {
  final out = [
    for (final s in subs)
      if (s.active)
        ServiceShare(
          s.name,
          s.monthlyCost,
          s.colorValue ?? presetById(s.presetId)?.color,
        ),
  ]..sort((a, b) => b.monthly.compareTo(a.monthly));
  return out;
}

/// Monthly spend by category ("Streaming", "Cloud storage"…; "Other" for
/// ones not from a ready-made service).
Map<String, double> byCategory(List<Subscription> subs) {
  final out = <String, double>{};
  for (final s in subs) {
    if (!s.active) continue;
    final cat = presetById(s.presetId)?.category ?? 'Other';
    out[cat] = (out[cat] ?? 0) + s.monthlyCost;
  }
  return out;
}

/// What will actually be charged in each of the next [months] months from
/// [today]'s month: every renewal that falls in it, at full price.
List<MonthOutgo> nextMonths(
  List<Subscription> subs,
  DateTime today, {
  int months = 12,
}) {
  final start = DateTime(today.year, today.month);
  final end = DateTime(today.year, today.month + months);
  final amounts = List<double>.filled(months, 0);
  final counts = List<int>.filled(months, 0);
  for (final s in subs) {
    if (!s.active) continue;
    var r = s.nextRenewal(start);
    while (r.isBefore(end)) {
      final i = (r.year - start.year) * 12 + r.month - start.month;
      if (i >= 0 && i < months) {
        amounts[i] += s.price;
        counts[i]++;
      }
      r = s.nextRenewal(r.add(const Duration(days: 1)));
    }
  }
  return [
    for (var i = 0; i < months; i++)
      MonthOutgo(DateTime(start.year, start.month + i), amounts[i], counts[i]),
  ];
}

/// Monthly plans of ready-made services that also sell a yearly plan of the
/// same tier, and what switching saves.
List<YearlySaving> yearlySavings(List<Subscription> subs) {
  final out = <YearlySaving>[];
  for (final s in subs) {
    if (!s.active || s.cycle != BillingCycle.monthly) continue;
    final preset = presetById(s.presetId);
    if (preset == null) continue;
    for (final pl in preset.plans) {
      if (pl.cycle != BillingCycle.yearly) continue;
      final sameTier =
          pl.name == '${s.plan} (yearly)' ||
          (s.plan == 'Monthly' && pl.name == 'Yearly');
      if (!sameTier) continue;
      final saving = s.price * 12 - pl.price;
      if (saving > 0) {
        out.add(YearlySaving(sub: s, yearlyPlan: pl, saving: saving));
      }
    }
  }
  out.sort((a, b) => b.saving.compareTo(a.saving));
  return out;
}
