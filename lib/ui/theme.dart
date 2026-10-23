/// SubWatch's look.
///
/// One brand green, deep and calm, carried by a seed scheme; a single loud
/// surface per screen (the gradient "spend" card); everything else on quiet
/// tonal panels with hairline borders and a soft shadow in daylight. Figures
/// are tabular so columns of money line up. Plus Jakarta Sans gives titles
/// and numbers their shape; body text keeps the phone's own font so Hindi and
/// Punjabi read naturally.
library;

import 'package:flutter/material.dart';

const Color kSeed = Color(0xFF0E9C84);

/// Corner sizes, one scale for the whole app.
abstract final class Radii {
  static const double xs = 10;
  static const double s = 14;
  static const double m = 22;
  static const double l = 30;
  static const double xl = 36;
}

/// Spacing scale.
abstract final class Gap {
  static const double xs = 4;
  static const double s = 8;
  static const double m = 16;
  static const double l = 24;
  static const double xl = 32;
}

/// Durations: nothing in the UI takes longer than [slow].
abstract final class Motion {
  static const Duration fast = Duration(milliseconds: 140);
  static const Duration normal = Duration(milliseconds: 220);
  static const Duration slow = Duration(milliseconds: 320);
  static const Curve ease = Curves.easeOutCubic;
  static const Curve spring = Curves.easeOutBack;
}

/// Colours Material 3 has no name for: the hero gradient, the lime accent,
/// the card face and its shadow, the urgency pair.
@immutable
class Tones extends ThemeExtension<Tones> {
  const Tones({
    required this.heroTop,
    required this.heroBottom,
    required this.onHero,
    required this.onHeroMuted,
    required this.lime,
    required this.onLime,
    required this.card,
    required this.cardBorder,
    required this.cardShadow,
    required this.now,
    required this.onNow,
    required this.soon,
    required this.onSoon,
    required this.good,
    required this.onGood,
  });

  final Color heroTop;
  final Color heroBottom;
  final Color onHero;
  final Color onHeroMuted;
  final Color lime;
  final Color onLime;
  final Color card;
  final Color cardBorder;
  final Color cardShadow;
  final Color now;
  final Color onNow;
  final Color soon;
  final Color onSoon;
  final Color good;
  final Color onGood;

  LinearGradient get hero => LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [heroTop, heroBottom],
  );

  static const Tones light = Tones(
    heroTop: Color(0xFF0F8F79),
    heroBottom: Color(0xFF063D38),
    onHero: Colors.white,
    onHeroMuted: Color(0xCCFFFFFF),
    lime: Color(0xFFC6F56A),
    onLime: Color(0xFF13250A),
    card: Colors.white,
    cardBorder: Color(0x14102A26),
    cardShadow: Color(0x1A0A3A33),
    now: Color(0xFFFFE1DD),
    onNow: Color(0xFF8A1E12),
    soon: Color(0xFFFFEFC7),
    onSoon: Color(0xFF6F4A00),
    good: Color(0xFFDDF6E4),
    onGood: Color(0xFF0F5A2E),
  );

  static const Tones dark = Tones(
    heroTop: Color(0xFF12A68C),
    heroBottom: Color(0xFF07302C),
    onHero: Colors.white,
    onHeroMuted: Color(0xB8FFFFFF),
    lime: Color(0xFFC6F56A),
    onLime: Color(0xFF13250A),
    card: Color(0xFF151C1B),
    cardBorder: Color(0x16FFFFFF),
    cardShadow: Color(0x00000000),
    now: Color(0xFF4A1A15),
    onNow: Color(0xFFFFB4A8),
    soon: Color(0xFF4A3608),
    onSoon: Color(0xFFFFD98A),
    good: Color(0xFF123A24),
    onGood: Color(0xFF9FE3B6),
  );

  @override
  Tones copyWith({
    Color? heroTop,
    Color? heroBottom,
    Color? onHero,
    Color? onHeroMuted,
    Color? lime,
    Color? onLime,
    Color? card,
    Color? cardBorder,
    Color? cardShadow,
    Color? now,
    Color? onNow,
    Color? soon,
    Color? onSoon,
    Color? good,
    Color? onGood,
  }) => Tones(
    heroTop: heroTop ?? this.heroTop,
    heroBottom: heroBottom ?? this.heroBottom,
    onHero: onHero ?? this.onHero,
    onHeroMuted: onHeroMuted ?? this.onHeroMuted,
    lime: lime ?? this.lime,
    onLime: onLime ?? this.onLime,
    card: card ?? this.card,
    cardBorder: cardBorder ?? this.cardBorder,
    cardShadow: cardShadow ?? this.cardShadow,
    now: now ?? this.now,
    onNow: onNow ?? this.onNow,
    soon: soon ?? this.soon,
    onSoon: onSoon ?? this.onSoon,
    good: good ?? this.good,
    onGood: onGood ?? this.onGood,
  );

  @override
  Tones lerp(Tones? other, double t) {
    if (other == null) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t)!;
    return Tones(
      heroTop: l(heroTop, other.heroTop),
      heroBottom: l(heroBottom, other.heroBottom),
      onHero: l(onHero, other.onHero),
      onHeroMuted: l(onHeroMuted, other.onHeroMuted),
      lime: l(lime, other.lime),
      onLime: l(onLime, other.onLime),
      card: l(card, other.card),
      cardBorder: l(cardBorder, other.cardBorder),
      cardShadow: l(cardShadow, other.cardShadow),
      now: l(now, other.now),
      onNow: l(onNow, other.onNow),
      soon: l(soon, other.soon),
      onSoon: l(onSoon, other.onSoon),
      good: l(good, other.good),
      onGood: l(onGood, other.onGood),
    );
  }
}

extension TonesOf on ThemeData {
  Tones get tones => extension<Tones>() ?? Tones.light;
}

const String kFont = 'Jakarta';
const List<FontFeature> kTabular = [FontFeature.tabularFigures()];

ThemeData buildTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final scheme =
      ColorScheme.fromSeed(
        seedColor: kSeed,
        brightness: brightness,
        dynamicSchemeVariant: DynamicSchemeVariant.tonalSpot,
      ).copyWith(
        surface: dark ? const Color(0xFF0E1413) : const Color(0xFFF4F7F6),
        onSurface: dark ? const Color(0xFFE6EBEA) : const Color(0xFF14201E),
        surfaceContainerLowest: dark
            ? const Color(0xFF0A0F0E)
            : const Color(0xFFFFFFFF),
        surfaceContainerLow: dark
            ? const Color(0xFF151C1B)
            : const Color(0xFFFFFFFF),
        surfaceContainer: dark
            ? const Color(0xFF1A2221)
            : const Color(0xFFEDF2F1),
        surfaceContainerHigh: dark
            ? const Color(0xFF212A29)
            : const Color(0xFFE4EBE9),
        surfaceContainerHighest: dark
            ? const Color(0xFF293332)
            : const Color(0xFFDCE4E2),
      );
  final tones = dark ? Tones.dark : Tones.light;
  final base = ThemeData(
    colorScheme: scheme,
    useMaterial3: true,
    brightness: brightness,
  );
  final tt = base.textTheme;
  TextStyle? jakarta(
    TextStyle? s, {
    required FontWeight weight,
    double? spacing,
    double? height,
    bool tabular = true,
  }) => s?.copyWith(
    fontFamily: kFont,
    fontWeight: weight,
    letterSpacing: spacing,
    height: height,
    fontFeatures: tabular ? kTabular : null,
  );
  return base.copyWith(
    extensions: [tones],
    scaffoldBackgroundColor: scheme.surface,
    splashFactory: InkSparkle.splashFactory,
    textTheme: tt.copyWith(
      displayLarge: jakarta(
        tt.displayLarge,
        weight: FontWeight.w800,
        spacing: -2,
        height: 1,
      ),
      displayMedium: jakarta(
        tt.displayMedium,
        weight: FontWeight.w800,
        spacing: -1.6,
        height: 1.02,
      ),
      displaySmall: jakarta(
        tt.displaySmall,
        weight: FontWeight.w800,
        spacing: -1.2,
        height: 1.05,
      ),
      headlineLarge: jakarta(
        tt.headlineLarge,
        weight: FontWeight.w800,
        spacing: -0.8,
      ),
      headlineMedium: jakarta(
        tt.headlineMedium,
        weight: FontWeight.w800,
        spacing: -0.6,
      ),
      headlineSmall: jakarta(
        tt.headlineSmall,
        weight: FontWeight.w700,
        spacing: -0.4,
      ),
      titleLarge: jakarta(
        tt.titleLarge,
        weight: FontWeight.w700,
        spacing: -0.2,
      ),
      titleMedium: jakarta(tt.titleMedium, weight: FontWeight.w700, spacing: 0),
      titleSmall: jakarta(tt.titleSmall, weight: FontWeight.w600, spacing: 0),
      labelLarge: jakarta(tt.labelLarge, weight: FontWeight.w700, spacing: 0.1),
      labelMedium: jakarta(
        tt.labelMedium,
        weight: FontWeight.w600,
        spacing: 0.2,
      ),
      labelSmall: jakarta(tt.labelSmall, weight: FontWeight.w600, spacing: 0.3),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.surface,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: jakarta(
        tt.titleLarge,
        weight: FontWeight.w800,
        spacing: -0.3,
      )?.copyWith(color: scheme.onSurface),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: tones.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Radii.m),
        side: BorderSide(color: tones.cardBorder),
      ),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: scheme.onSurface,
      foregroundColor: scheme.surface,
      elevation: 4,
      highlightElevation: 6,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Radii.m),
      ),
      extendedTextStyle: jakarta(tt.labelLarge, weight: FontWeight.w700),
      extendedPadding: const EdgeInsets.symmetric(horizontal: 20),
    ),
    navigationBarTheme: NavigationBarThemeData(
      height: 72,
      elevation: 0,
      backgroundColor: scheme.surface,
      surfaceTintColor: Colors.transparent,
      indicatorColor: scheme.onSurface,
      indicatorShape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Radii.s),
      ),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) =>
            jakarta(
              tt.labelMedium,
              weight: states.contains(WidgetState.selected)
                  ? FontWeight.w700
                  : FontWeight.w600,
            )?.copyWith(
              color: states.contains(WidgetState.selected)
                  ? scheme.onSurface
                  : scheme.onSurfaceVariant,
            ),
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          color: states.contains(WidgetState.selected)
              ? scheme.surface
              : scheme.onSurfaceVariant,
          size: 24,
        ),
      ),
    ),
    chipTheme: base.chipTheme.copyWith(
      backgroundColor: scheme.surfaceContainer,
      selectedColor: scheme.onSurface,
      side: BorderSide.none,
      labelStyle: jakarta(tt.labelLarge, weight: FontWeight.w600),
      secondaryLabelStyle: jakarta(
        tt.labelLarge,
        weight: FontWeight.w700,
      )?.copyWith(color: scheme.surface),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(99)),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      showCheckmark: false,
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        visualDensity: VisualDensity.compact,
        textStyle: WidgetStatePropertyAll(
          jakarta(tt.labelLarge, weight: FontWeight.w700),
        ),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: scheme.onSurface,
        foregroundColor: scheme.surface,
        minimumSize: const Size(64, 52),
        padding: const EdgeInsets.symmetric(horizontal: 22),
        textStyle: jakarta(tt.labelLarge, weight: FontWeight.w700),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.s),
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: scheme.onSurface,
        minimumSize: const Size(64, 52),
        side: BorderSide(color: scheme.outlineVariant),
        padding: const EdgeInsets.symmetric(horizontal: 22),
        textStyle: jakarta(tt.labelLarge, weight: FontWeight.w700),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.s),
        ),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: scheme.primary,
        textStyle: jakarta(tt.labelLarge, weight: FontWeight.w700),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.xs),
        ),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: scheme.surfaceContainer,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(Radii.s),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(Radii.s),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(Radii.s),
        borderSide: BorderSide(color: scheme.primary, width: 1.6),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(Radii.s),
        borderSide: BorderSide(color: scheme.error, width: 1.2),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(Radii.s),
        borderSide: BorderSide(color: scheme.error, width: 1.6),
      ),
      labelStyle: tt.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
      floatingLabelStyle: jakarta(
        tt.labelLarge,
        weight: FontWeight.w700,
      )?.copyWith(color: scheme.primary),
    ),
    listTileTheme: ListTileThemeData(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Radii.s),
      ),
      titleTextStyle: jakarta(
        tt.titleSmall,
        weight: FontWeight.w600,
      )?.copyWith(color: scheme.onSurface),
      subtitleTextStyle: tt.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (s) =>
            s.contains(WidgetState.selected) ? scheme.surface : scheme.outline,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected)
            ? scheme.onSurface
            : scheme.surfaceContainerHighest,
      ),
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
    ),
    dividerTheme: DividerThemeData(
      color: scheme.outlineVariant.withValues(alpha: 0.5),
      space: 1,
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Radii.s),
      ),
    ),
    dialogTheme: DialogThemeData(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Radii.l),
      ),
      titleTextStyle: jakarta(
        tt.headlineSmall,
        weight: FontWeight.w700,
      )?.copyWith(color: scheme.onSurface),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.l)),
      ),
      backgroundColor: scheme.surface,
      showDragHandle: true,
    ),
    datePickerTheme: DatePickerThemeData(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Radii.l),
      ),
    ),
  );
}
