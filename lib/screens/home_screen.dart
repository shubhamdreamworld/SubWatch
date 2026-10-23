import 'dart:async';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../data/presets.dart';
import '../data/store.dart';
import '../l10n/strings.dart';
import '../models/subscription.dart';
import '../platform/device.dart';
import '../services/auto_detect.dart';
import '../services/insights.dart';
import '../services/receipt_parser.dart';
import '../services/receipt_reader.dart';
import '../ui/parts.dart';
import '../ui/theme.dart';
import '../util/format.dart';
import 'auto_setup.dart';
import 'calendar_screen.dart';
import 'edit_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.store,
    this.pickImage,
    this.readReceipt,
  });

  final SubscriptionStore store;

  /// Tests swap these; the phone's gallery and on-device reading otherwise.
  final Future<String?> Function()? pickImage;
  final Future<ReceiptGuess> Function(String path)? readReceipt;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  SubscriptionStore get store => widget.store;
  StreamSubscription<String>? _shares;
  bool _reading = false;
  bool _yearly = false;

  /// The category chip picked; null is "All".
  String? _category;

  @override
  void initState() {
    super.initState();
    // Which of the ready-made services are installed: suggestions.
    Device.instance
        .installed([
          for (final p in kPresets)
            if (p.androidPackage != null) p.androidPackage!,
        ])
        .then(store.setInstalled);
    // A screenshot shared to SubWatch: when it opened the app, and while open.
    Device.instance.takeSharedImage().then((p) {
      if (p != null && mounted) _readFrom(p);
    });
    _shares = Device.instance.sharedImages.listen(_readFrom);
  }

  @override
  void dispose() {
    _shares?.cancel();
    super.dispose();
  }

  Future<void> _open({
    Subscription? existing,
    Preset? preset,
    ReceiptGuess? draft,
  }) => Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => EditScreen(
        store: store,
        existing: existing,
        startPreset: preset,
        draft: draft,
      ),
    ),
  );

  Future<void> _pickAndRead() async {
    final pick =
        widget.pickImage ??
        () async => (await ImagePicker().pickImage(
          source: ImageSource.gallery,
          imageQuality: 90,
        ))?.path;
    final path = await pick();
    if (path != null) await _readFrom(path);
  }

  Future<void> _readFrom(String path) async {
    if (_reading || !mounted) return;
    setState(() => _reading = true);
    ReceiptGuess guess;
    try {
      guess = await (widget.readReceipt ?? ReceiptReader.read)(path);
    } catch (_) {
      guess = const ReceiptGuess();
    }
    if (!mounted) return;
    setState(() => _reading = false);
    if (guess.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(t('scan_nothing'))));
      return;
    }
    await _open(draft: guess);
  }

  /// The category of [s]: its service's, or "Other".
  static String categoryOf(Subscription s) =>
      presetById(s.presetId)?.category ?? 'Other';

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([store, Lang.current]),
      builder: (context, _) {
        final items = store.items;
        final suggestions = store.suggestions;
        final events = store.events;
        final categories = <String>{
          for (final s in items) categoryOf(s),
        }.toList()..sort();
        final picked = _category != null && categories.contains(_category)
            ? _category
            : null;
        final shown = picked == null
            ? items
            : [
                for (final s in items)
                  if (categoryOf(s) == picked) s,
              ];
        final monthlyShown = shown.fold<double>(0, (a, s) => a + s.monthlyCost);
        final sections = <Widget>[
          if (events.isNotEmpty) _Detected(store: store, events: events),
          if (items.isEmpty)
            _Welcome(store: store, onAdd: () => _open())
          else
            _Hero(
              store: store,
              yearly: _yearly,
              onPeriod: (y) => setState(() => _yearly = y),
              onOpen: (s) => _open(existing: s),
            ),
          if (suggestions.isNotEmpty)
            _Suggestions(
              presets: suggestions,
              onAdd: (p) => _open(preset: p),
              onDismiss: (p) => store.dismissSuggestion(p.id),
            ),
          if (items.isNotEmpty)
            _ComingUp(
              store: store,
              onOpen: (s) => _open(existing: s),
            ),
        ];
        final tt = Theme.of(context).textTheme;
        final scheme = Theme.of(context).colorScheme;
        final now = DateTime.now();
        return Scaffold(
          // With nothing listed, the welcome card has its own "add".
          floatingActionButton: items.isEmpty
              ? null
              : FloatingActionButton.extended(
                  key: const ValueKey('add'),
                  onPressed: () => _open(),
                  icon: const Icon(Icons.add_rounded),
                  label: Text(t('add_subscription')),
                ),
          body: CustomScrollView(
            slivers: [
              SliverSafeArea(
                bottom: false,
                sliver: SliverToBoxAdapter(
                  child: ScreenHead(
                    eyebrow:
                        '${greeting(now)} · ${now.day} ${t('month_${now.month}')}',
                    title: t('app_name'),
                    actions: [
                      if (items.isNotEmpty)
                        IconDisc(
                          key: const ValueKey('calendar'),
                          tooltip: t('calendar_title'),
                          icon: const Icon(Icons.calendar_month_outlined),
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => CalendarScreen(store: store),
                            ),
                          ),
                        ),
                      if (ReceiptReader.supported || widget.readReceipt != null)
                        IconDisc(
                          key: const ValueKey('scan'),
                          tooltip: t('scan_tooltip'),
                          busy: _reading,
                          icon: const Icon(Icons.document_scanner_outlined),
                          onTap: _reading ? null : _pickAndRead,
                        ),
                    ],
                  ),
                ),
              ),
              if (!store.loaded)
                const SliverFillRemaining(
                  child: Center(child: CircularProgressIndicator()),
                )
              else ...[
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  sliver: SliverList.separated(
                    itemCount: sections.length,
                    itemBuilder: (_, i) => sections[i],
                    separatorBuilder: (_, _) => const SizedBox(height: 14),
                  ),
                ),
                if (items.isNotEmpty) ...[
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                    sliver: SliverToBoxAdapter(
                      child: SectionHead(
                        t('your_subscriptions'),
                        subtitle: picked == null
                            ? tp('per_month_active', {
                                'amount': rupeesRounded(store.monthlyTotal),
                                'n': '${store.active.length}',
                              })
                            : tp('per_month', {
                                'amount': rupeesRounded(monthlyShown),
                              }),
                        trailing: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: scheme.surfaceContainerHigh,
                            borderRadius: BorderRadius.circular(99),
                          ),
                          child: Text('${shown.length}', style: tt.labelLarge),
                        ),
                      ),
                    ),
                  ),
                  if (categories.length > 1)
                    SliverToBoxAdapter(
                      child: SizedBox(
                        height: 44,
                        child: ListView(
                          scrollDirection: Axis.horizontal,
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          children: [
                            _Chip(
                              label: t('cat_all'),
                              selected: picked == null,
                              onTap: () => setState(() => _category = null),
                            ),
                            for (final c in categories)
                              _Chip(
                                label: c,
                                selected: picked == c,
                                onTap: () => setState(() => _category = c),
                              ),
                          ],
                        ),
                      ),
                    ),
                ],
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 110),
                  sliver: shown.isEmpty && items.isNotEmpty
                      ? SliverToBoxAdapter(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Text(
                              t('nothing_here'),
                              textAlign: TextAlign.center,
                              style: tt.bodyMedium?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        )
                      : SliverList.separated(
                          itemCount: shown.length,
                          itemBuilder: (_, i) => _SubscriptionTile(
                            key: ValueKey('sub-${shown[i].id}'),
                            s: shown[i],
                            today: store.today,
                            onTap: () => _open(existing: shown[i]),
                          ),
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: 10),
                        ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

/// A filter chip: dark when picked, quiet otherwise.
class _Chip extends StatelessWidget {
  const _Chip({
    required this.label,
    required this.selected,
    required this.onTap,
  });
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final reduce = MediaQuery.of(context).disableAnimations;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(99),
          onTap: onTap,
          child: AnimatedContainer(
            duration: reduce ? Duration.zero : Motion.normal,
            curve: Motion.ease,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: BoxDecoration(
              color: selected ? scheme.onSurface : scheme.surfaceContainer,
              borderRadius: BorderRadius.circular(99),
            ),
            child: Text(
              label,
              style: tt.labelLarge?.copyWith(
                color: selected ? scheme.surface : scheme.onSurface,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// No subscriptions yet: lead with finding them automatically.
class _Welcome extends StatelessWidget {
  const _Welcome({required this.store, required this.onAdd});
  final SubscriptionStore store;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final tones = Theme.of(context).tones;
    final tt = Theme.of(context).textTheme;
    final fg = tones.onHero;
    final waiting = store.autoDetect;
    return ClipRRect(
      borderRadius: BorderRadius.circular(Radii.l),
      child: Container(
        decoration: BoxDecoration(gradient: tones.hero),
        child: Stack(
          children: [
            Positioned.fill(child: Sheen(color: Colors.white)),
            Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 52,
                    height: 52,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: tones.lime,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Icon(
                      waiting
                          ? Icons.hourglass_top_rounded
                          : Icons.auto_awesome_rounded,
                      size: 26,
                      color: tones.onLime,
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    t('empty_title'),
                    style: tt.headlineMedium?.copyWith(color: fg),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    waiting ? t('auto_waiting') : t('empty_body'),
                    style: tt.bodyLarge?.copyWith(color: tones.onHeroMuted),
                  ),
                  const SizedBox(height: 22),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      if (canAutoDetect && !waiting)
                        FilledButton.icon(
                          key: const ValueKey('auto-setup'),
                          style: FilledButton.styleFrom(
                            backgroundColor: tones.lime,
                            foregroundColor: tones.onLime,
                          ),
                          onPressed: () => turnOnAutoDetect(context, store),
                          icon: const Icon(Icons.auto_awesome_rounded),
                          label: Text(t('empty_auto_button')),
                        ),
                      OutlinedButton(
                        key: const ValueKey('add-manual'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: fg,
                          side: BorderSide(color: fg.withValues(alpha: 0.5)),
                        ),
                        onPressed: onAdd,
                        child: Text(t('empty_manual')),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// What automatic detection did lately, each with Undo.
class _Detected extends StatelessWidget {
  const _Detected({required this.store, required this.events});
  final SubscriptionStore store;
  final List<DetectEvent> events;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tones = Theme.of(context).tones;
    final tt = Theme.of(context).textTheme;
    return Panel(
      key: const ValueKey('detected'),
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 28,
                height: 28,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: tones.lime,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Icon(
                  Icons.auto_awesome_rounded,
                  color: tones.onLime,
                  size: 16,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(child: Text(t('detected_title'), style: tt.titleSmall)),
              TextButton(
                key: const ValueKey('detected-ok'),
                onPressed: store.clearEvents,
                child: Text(t('detected_ok')),
              ),
            ],
          ),
          const SizedBox(height: 4),
          for (final e in events.take(5))
            Padding(
              key: ValueKey('event-${e.subId}-${e.at.millisecondsSinceEpoch}'),
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(
                children: [
                  ServiceMark(
                    name: e.name,
                    color: Color(
                      presetNamed(e.name)?.color ?? scheme.secondary.toARGB32(),
                    ),
                    size: 34,
                    glow: false,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          tp(
                            e.kind == DecisionKind.added
                                ? 'detected_added'
                                : 'detected_updated',
                            {'name': e.name, 'amount': rupees(e.amount)},
                          ),
                          style: tt.titleSmall,
                        ),
                        Text(
                          tp('detected_when', {
                            'date': ddmmyyyy(e.at),
                            'time': clock12(e.at),
                          }),
                          style: tt.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  TextButton(
                    key: ValueKey('undo-${e.subId}'),
                    onPressed: () => store.undo(e),
                    child: Text(t('undo')),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// The ready-made service called [name], for its colour.
Preset? presetNamed(String name) {
  final n = name.toLowerCase();
  for (final p in kPresets) {
    if (p.name.toLowerCase() == n) return p;
  }
  return null;
}

/// Month / Year, as one pill with a sliding thumb.
class _PeriodToggle extends StatelessWidget {
  const _PeriodToggle({required this.yearly, required this.onChanged});
  final bool yearly;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final tones = Theme.of(context).tones;
    final tt = Theme.of(context).textTheme;
    final reduce = MediaQuery.of(context).disableAnimations;
    Widget seg(String text, Key key, bool on) => Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(99),
        onTap: () => onChanged(key == const ValueKey('period-year')),
        child: Center(
          child: Text(
            text,
            key: key,
            style: tt.labelLarge?.copyWith(
              color: on ? tones.heroBottom : tones.onHero,
            ),
          ),
        ),
      ),
    );
    return Container(
      key: const ValueKey('period'),
      width: 150,
      height: 36,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(99),
      ),
      child: Stack(
        children: [
          AnimatedAlign(
            duration: reduce ? Duration.zero : Motion.normal,
            curve: Motion.ease,
            alignment: yearly ? Alignment.centerRight : Alignment.centerLeft,
            child: FractionallySizedBox(
              widthFactor: 0.5,
              child: Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
            ),
          ),
          Row(
            children: [
              seg(t('view_month'), const ValueKey('period-month'), !yearly),
              seg(t('view_year'), const ValueKey('period-year'), yearly),
            ],
          ),
        ],
      ),
    );
  }
}

/// The spend: a month or a year, where it goes, and what is next.
class _Hero extends StatelessWidget {
  const _Hero({
    required this.store,
    required this.yearly,
    required this.onPeriod,
    required this.onOpen,
  });
  final SubscriptionStore store;
  final bool yearly;
  final ValueChanged<bool> onPeriod;
  final ValueChanged<Subscription> onOpen;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tones = Theme.of(context).tones;
    final tt = Theme.of(context).textTheme;
    final fg = tones.onHero;
    final n = '${store.active.length}';
    final amount = yearly ? store.yearlyTotal : store.monthlyTotal;
    final other = yearly
        ? tp('per_month_active', {
            'amount': rupeesRounded(store.monthlyTotal),
            'n': n,
          })
        : tp('per_year_active', {
            'amount': rupeesRounded(store.yearlyTotal),
            'n': n,
          });
    final shares = byService(store.items);
    final due = store.dueSoon;
    final today = store.today;
    final active = store.active.toList()
      ..sort(
        (a, b) =>
            a.daysUntilRenewal(today).compareTo(b.daysUntilRenewal(today)),
      );
    final next = active.firstOrNull;
    final reduce = MediaQuery.of(context).disableAnimations;
    Color colorOf(ServiceShare s) =>
        Color(s.color ?? scheme.primary.toARGB32());
    return ClipRRect(
      borderRadius: BorderRadius.circular(Radii.l),
      child: Container(
        decoration: BoxDecoration(
          gradient: tones.hero,
          boxShadow: [
            BoxShadow(
              color: tones.heroBottom.withValues(alpha: 0.35),
              blurRadius: 30,
              offset: const Offset(0, 12),
            ),
          ],
        ),
        child: Stack(
          children: [
            Positioned.fill(child: Sheen(color: Colors.white)),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          t('you_spend').toUpperCase(),
                          style: tt.labelMedium?.copyWith(
                            color: tones.onHeroMuted,
                            letterSpacing: 1.4,
                          ),
                        ),
                      ),
                      _PeriodToggle(yearly: yearly, onChanged: onPeriod),
                    ],
                  ),
                  const SizedBox(height: 14),
                  AnimatedSwitcher(
                    duration: reduce ? Duration.zero : Motion.normal,
                    switchInCurve: Motion.ease,
                    transitionBuilder: (c, a) => FadeTransition(
                      opacity: a,
                      child: SlideTransition(
                        position: Tween(
                          begin: const Offset(0, 0.18),
                          end: Offset.zero,
                        ).animate(a),
                        child: c,
                      ),
                    ),
                    child: Row(
                      key: ValueKey(yearly),
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        Flexible(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              rupeesRounded(amount),
                              key: const ValueKey('hero-amount'),
                              maxLines: 1,
                              style: tt.displayMedium?.copyWith(color: fg),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          t(yearly ? 'unit_year' : 'unit_month'),
                          key: const ValueKey('hero-unit'),
                          style: tt.titleMedium?.copyWith(
                            color: tones.onHeroMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    other,
                    key: const ValueKey('hero-other'),
                    style: tt.bodyMedium?.copyWith(color: tones.onHeroMuted),
                  ),
                  if (shares.isNotEmpty) ...[
                    const SizedBox(height: 18),
                    SpendStrip(
                      height: 10,
                      parts: [
                        for (final s in shares)
                          (value: s.monthly, color: colorOf(s)),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 14,
                      runSpacing: 6,
                      children: [
                        for (final s in shares.take(4))
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 8,
                                height: 8,
                                decoration: BoxDecoration(
                                  color: colorOf(s),
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                s.name,
                                style: tt.labelMedium?.copyWith(
                                  color: tones.onHeroMuted,
                                ),
                              ),
                            ],
                          ),
                        if (shares.length > 4)
                          Text(
                            '+${shares.length - 4}',
                            style: tt.labelMedium?.copyWith(
                              color: tones.onHeroMuted,
                            ),
                          ),
                      ],
                    ),
                  ],
                  if (next != null) ...[
                    const SizedBox(height: 18),
                    Material(
                      color: Colors.white.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(Radii.s),
                      child: InkWell(
                        key: due.isNotEmpty
                            ? const ValueKey('due-soon')
                            : const ValueKey('next-up'),
                        borderRadius: BorderRadius.circular(Radii.s),
                        onTap: () => onOpen(next),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(10, 8, 12, 8),
                          child: Row(
                            children: [
                              ServiceMark(
                                name: next.name,
                                color: serviceColor(next, scheme),
                                size: 32,
                                glow: false,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      due.isNotEmpty
                                          ? tp('due_soon', {
                                              'n': '${due.length}',
                                              'amount': rupees(
                                                due.fold<double>(
                                                  0,
                                                  (a, s) => a + s.price,
                                                ),
                                              ),
                                            })
                                          : '${t('next_up')} · ${next.name}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: tt.titleSmall?.copyWith(color: fg),
                                    ),
                                    Text(
                                      due.isNotEmpty
                                          ? due.map((s) => s.name).join(', ')
                                          : '${inDaysText(next.daysUntilRenewal(today))} · ${rupees(next.price)}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: tt.bodySmall?.copyWith(
                                        color: tones.onHeroMuted,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Icon(
                                Icons.chevron_right_rounded,
                                color: tones.onHeroMuted,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Renewals in the next 30 days, as date cards in a row.
class _ComingUp extends StatelessWidget {
  const _ComingUp({required this.store, required this.onOpen});
  final SubscriptionStore store;
  final ValueChanged<Subscription> onOpen;

  @override
  Widget build(BuildContext context) {
    final today = store.today;
    final scheme = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final soon =
        [
          for (final s in store.active)
            if (s.daysUntilRenewal(today) <= 30) s,
        ]..sort(
          (a, b) =>
              a.daysUntilRenewal(today).compareTo(b.daysUntilRenewal(today)),
        );
    final total = soon.fold<double>(0, (a, s) => a + s.price);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHead(
          t('coming_up'),
          subtitle: soon.isEmpty
              ? null
              : tp('cal_month_total', {'amount': rupees(total)}),
        ),
        if (soon.isEmpty)
          Padding(
            padding: const EdgeInsets.only(left: 4),
            child: Text(
              t('coming_none'),
              style: tt.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
            ),
          )
        else
          SizedBox(
            height: 138,
            child: ListView.separated(
              key: const ValueKey('coming-up'),
              scrollDirection: Axis.horizontal,
              clipBehavior: Clip.none,
              itemCount: soon.length,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder: (_, i) {
                final s = soon[i];
                final u = urgencyOf(s, today);
                final hot = u != Urgency.calm;
                final (bg, fg) = urgencyColors(context, u);
                final color = serviceColor(s, scheme);
                return PressScale(
                  key: ValueKey('upcoming-${s.id}'),
                  onTap: () => onOpen(s),
                  child: Panel(
                    color: hot ? bg : null,
                    border: !hot,
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
                    child: SizedBox(
                      width: 116,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              DateLeaf(
                                date: s.nextRenewal(today),
                                color: hot ? fg : scheme.onSurface,
                              ),
                              const Spacer(),
                              ServiceMark(name: s.name, color: color, size: 30),
                            ],
                          ),
                          const Spacer(),
                          Text(
                            s.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: tt.titleSmall?.copyWith(
                              color: hot ? fg : scheme.onSurface,
                            ),
                          ),
                          Text(
                            rupees(s.price),
                            style: tt.titleMedium?.copyWith(
                              color: hot ? fg : scheme.onSurface,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            s.inTrial(today)
                                ? t('trial_ends')
                                : inDaysText(s.daysUntilRenewal(today)),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: tt.labelSmall?.copyWith(
                              color: hot
                                  ? fg.withValues(alpha: 0.85)
                                  : scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
      ],
    );
  }
}

/// "Found on this phone": installed services, one tap to add, or "not mine".
class _Suggestions extends StatelessWidget {
  const _Suggestions({
    required this.presets,
    required this.onAdd,
    required this.onDismiss,
  });

  final List<Preset> presets;
  final void Function(Preset) onAdd;
  final void Function(Preset) onDismiss;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return Panel(
      key: const ValueKey('suggestions'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.phone_android_rounded,
                size: 18,
                color: scheme.primary,
              ),
              const SizedBox(width: 8),
              Expanded(child: Text(t('found_title'), style: tt.titleSmall)),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            t('found_body'),
            style: tt.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final p in presets)
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainer,
                    borderRadius: BorderRadius.circular(Radii.s),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      InkWell(
                        key: ValueKey('suggest-${p.id}'),
                        borderRadius: const BorderRadius.horizontal(
                          left: Radius.circular(Radii.s),
                        ),
                        onTap: () => onAdd(p),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(6, 6, 4, 6),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              ServiceMark(
                                name: p.name,
                                color: Color(p.color),
                                size: 28,
                                glow: false,
                              ),
                              const SizedBox(width: 8),
                              Text(p.name, style: tt.labelLarge),
                              const SizedBox(width: 4),
                              Icon(
                                Icons.add_rounded,
                                size: 18,
                                color: scheme.primary,
                              ),
                            ],
                          ),
                        ),
                      ),
                      IconButton(
                        key: ValueKey('dismiss-${p.id}'),
                        tooltip: t('not_mine'),
                        visualDensity: VisualDensity.compact,
                        iconSize: 18,
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () => onDismiss(p),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SubscriptionTile extends StatelessWidget {
  const _SubscriptionTile({
    super.key,
    required this.s,
    required this.today,
    required this.onTap,
  });

  final Subscription s;
  final DateTime today;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tones = Theme.of(context).tones;
    final tt = Theme.of(context).textTheme;
    final trial = s.inTrial(today);
    final color = serviceColor(s, scheme);
    final detail = [
      if (s.plan.isNotEmpty) s.plan,
      t('cycle_${s.cycle.wire}'),
    ].join(' · ');
    return Opacity(
      opacity: s.active ? 1 : 0.55,
      child: PressScale(
        onTap: onTap,
        child: Panel(
          padding: const EdgeInsets.fromLTRB(12, 12, 14, 12),
          child: Row(
            children: [
              CycleRing(
                progress: s.active ? cycleProgress(s, today) : 0,
                color: color,
                size: 52,
                child: ServiceMark(name: s.name, color: color, size: 38),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      s.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: tt.titleMedium,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      detail,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: tt.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    if (trial || s.source == SubSource.detected) ...[
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 4,
                        runSpacing: 4,
                        children: [
                          if (trial)
                            Tag(
                              text: t('badge_trial'),
                              icon: Icons.card_giftcard_rounded,
                              color: tones.good,
                              onColor: tones.onGood,
                            ),
                          if (s.source == SubSource.detected)
                            Tag(
                              text: t('badge_detected'),
                              icon: Icons.auto_awesome_rounded,
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(rupees(s.price), style: tt.titleMedium),
                  const SizedBox(height: 6),
                  DuePill(
                    text: !s.active
                        ? t('paused')
                        : (trial
                              ? t('trial_ends')
                              : inDaysText(s.daysUntilRenewal(today))),
                    urgency: s.active ? urgencyOf(s, today) : Urgency.calm,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
