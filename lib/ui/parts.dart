/// Small pieces every screen shares: a service's mark, the renewal pill, the
/// spend strip.
library;

import 'package:flutter/material.dart';

import '../data/presets.dart';
import '../l10n/strings.dart';
import '../models/subscription.dart';
import '../util/format.dart';
import 'theme.dart';

/// The colour SubWatch draws [s] in: its own, its service's, or the theme's.
Color serviceColor(Subscription s, ColorScheme scheme) => Color(
  s.colorValue ?? presetById(s.presetId)?.color ?? scheme.primary.toARGB32(),
);

/// White or near-black, whichever reads on [bg].
Color onColor(Color bg) =>
    bg.computeLuminance() > 0.45 ? const Color(0xFF14181A) : Colors.white;

/// A rounded square in the service's colour with its initials — no
/// trademarked logos are shipped.
class ServiceMark extends StatelessWidget {
  const ServiceMark({
    super.key,
    required this.name,
    required this.color,
    this.size = 44,
  });
  final String name;
  final Color color;
  final double size;

  static String initials(String name) {
    final words = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();
    if (words.isEmpty) return '?';
    if (words.length == 1) {
      return words.first.characters.take(2).toString().toUpperCase();
    }
    return (words[0].characters.first + words[1].characters.first)
        .toUpperCase();
  }

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(size * 0.3),
    ),
    child: Text(
      initials(name),
      style: TextStyle(
        color: onColor(color),
        fontWeight: FontWeight.w800,
        fontSize: size * 0.36,
        height: 1,
      ),
    ),
  );
}

/// How urgent a renewal is.
enum Urgency { calm, soon, now }

Urgency urgencyOf(Subscription s, DateTime today) {
  final days = s.daysUntilRenewal(today);
  if (s.inTrial(today) && days <= 3) return Urgency.now;
  if (days <= 1) return Urgency.now;
  if (days <= (s.remindDaysBefore < 3 ? 3 : s.remindDaysBefore)) {
    return Urgency.soon;
  }
  return Urgency.calm;
}

/// "Today", "In 3 days"… in a pill coloured by urgency.
class DuePill extends StatelessWidget {
  const DuePill({super.key, required this.text, required this.urgency});
  final String text;
  final Urgency urgency;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (bg, fg) = switch (urgency) {
      Urgency.now => (scheme.errorContainer, scheme.onErrorContainer),
      Urgency.soon => (scheme.tertiaryContainer, scheme.onTertiaryContainer),
      Urgency.calm => (scheme.surfaceContainerHighest, scheme.onSurfaceVariant),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(99),
      ),
      child: Text(
        text,
        style: Theme.of(context).textTheme.labelMedium?.copyWith(
          color: fg,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

/// A small label chip (Free trial, Detected automatically).
class Tag extends StatelessWidget {
  const Tag({super.key, required this.text, this.icon});
  final String text;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final style = Theme.of(context).textTheme.labelSmall?.copyWith(
      color: scheme.onSecondaryContainer,
      fontWeight: FontWeight.w600,
    );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: scheme.secondaryContainer,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 12, color: scheme.onSecondaryContainer),
            const SizedBox(width: 3),
          ],
          Text(text, style: style),
        ],
      ),
    );
  }
}

/// Each service's share of the monthly spend, as one coloured strip.
class SpendStrip extends StatelessWidget {
  const SpendStrip({super.key, required this.parts, this.height = 12});
  final List<({double value, Color color})> parts;
  final double height;

  @override
  Widget build(BuildContext context) {
    final total = parts.fold<double>(0, (a, p) => a + p.value);
    if (total <= 0) return SizedBox(height: height);
    return ClipRRect(
      borderRadius: BorderRadius.circular(height / 2),
      child: SizedBox(
        height: height,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < parts.length; i++) ...[
              if (i > 0) const SizedBox(width: 2),
              Expanded(
                flex: (parts[i].value / total * 1000).round().clamp(1, 1000),
                child: ColoredBox(color: parts[i].color),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// A section heading with an optional action on the right.
class SectionHead extends StatelessWidget {
  const SectionHead(this.text, {super.key, this.trailing});
  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 8, 0, 8),
    child: Row(
      children: [
        Expanded(
          child: Text(text, style: Theme.of(context).textTheme.titleMedium),
        ),
        ?trailing,
      ],
    ),
  );
}

/// A date as a small calendar leaf: "28" over "Oct".
class DateLeaf extends StatelessWidget {
  const DateLeaf({super.key, required this.date, required this.color});
  final DateTime date;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${date.day}',
          style: tt.headlineSmall?.copyWith(
            color: color,
            height: 1,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        Text(
          t('month_${date.month}'),
          style: tt.labelMedium?.copyWith(color: color),
        ),
      ],
    );
  }
}

/// The price with its cycle: "₹499 / month".
String priceLine(Subscription s) =>
    '${rupees(s.price)} / ${t('per_${s.cycle.wire}')}';

/// The container shape used for lifted surfaces.
BoxDecoration surfaceBox(
  ColorScheme scheme, {
  Color? color,
  double radius = Radii.m,
}) => BoxDecoration(
  color: color ?? scheme.surfaceContainerLow,
  borderRadius: BorderRadius.circular(radius),
);
