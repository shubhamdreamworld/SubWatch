/// Reading a payment screenshot's text: which service, how much, when, and
/// how often. Pure Dart, so every rule is tested on plain strings; the text
/// itself comes from the phone's own text recognition (receipt_reader.dart).
///
/// It only suggests: the add screen opens filled in and the person checks
/// it before saving.
library;

import '../data/presets.dart';
import '../models/subscription.dart';

class ReceiptGuess {
  const ReceiptGuess({
    this.preset,
    this.amount,
    this.date,
    this.dateIsRenewal = false,
    this.cycle,
    this.planName,
  });

  final Preset? preset;
  final double? amount;

  /// The date found: the next renewal when [dateIsRenewal], else the payment
  /// date (the renewal is then one cycle on, worked out by the model).
  final DateTime? date;
  final bool dateIsRenewal;
  final BillingCycle? cycle;

  /// A preset plan whose price matches [amount].
  final String? planName;

  bool get isEmpty => preset == null && amount == null && date == null;
}

const Map<String, int> _months = {
  'jan': 1,
  'feb': 2,
  'mar': 3,
  'apr': 4,
  'may': 5,
  'jun': 6,
  'jul': 7,
  'aug': 8,
  'sep': 9,
  'oct': 10,
  'nov': 11,
  'dec': 12,
};

final RegExp _amountRe = RegExp(
  r'(?:₹|rs\.?|inr)\s*([0-9]{1,3}(?:,[0-9]{2,3})+|[0-9]+)(?:\.([0-9]{1,2}))?',
  caseSensitive: false,
);
final RegExp _numericDate = RegExp(
  r'\b([0-3]?[0-9])[/.\-]([01]?[0-9])[/.\-]((?:20)?[0-9]{2})\b',
);
final RegExp _dayMonthName = RegExp(
  r'\b([0-3]?[0-9])(?:st|nd|rd|th)?[\s\-/]*([a-z]{3,9})[,\s\-/]*((?:20)?[0-9]{2})\b',
  caseSensitive: false,
);
final RegExp _monthNameDay = RegExp(
  r'\b([a-z]{3,9})\s+([0-3]?[0-9])(?:st|nd|rd|th)?,?\s+((?:20)?[0-9]{2})\b',
  caseSensitive: false,
);

final RegExp _amountWords = RegExp(
  r'total|paid|amount|debited|charged|payment|price|you pay|deducted',
  caseSensitive: false,
);
final RegExp _renewalWords = RegExp(
  r'renew|next billing|next payment|valid till|valid until|expires|expiry|due on|next charge',
  caseSensitive: false,
);

ReceiptGuess parseReceipt(String text) {
  final lower = text.toLowerCase();
  final lines = text
      .split(RegExp(r'\r?\n'))
      .map((l) => l.trim())
      .where((l) => l.isNotEmpty)
      .toList();

  // Which service: the first preset any of whose words appear.
  Preset? preset;
  for (final p in kPresets) {
    if (p.keywords.any(lower.contains)) {
      preset = p;
      break;
    }
  }

  // How much: an amount on a line that says it was paid, else the largest.
  double? amount;
  double? largest;
  for (final line in lines) {
    for (final m in _amountRe.allMatches(line)) {
      final v = double.tryParse(
        '${m.group(1)!.replaceAll(',', '')}.${m.group(2) ?? '0'}',
      );
      if (v == null || v <= 0 || v > 1000000) continue;
      if (amount == null && _amountWords.hasMatch(line)) amount = v;
      if (largest == null || v > largest) largest = v;
    }
  }
  amount ??= largest;

  // How often.
  BillingCycle? cycle;
  if (RegExp(
    r'\b(yearly|annual|annually|12 months|/ ?year|per year|1 year)\b',
  ).hasMatch(lower)) {
    cycle = BillingCycle.yearly;
  } else if (RegExp(r'\b(6 months|half[ -]?yearly)\b').hasMatch(lower)) {
    cycle = BillingCycle.halfYearly;
  } else if (RegExp(r'\b(3 months|quarterly)\b').hasMatch(lower)) {
    cycle = BillingCycle.quarterly;
  } else if (RegExp(r'\b(weekly|per week|/ ?week|7 days)\b').hasMatch(lower)) {
    cycle = BillingCycle.weekly;
  } else if (RegExp(
    r'\b(monthly|per month|/ ?month|1 month|30 days)\b',
  ).hasMatch(lower)) {
    cycle = BillingCycle.monthly;
  }

  // A preset plan at that price names the plan, and its cycle if none said.
  String? planName;
  if (preset != null && amount != null) {
    for (final pl in preset.plans) {
      if ((pl.price - amount).abs() < 0.5 &&
          (cycle == null || pl.cycle == cycle)) {
        planName = pl.name;
        cycle ??= pl.cycle;
        break;
      }
    }
  }

  // When: a date on a "renews / valid till" line is the next renewal;
  // otherwise the first date is taken as the payment date.
  DateTime? date;
  var dateIsRenewal = false;
  for (final line in lines) {
    final d = _firstDate(line);
    if (d == null) continue;
    if (_renewalWords.hasMatch(line)) {
      date = d;
      dateIsRenewal = true;
      break;
    }
    date ??= d;
  }

  return ReceiptGuess(
    preset: preset,
    amount: amount,
    date: date,
    dateIsRenewal: dateIsRenewal,
    cycle: cycle,
    planName: planName,
  );
}

int _year(String y) {
  final n = int.parse(y);
  return n < 100 ? 2000 + n : n;
}

DateTime? _valid(int y, int m, int d) {
  if (m < 1 || m > 12 || d < 1 || d > 31 || y < 2000 || y > 2100) return null;
  final dt = DateTime(y, m, d);
  return dt.month == m ? dt : null; // 31/02 is no date
}

/// The first date in [line]: DD/MM/YYYY (India's order), "23 Oct 2026" or
/// "Oct 23, 2026".
DateTime? _firstDate(String line) {
  final candidates = <(int, DateTime)>[];
  for (final m in _numericDate.allMatches(line)) {
    final d = _valid(
      _year(m.group(3)!),
      int.parse(m.group(2)!),
      int.parse(m.group(1)!),
    );
    if (d != null) candidates.add((m.start, d));
  }
  for (final m in _dayMonthName.allMatches(line)) {
    final mon = _months[m.group(2)!.toLowerCase().substring(0, 3)];
    if (mon == null) continue;
    final d = _valid(_year(m.group(3)!), mon, int.parse(m.group(1)!));
    if (d != null) candidates.add((m.start, d));
  }
  for (final m in _monthNameDay.allMatches(line)) {
    final mon = _months[m.group(1)!.toLowerCase().substring(0, 3)];
    if (mon == null) continue;
    final d = _valid(_year(m.group(3)!), mon, int.parse(m.group(2)!));
    if (d != null) candidates.add((m.start, d));
  }
  if (candidates.isEmpty) return null;
  candidates.sort((a, b) => a.$1.compareTo(b.$1));
  return candidates.first.$2;
}
