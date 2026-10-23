/// A subscription the person pays for, and the arithmetic of its renewals.
///
/// Dates are calendar days with no time. A renewal is computed from the
/// [anchor] (the first renewal the person entered) plus whole billing
/// cycles, never from the previous renewal, so a plan that renews on the
/// 31st comes back to the 31st after a short month instead of drifting to
/// the 28th for good.
library;

enum BillingCycle {
  weekly('weekly', 'Weekly', 'week'),
  monthly('monthly', 'Monthly', 'month'),
  quarterly('quarterly', 'Every 3 months', '3 months'),
  halfYearly('half_yearly', 'Every 6 months', '6 months'),
  yearly('yearly', 'Yearly', 'year');

  const BillingCycle(this.wire, this.label, this.per);

  /// Stored on disk. Never rename.
  final String wire;
  final String label;

  /// "₹149 / month".
  final String per;

  static BillingCycle parse(Object? v) =>
      values.firstWhere((c) => c.wire == v, orElse: () => monthly);

  /// Months in one cycle; weekly is handled apart.
  int get months => switch (this) {
        weekly => 0,
        monthly => 1,
        quarterly => 3,
        halfYearly => 6,
        yearly => 12,
      };

  /// The cost of one cycle spread over an average month.
  double monthlyShare(double price) => switch (this) {
        weekly => price * 52 / 12,
        _ => price / months,
      };
}

/// Where a subscription came from.
enum SubSource {
  manual('manual'),
  screenshot('screenshot'),

  /// Added or updated from a payment notification, automatically.
  detected('detected');

  const SubSource(this.wire);
  final String wire;
  static SubSource parse(Object? v) => values.firstWhere((s) => s.wire == v, orElse: () => manual);
}

/// The first renewal after a payment made on [paidOn]: one cycle on.
DateTime renewalAfterPayment(DateTime paidOn, BillingCycle cycle) => cycle == BillingCycle.weekly
    ? dayOf(paidOn).add(const Duration(days: 7))
    : addMonths(dayOf(paidOn), cycle.months);

/// A calendar day: midnight, local, no time of day.
DateTime dayOf(DateTime d) => DateTime(d.year, d.month, d.day);

/// [d] plus [n] months, the day kept where the month allows it:
/// 31 Jan + 1 month is 28 (or 29) Feb, 31 Jan + 2 months is 31 Mar.
DateTime addMonths(DateTime d, int n) {
  final total = d.month - 1 + n;
  final year = d.year + (total >= 0 ? total ~/ 12 : (total - 11) ~/ 12);
  final month = total % 12 + 1;
  final lastDay = DateTime(year, month + 1, 0).day;
  return DateTime(year, month, d.day > lastDay ? lastDay : d.day);
}

class Subscription {
  const Subscription({
    required this.id,
    required this.name,
    required this.price,
    required this.cycle,
    required this.anchor,
    this.plan = '',
    this.presetId,
    this.remindDaysBefore = 3,
    this.notes = '',
    this.active = true,
    this.colorValue,
    this.trialEndsOn,
    this.source = SubSource.manual,
  });

  /// A free trial: the first charge falls on this day (which is also the
  /// [anchor]). Null for a plan already being paid for.
  final DateTime? trialEndsOn;

  /// How it got into SubWatch.
  final SubSource source;

  /// Still inside the free trial on [today].
  bool inTrial(DateTime today) => trialEndsOn != null && !dayOf(today).isAfter(dayOf(trialEndsOn!));

  final String id;
  final String name;

  /// What one cycle costs, in rupees.
  final double price;
  final BillingCycle cycle;

  /// The first renewal date the person gave; every later one is counted
  /// from it.
  final DateTime anchor;

  /// "Mobile", "Premium"… as the service calls it; may be empty.
  final String plan;

  /// The ready-made service this came from, or null for one typed in.
  final String? presetId;

  /// How many days ahead the reminder comes; 0 for none.
  final int remindDaysBefore;
  final String notes;

  /// Paused or cancelled ones stay listed but are not counted.
  final bool active;

  /// The service's colour, as ARGB.
  final int? colorValue;

  /// The renewal on [k] cycles after the anchor.
  DateTime renewalAt(int k) => cycle == BillingCycle.weekly
      ? dayOf(anchor).add(Duration(days: 7 * k))
      : addMonths(dayOf(anchor), cycle.months * k);

  /// The next renewal on or after [today].
  DateTime nextRenewal(DateTime today) {
    final t = dayOf(today);
    final a = dayOf(anchor);
    if (!a.isBefore(t)) return a;
    // A first guess from the elapsed time, then step to the exact cycle.
    var k = cycle == BillingCycle.weekly
        ? t.difference(a).inDays ~/ 7
        : ((t.year - a.year) * 12 + t.month - a.month) ~/ cycle.months;
    if (k < 0) k = 0;
    while (renewalAt(k).isBefore(t)) {
      k++;
    }
    while (k > 0 && !renewalAt(k - 1).isBefore(t)) {
      k--;
    }
    return renewalAt(k);
  }

  /// Days from [today] to the next renewal: 0 is today.
  int daysUntilRenewal(DateTime today) =>
      nextRenewal(today).difference(dayOf(today)).inDays;

  /// Whether the reminder for the next renewal is due on [today].
  bool reminderDue(DateTime today) =>
      active && remindDaysBefore > 0 && daysUntilRenewal(today) <= remindDaysBefore;

  double get monthlyCost => active ? cycle.monthlyShare(price) : 0;
  double get yearlyCost => monthlyCost * 12;

  Subscription copyWith({
    String? name,
    double? price,
    BillingCycle? cycle,
    DateTime? anchor,
    String? plan,
    String? presetId,
    int? remindDaysBefore,
    String? notes,
    bool? active,
    int? colorValue,
    DateTime? trialEndsOn,
    bool clearTrial = false,
    SubSource? source,
  }) =>
      Subscription(
        trialEndsOn: clearTrial ? null : (trialEndsOn ?? this.trialEndsOn),
        source: source ?? this.source,
        id: id,
        name: name ?? this.name,
        price: price ?? this.price,
        cycle: cycle ?? this.cycle,
        anchor: anchor ?? this.anchor,
        plan: plan ?? this.plan,
        presetId: presetId ?? this.presetId,
        remindDaysBefore: remindDaysBefore ?? this.remindDaysBefore,
        notes: notes ?? this.notes,
        active: active ?? this.active,
        colorValue: colorValue ?? this.colorValue,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'price': price,
        'cycle': cycle.wire,
        'anchor': '${anchor.year.toString().padLeft(4, '0')}-'
            '${anchor.month.toString().padLeft(2, '0')}-'
            '${anchor.day.toString().padLeft(2, '0')}',
        'plan': plan,
        if (presetId != null) 'presetId': presetId,
        'remindDaysBefore': remindDaysBefore,
        'notes': notes,
        'active': active,
        if (colorValue != null) 'color': colorValue,
        if (trialEndsOn != null) 'trialEndsOn': _ymd(trialEndsOn!),
        'source': source.wire,
      };

  static String _ymd(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  static Subscription? fromJson(Map<String, Object?> m) {
    final id = m['id'];
    final name = m['name'];
    final price = m['price'];
    final anchor = DateTime.tryParse('${m['anchor']}');
    if (id is! String || name is! String || price is! num || anchor == null) {
      return null; // A broken entry is skipped, never a crash.
    }
    return Subscription(
      id: id,
      name: name,
      price: price.toDouble(),
      cycle: BillingCycle.parse(m['cycle']),
      anchor: dayOf(anchor),
      plan: m['plan'] is String ? m['plan'] as String : '',
      presetId: m['presetId'] is String ? m['presetId'] as String : null,
      remindDaysBefore: m['remindDaysBefore'] is int ? m['remindDaysBefore'] as int : 3,
      notes: m['notes'] is String ? m['notes'] as String : '',
      active: m['active'] != false,
      colorValue: m['color'] is int ? m['color'] as int : null,
      trialEndsOn: m['trialEndsOn'] == null ? null : DateTime.tryParse('${m['trialEndsOn']}'),
      source: SubSource.parse(m['source']),
    );
  }
}
