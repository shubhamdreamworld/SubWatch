/// Rupees the Indian way, dates as DD/MM/YYYY, times on the 12-hour clock.
library;

import 'package:intl/intl.dart';

import '../l10n/strings.dart';

final NumberFormat _rupees = NumberFormat.currency(
  locale: 'en_IN',
  symbol: '₹',
  decimalDigits: 0,
);
final NumberFormat _rupeesPaise = NumberFormat.currency(
  locale: 'en_IN',
  symbol: '₹',
  decimalDigits: 2,
);

/// ₹1,49,999 — whole rupees unless there are paise.
String rupees(double v) =>
    v == v.roundToDouble() ? _rupees.format(v) : _rupeesPaise.format(v);

/// ₹149, rounded, for totals.
String rupeesRounded(double v) => _rupees.format(v.round());

String ddmmyyyy(DateTime d) => DateFormat('dd/MM/yyyy').format(d);

/// 9:05 am — the 12-hour clock.
String clock12(DateTime d) {
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  final m = d.minute.toString().padLeft(2, '0');
  return '$h:$m ${d.hour < 12 ? 'am' : 'pm'}';
}

/// "Today", "Tomorrow", "In 5 days", in the chosen language.
String inDaysText(int days) => switch (days) {
  0 => t('today'),
  1 => t('tomorrow'),
  _ => tp('in_days', {'n': '$days'}),
};

/// "Oct 2026" for a month heading.
String monthYear(DateTime d) => '${t('month_${d.month}')} ${d.year}';
