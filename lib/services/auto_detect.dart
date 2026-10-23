/// Automatic detection: payment notifications in, subscriptions out.
///
/// Android hands SubWatch the notifications other apps post (only with the
/// person's "Notification access", granted in Settings). The Android side
/// keeps only those that mention money AND a service SubWatch knows or a
/// subscription word, so ordinary UPI payments to shops and people are never
/// stored. Here each one is read and turned into one decision:
///
///   * a payment for a subscription already listed: its next renewal moves
///     to one cycle after the payment (and the price is updated if it
///     changed);
///   * a payment for a known service not yet listed: added, the plan matched
///     by its price;
///   * a recurring charge from an unknown merchant: added once the same
///     merchant and amount show up again about a month, three months or a
///     year apart;
///   * anything else: remembered as a "seen payment" for that comparison.
///
/// Everything it does is tagged "Detected automatically" and can be undone.
library;

import '../data/presets.dart';
import '../models/subscription.dart';
import 'receipt_parser.dart';

/// One notification as the Android side kept it.
class SeenNotification {
  const SeenNotification({
    required this.package,
    required this.at,
    required this.text,
  });
  final String package;
  final DateTime at;
  final String text;

  static SeenNotification? fromMap(Map<Object?, Object?> m) {
    final pkg = m['package'];
    final at = m['at'];
    final text = m['text'];
    if (pkg is! String || at is! int || text is! String) return null;
    return SeenNotification(
      package: pkg,
      at: DateTime.fromMillisecondsSinceEpoch(at),
      text: text,
    );
  }
}

/// A payment read from a notification.
class DetectedPayment {
  const DetectedPayment({
    required this.amount,
    required this.paidOn,
    this.preset,
    this.merchant,
    this.cycle,
    this.planName,
    this.renewsOn,
  });
  final double amount;
  final DateTime paidOn;
  final Preset? preset;

  /// The payee's name as written, for services SubWatch does not know.
  final String? merchant;
  final BillingCycle? cycle;
  final String? planName;

  /// When the notification itself says when the plan renews next.
  final DateTime? renewsOn;

  /// A key to compare payments to the same merchant.
  String get merchantKey => (preset?.id ?? merchant ?? '')
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]'), '');
}

final RegExp _toMerchant = RegExp(
  r"(?:paid|payment of|sent|debited|autopay|mandate|subscription)[^\n]{0,40}?\b(?:to|for|towards)\s+([A-Za-z][A-Za-z0-9 .&'\-]{1,40}?)(?=\s+(?:on|via|using|is|was|has|from|for|ref|upi|successful)\b|[.,\n]|$)",
  caseSensitive: false,
);

/// Messages that mention money but are not a payment that went through:
/// OTPs, failed or declined attempts, refunds, money received, and the
/// "will be debited tomorrow" notice banks send before an AutoPay (the
/// debit itself follows, and is the one counted).
/// Keep in step with PaymentListener.kt.
final RegExp _notAPayment = RegExp(
  r"\botp\b|one[ -]time password|do not share|\bfailed\b|declined|unsuccessful|could not be|refund|revers|cashback"
  r"|will be (?:debited|charged|deducted|paid)|to be (?:debited|charged)|pre-?debit|is due\b|due on|upcoming|scheduled"
  r"|received from|credited to your|credited to a/?c",
  caseSensitive: false,
);

/// The payment in [n], or null when it is not one SubWatch can use.
DetectedPayment? readPayment(SeenNotification n) {
  if (_notAPayment.hasMatch(n.text)) return null;
  final g = parseReceipt(n.text);
  final amount = g.amount;
  if (amount == null) return null;
  String? merchant;
  if (g.preset == null) {
    final m = _toMerchant.firstMatch(n.text);
    merchant = m?.group(1)?.trim();
    if (merchant == null || merchant.length < 2) return null;
  }
  return DetectedPayment(
    amount: amount,
    // A notification is posted when the payment happens; a date written in
    // it is only trusted when it says when the plan renews.
    paidOn: dayOf(n.at),
    preset: g.preset,
    merchant: merchant,
    cycle: g.cycle,
    planName: g.planName,
    renewsOn: g.dateIsRenewal ? g.date : null,
  );
}

/// A payment kept for later comparison (unknown merchants only).
class PastPayment {
  const PastPayment(this.key, this.amount, this.on, this.name);
  final String key;
  final double amount;
  final DateTime on;
  final String name;

  Map<String, Object?> toJson() => {
    'k': key,
    'a': amount,
    'd': on.millisecondsSinceEpoch,
    'n': name,
  };
  static PastPayment? fromJson(Object? o) {
    if (o is! Map) return null;
    final k = o['k'], a = o['a'], d = o['d'], n = o['n'];
    if (k is! String || a is! num || d is! int || n is! String) return null;
    return PastPayment(
      k,
      a.toDouble(),
      DateTime.fromMillisecondsSinceEpoch(d),
      n,
    );
  }
}

/// The cycle two payments [days] apart point to, or null.
BillingCycle? cycleFromGap(int days) {
  if (days >= 6 && days <= 8) return BillingCycle.weekly;
  if (days >= 26 && days <= 35) return BillingCycle.monthly;
  if (days >= 85 && days <= 96) return BillingCycle.quarterly;
  if (days >= 175 && days <= 190) return BillingCycle.halfYearly;
  if (days >= 355 && days <= 375) return BillingCycle.yearly;
  return null;
}

enum DecisionKind { updated, added, remembered, ignored }

class Decision {
  const Decision(this.kind, {this.before, this.after, this.payment});
  final DecisionKind kind;

  /// For [DecisionKind.updated]: the subscription as it was (for Undo).
  final Subscription? before;

  /// For updated and added: the subscription as it is now.
  final Subscription? after;
  final DetectedPayment? payment;
}

/// What one payment does, given the current subscriptions and the payments
/// remembered so far. Pure: the store applies the decision.
Decision decide(
  DetectedPayment p,
  List<Subscription> subs,
  List<PastPayment> past, {
  required String Function() newId,
}) {
  // 1. Already listed: matched by service, or by name for unknown merchants.
  Subscription? existing;
  for (final s in subs) {
    final byPreset = p.preset != null && s.presetId == p.preset!.id;
    final byName =
        p.preset == null &&
        p.merchant != null &&
        s.name.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '') ==
            p.merchantKey;
    if (byPreset || byName) {
      existing = s;
      break;
    }
  }
  if (existing != null) {
    final cycle = p.cycle ?? existing.cycle;
    final next = p.renewsOn ?? renewalAfterPayment(p.paidOn, cycle);
    final after = existing.copyWith(
      anchor: next,
      price: (p.amount - existing.price).abs() >= 0.5
          ? p.amount
          : existing.price,
      cycle: cycle,
      clearTrial: true,
      active: true,
    );
    // The same payment told twice (the UPI app and the bank both notify):
    // nothing changes the second time.
    final unchanged =
        dayOf(after.anchor) == dayOf(existing.anchor) &&
        after.price == existing.price &&
        after.cycle == existing.cycle &&
        existing.trialEndsOn == null &&
        existing.active;
    if (unchanged) return Decision(DecisionKind.ignored, payment: p);
    return Decision(
      DecisionKind.updated,
      before: existing,
      after: after,
      payment: p,
    );
  }

  // 2. A known service: added at once.
  if (p.preset != null) {
    final preset = p.preset!;
    final plan = preset.plans.where((x) => x.name == p.planName).firstOrNull;
    final cycle = p.cycle ?? plan?.cycle ?? BillingCycle.monthly;
    final s = Subscription(
      id: newId(),
      name: preset.name,
      price: p.amount,
      cycle: cycle,
      anchor: p.renewsOn ?? renewalAfterPayment(p.paidOn, cycle),
      plan: plan?.name ?? '',
      presetId: preset.id,
      colorValue: preset.color,
      source: SubSource.detected,
    );
    return Decision(DecisionKind.added, after: s, payment: p);
  }

  // 3. An unknown merchant: added when it repeats at about the same amount.
  for (final old in past.reversed) {
    if (old.key != p.merchantKey) continue;
    final sameAmount = (old.amount - p.amount).abs() <= p.amount * 0.05;
    final gap = dayOf(p.paidOn).difference(dayOf(old.on)).inDays;
    final cycle = cycleFromGap(gap);
    if (sameAmount && cycle != null) {
      final s = Subscription(
        id: newId(),
        name: p.merchant ?? old.name,
        price: p.amount,
        cycle: p.cycle ?? cycle,
        anchor: p.renewsOn ?? renewalAfterPayment(p.paidOn, p.cycle ?? cycle),
        source: SubSource.detected,
      );
      return Decision(DecisionKind.added, after: s, payment: p);
    }
  }
  return Decision(DecisionKind.remembered, payment: p);
}
