/// Small pieces every screen shares: a service's mark, the renewal pill, the
/// spend strip, the panel every card sits on, and the header of a screen.
library;

import 'dart:math' as math;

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

/// [c] a little darker, for the bottom of a gradient.
Color deepen(Color c, [double by = 0.22]) {
  final h = HSLColor.fromColor(c);
  return h.withLightness((h.lightness - by).clamp(0.0, 1.0)).toColor();
}

/// [c] a little lighter, for the top of a gradient.
Color lift(Color c, [double by = 0.08]) {
  final h = HSLColor.fromColor(c);
  return h.withLightness((h.lightness + by).clamp(0.0, 1.0)).toColor();
}

/// A rounded square in the service's colour with its initials — no
/// trademarked logos are shipped. The fill is a soft top-lit gradient with
/// a faint halo in the same colour, so a list of them reads as a row of
/// app icons rather than flat tiles.
class ServiceMark extends StatelessWidget {
  const ServiceMark({
    super.key,
    required this.name,
    required this.color,
    this.size = 44,
    this.glow = true,
  });
  final String name;
  final Color color;
  final double size;
  final bool glow;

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
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [lift(color), deepen(color)],
      ),
      borderRadius: BorderRadius.circular(size * 0.3),
      boxShadow: glow
          ? [
              BoxShadow(
                color: color.withValues(alpha: 0.35),
                blurRadius: size * 0.35,
                offset: Offset(0, size * 0.12),
              ),
            ]
          : null,
    ),
    child: Text(
      initials(name),
      style: TextStyle(
        fontFamily: kFont,
        color: onColor(color),
        fontWeight: FontWeight.w800,
        fontSize: size * 0.36,
        letterSpacing: -0.5,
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

/// The (background, foreground) pair for an urgency.
(Color, Color) urgencyColors(BuildContext context, Urgency u) {
  final scheme = Theme.of(context).colorScheme;
  final tones = Theme.of(context).tones;
  return switch (u) {
    Urgency.now => (tones.now, tones.onNow),
    Urgency.soon => (tones.soon, tones.onSoon),
    Urgency.calm => (scheme.surfaceContainerHigh, scheme.onSurfaceVariant),
  };
}

/// "Today", "In 3 days"… in a pill coloured by urgency.
class DuePill extends StatelessWidget {
  const DuePill({super.key, required this.text, required this.urgency});
  final String text;
  final Urgency urgency;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = urgencyColors(context, urgency);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(99),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (urgency != Urgency.calm) ...[
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(color: fg, shape: BoxShape.circle),
            ),
            const SizedBox(width: 6),
          ],
          Text(
            text,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: fg,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

/// A small label chip (Free trial, Detected automatically).
class Tag extends StatelessWidget {
  const Tag({
    super.key,
    required this.text,
    this.icon,
    this.color,
    this.onColor,
  });
  final String text;
  final IconData? icon;
  final Color? color;
  final Color? onColor;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final bg = color ?? scheme.secondaryContainer;
    final fg = onColor ?? scheme.onSecondaryContainer;
    final style = Theme.of(
      context,
    ).textTheme.labelSmall?.copyWith(color: fg, fontWeight: FontWeight.w700);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 12, color: fg),
            const SizedBox(width: 4),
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
    return SizedBox(
      height: height,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < parts.length; i++) ...[
            if (i > 0) const SizedBox(width: 3),
            Expanded(
              flex: (parts[i].value / total * 1000).round().clamp(1, 1000),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: parts[i].color,
                  borderRadius: BorderRadius.circular(height / 2),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// A section heading, with an optional line under it and an action on the
/// right.
class SectionHead extends StatelessWidget {
  const SectionHead(this.text, {super.key, this.subtitle, this.trailing});
  final String text;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 8, 0, 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(text, style: tt.titleLarge),
                if (subtitle != null)
                  Text(
                    subtitle!,
                    style: tt.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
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
          style: tt.headlineMedium?.copyWith(color: color, height: 1),
        ),
        Text(
          t('month_${date.month}').toUpperCase(),
          style: tt.labelSmall?.copyWith(
            color: color.withValues(alpha: 0.8),
            letterSpacing: 1.2,
          ),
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

/// The card every section sits on: the card face, a hairline border and a
/// soft shadow in daylight (none at night, where the border does the work).
class Panel extends StatelessWidget {
  const Panel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.color,
    this.radius = Radii.m,
    this.onTap,
    this.border = true,
  });
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? color;
  final double radius;
  final VoidCallback? onTap;
  final bool border;

  @override
  Widget build(BuildContext context) {
    final tones = Theme.of(context).tones;
    final shape = BorderRadius.circular(radius);
    final body = Padding(padding: padding, child: child);
    // The Material paints the face, so list tiles and ink inside it show;
    // the box outside only casts the shadow.
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: shape,
        boxShadow: [
          BoxShadow(
            color: tones.cardShadow,
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Material(
        color: color ?? tones.card,
        shape: RoundedRectangleBorder(
          borderRadius: shape,
          side: border ? BorderSide(color: tones.cardBorder) : BorderSide.none,
        ),
        clipBehavior: Clip.antiAlias,
        child: onTap == null ? body : InkWell(onTap: onTap, child: body),
      ),
    );
  }
}

/// A figure with a small caption: "₹1,245" over "a month".
class KpiTile extends StatelessWidget {
  const KpiTile({
    super.key,
    required this.value,
    required this.caption,
    this.icon,
    this.color,
    this.valueKey,
  });
  final String value;
  final String caption;
  final IconData? icon;
  final Color? color;
  final Key? valueKey;

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return Panel(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 18, color: color ?? scheme.primary),
            const SizedBox(height: 10),
          ],
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              key: valueKey,
              maxLines: 1,
              style: tt.headlineSmall?.copyWith(
                color: color ?? scheme.onSurface,
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            caption,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: tt.labelMedium?.copyWith(color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

/// A round icon button on a quiet disc, for a screen's top-right actions.
class IconDisc extends StatelessWidget {
  const IconDisc({
    super.key,
    required this.icon,
    required this.onTap,
    this.tooltip,
    this.busy = false,
    this.filled = false,
  });
  final Widget icon;
  final VoidCallback? onTap;
  final String? tooltip;
  final bool busy;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tones = Theme.of(context).tones;
    final button = Material(
      color: filled ? scheme.onSurface : tones.card,
      shape: CircleBorder(side: BorderSide(color: tones.cardBorder)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          width: 44,
          height: 44,
          child: Center(
            child: busy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : IconTheme(
                    data: IconThemeData(
                      size: 22,
                      color: filled ? scheme.surface : scheme.onSurface,
                    ),
                    child: icon,
                  ),
          ),
        ),
      ),
    );
    return tooltip == null ? button : Tooltip(message: tooltip!, child: button);
  }
}

/// The top of a tab: a small line, a big title, actions on the right.
class ScreenHead extends StatelessWidget {
  const ScreenHead({
    super.key,
    required this.title,
    this.eyebrow,
    this.actions = const [],
  });
  final String title;
  final String? eyebrow;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 16, 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (eyebrow != null)
                  Text(
                    eyebrow!,
                    style: tt.labelLarge?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: tt.headlineMedium,
                ),
              ],
            ),
          ),
          for (var i = 0; i < actions.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            actions[i],
          ],
        ],
      ),
    );
  }
}

/// Scales down a touch while pressed, like a physical key.
class PressScale extends StatefulWidget {
  const PressScale({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
  });
  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  State<PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<PressScale> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.of(context).disableAnimations;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => setState(() => _down = true),
      onTapUp: (_) => setState(() => _down = false),
      onTapCancel: () => setState(() => _down = false),
      onTap: widget.onTap,
      onLongPress: widget.onLongPress,
      child: AnimatedScale(
        scale: _down ? 0.97 : 1,
        duration: reduce ? Duration.zero : Motion.fast,
        curve: Curves.easeOut,
        child: widget.child,
      ),
    );
  }
}

/// Faint circles in the corner of the hero, so the gradient has depth.
class Sheen extends StatelessWidget {
  const Sheen({super.key, required this.color});
  final Color color;

  @override
  Widget build(BuildContext context) =>
      IgnorePointer(child: CustomPaint(painter: _SheenPainter(color)));
}

class _SheenPainter extends CustomPainter {
  _SheenPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = color.withValues(alpha: 0.10);
    canvas.drawCircle(
      Offset(size.width * 0.92, -size.height * 0.1),
      size.width * 0.42,
      p,
    );
    canvas.drawCircle(
      Offset(size.width * 0.78, size.height * 0.95),
      size.width * 0.26,
      p..color = color.withValues(alpha: 0.07),
    );
    canvas.drawCircle(
      Offset(-size.width * 0.05, size.height * 0.85),
      size.width * 0.2,
      p..color = color.withValues(alpha: 0.06),
    );
  }

  @override
  bool shouldRepaint(_SheenPainter old) => old.color != color;
}

/// A thin ring showing how much of the billing cycle has run, the service's
/// mark in the middle.
class CycleRing extends StatelessWidget {
  const CycleRing({
    super.key,
    required this.progress,
    required this.color,
    required this.child,
    this.size = 48,
  });
  final double progress;
  final Color color;
  final Widget child;
  final double size;

  @override
  Widget build(BuildContext context) {
    final track = Theme.of(context).colorScheme.surfaceContainerHigh;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          CustomPaint(
            size: Size.square(size),
            painter: _RingPainter(progress.clamp(0, 1), color, track),
          ),
          child,
        ],
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.progress, this.color, this.track);
  final double progress;
  final Color color;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 3.0;
    final rect = Rect.fromCircle(
      center: size.center(Offset.zero),
      radius: size.shortestSide / 2 - stroke / 2,
    );
    canvas.drawArc(
      rect,
      0,
      2 * math.pi,
      false,
      Paint()
        ..color = track
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke,
    );
    canvas.drawArc(
      rect,
      -math.pi / 2,
      2 * math.pi * progress,
      false,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = stroke,
    );
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.progress != progress || old.color != color || old.track != track;
}

/// Share of the current billing cycle already elapsed, 0 at the last renewal
/// and 1 on renewal day.
double cycleProgress(Subscription s, DateTime today) {
  final next = s.nextRenewal(today);
  final days = next.difference(dayOf(today)).inDays;
  final len = s.cycle == BillingCycle.weekly
      ? 7
      : next.difference(addMonths(next, -s.cycle.months)).inDays;
  if (len <= 0) return 1;
  return (1 - days / len).clamp(0, 1);
}

/// "Good morning" / "Good afternoon" / "Good evening", by the clock.
String greeting(DateTime now) {
  final h = now.hour;
  if (h < 12) return t('greet_morning');
  if (h < 17) return t('greet_afternoon');
  return t('greet_evening');
}
