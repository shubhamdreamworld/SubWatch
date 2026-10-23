/// Rupees the Indian way and dates as DD/MM/YYYY.
library;

import 'package:intl/intl.dart';

final NumberFormat _rupees = NumberFormat.currency(locale: 'en_IN', symbol: '₹', decimalDigits: 0);
final NumberFormat _rupeesPaise = NumberFormat.currency(locale: 'en_IN', symbol: '₹', decimalDigits: 2);

/// ₹1,49,999 — whole rupees unless there are paise.
String rupees(double v) => v == v.roundToDouble() ? _rupees.format(v) : _rupeesPaise.format(v);

/// ₹149, rounded, for totals.
String rupeesRounded(double v) => _rupees.format(v.round());

String ddmmyyyy(DateTime d) => DateFormat('dd/MM/yyyy').format(d);

/// "Today", "Tomorrow", "In 5 days".
String inDays(int days) => switch (days) {
      0 => 'Today',
      1 => 'Tomorrow',
      _ => 'In $days days',
    };
