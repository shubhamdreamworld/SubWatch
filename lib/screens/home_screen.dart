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

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([store, Lang.current]),
      builder: (context, _) {
        final items = store.items;
        final suggestions = store.suggestions;
        final events = store.events;
        // Sections, then the list; the list's rows sit closer together.
        final sections = <Widget>[
          if (events.isNotEmpty) _Detected(store: store, events: events),
          if (items.isEmpty)
            _Welcome(store: store, onAdd: () => _open())
          else
            _Hero(
              store: store,
              yearly: _yearly,
              onPeriod: (y) => setState(() => _yearly = y),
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
        return Scaffold(
          // With nothing listed, the welcome card has its own "add".
          floatingActionButton: items.isEmpty
              ? null
              : FloatingActionButton.extended(
                  key: const ValueKey('add'),
                  onPressed: () => _open(),
                  icon: const Icon(Icons.add),
                  label: Text(t('add_subscription')),
                ),
          body: CustomScrollView(
            slivers: [
              SliverAppBar.large(
                title: Text(t('app_name')),
                actions: [
                  if (items.isNotEmpty)
                    IconButton(
                      key: const ValueKey('calendar'),
                      tooltip: t('calendar_title'),
                      icon: const Icon(Icons.calendar_month_outlined),
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => CalendarScreen(store: store),
                        ),
                      ),
                    ),
                  if (ReceiptReader.supported || widget.readReceipt != null)
                    IconButton(
                      key: const ValueKey('scan'),
                      tooltip: t('scan_tooltip'),
                      icon: _reading
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.document_scanner_outlined),
                      onPressed: _reading ? null : _pickAndRead,
                    ),
                  const SizedBox(width: 4),
                ],
              ),
              if (!store.loaded)
                const SliverFillRemaining(
                  child: Center(child: CircularProgressIndicator()),
                )
              else ...[
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  sliver: SliverList.separated(
                    itemCount: sections.length,
                    itemBuilder: (_, i) => sections[i],
                    separatorBuilder: (_, _) => const SizedBox(height: 16),
                  ),
                ),
                if (items.isNotEmpty)
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                    sliver: SliverToBoxAdapter(
                      child: SectionHead(
                        t('your_subscriptions'),
                        trailing: Text(
                          '${items.length}',
                          style: tt.titleMedium,
                        ),
                      ),
                    ),
                  ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 104),
                  sliver: SliverList.separated(
                    itemCount: items.length,
                    itemBuilder: (_, i) => _SubscriptionTile(
                      key: ValueKey('sub-${items[i].id}'),
                      s: items[i],
                      today: store.today,
                      onTap: () => _open(existing: items[i]),
                    ),
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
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

/// No subscriptions yet: lead with finding them automatically.
class _Welcome extends StatelessWidget {
  const _Welcome({required this.store, required this.onAdd});
  final SubscriptionStore store;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final fg = scheme.onPrimaryContainer;
    final waiting = store.autoDetect;
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: surfaceBox(
        scheme,
        color: scheme.primaryContainer,
        radius: Radii.l,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            waiting ? Icons.hourglass_top_rounded : Icons.auto_awesome,
            size: 36,
            color: fg,
          ),
          const SizedBox(height: 16),
          Text(t('empty_title'), style: tt.headlineSmall?.copyWith(color: fg)),
          const SizedBox(height: 8),
          Text(
            waiting ? t('auto_waiting') : t('empty_body'),
            style: tt.bodyLarge?.copyWith(color: fg),
          ),
          const SizedBox(height: 20),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (canAutoDetect && !waiting)
                FilledButton.icon(
                  key: const ValueKey('auto-setup'),
                  onPressed: () => turnOnAutoDetect(context, store),
                  icon: const Icon(Icons.auto_awesome),
                  label: Text(t('empty_auto_button')),
                ),
              OutlinedButton(
                key: const ValueKey('add-manual'),
                onPressed: onAdd,
                child: Text(t('empty_manual')),
              ),
            ],
          ),
        ],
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
    final tt = Theme.of(context).textTheme;
    final fg = scheme.onSecondaryContainer;
    return Container(
      key: const ValueKey('detected'),
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
      decoration: surfaceBox(scheme, color: scheme.secondaryContainer),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.auto_awesome, color: fg, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  t('detected_title'),
                  style: tt.titleSmall?.copyWith(color: fg),
                ),
              ),
              TextButton(
                key: const ValueKey('detected-ok'),
                onPressed: store.clearEvents,
                child: Text(t('detected_ok')),
              ),
            ],
          ),
          for (final e in events.take(5))
            Padding(
              key: ValueKey('event-${e.subId}-${e.at.millisecondsSinceEpoch}'),
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  ServiceMark(
                    name: e.name,
                    color: Color(
                      presetNamed(e.name)?.color ?? scheme.secondary.toARGB32(),
                    ),
                    size: 32,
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
                          style: tt.bodyMedium?.copyWith(
                            color: fg,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          tp('detected_when', {
                            'date': ddmmyyyy(e.at),
                            'time': clock12(e.at),
                          }),
                          style: tt.bodySmall?.copyWith(color: fg),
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

/// The spend: a month or a year, where it goes, and what is due soon.
class _Hero extends StatelessWidget {
  const _Hero({
    required this.store,
    required this.yearly,
    required this.onPeriod,
  });
  final SubscriptionStore store;
  final bool yearly;
  final ValueChanged<bool> onPeriod;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    // A deep primary card: the one loud surface on the screen.
    final fg = scheme.onPrimary;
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
    final reduce = MediaQuery.of(context).disableAnimations;
    Color colorOf(ServiceShare s) =>
        Color(s.color ?? scheme.primary.toARGB32());
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
      decoration: surfaceBox(
        scheme,
        color: scheme.primary,
        radius: Radii.l,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  t('you_spend'),
                  style: tt.labelLarge?.copyWith(color: fg),
                ),
              ),
              SegmentedButton<bool>(
                key: const ValueKey('period'),
                showSelectedIcon: false,
                style: SegmentedButton.styleFrom(
                  foregroundColor: fg,
                  selectedForegroundColor: scheme.primary,
                  selectedBackgroundColor: fg,
                  side: BorderSide(color: fg.withValues(alpha: 0.5)),
                ),
                segments: [
                  ButtonSegment(
                    value: false,
                    label: Text(
                      t('view_month'),
                      key: const ValueKey('period-month'),
                    ),
                  ),
                  ButtonSegment(
                    value: true,
                    label: Text(
                      t('view_year'),
                      key: const ValueKey('period-year'),
                    ),
                  ),
                ],
                selected: {yearly},
                onSelectionChanged: (v) => onPeriod(v.first),
              ),
            ],
          ),
          const SizedBox(height: 8),
          AnimatedSwitcher(
            duration: reduce
                ? Duration.zero
                : const Duration(milliseconds: 220),
            transitionBuilder: (c, a) => FadeTransition(
              opacity: a,
              child: SlideTransition(
                position: Tween(
                  begin: const Offset(0, 0.15),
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
                  child: Text(
                    rupeesRounded(amount),
                    key: const ValueKey('hero-amount'),
                    maxLines: 1,
                    style: tt.displaySmall?.copyWith(color: fg),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  t(yearly ? 'unit_year' : 'unit_month'),
                  key: const ValueKey('hero-unit'),
                  style: tt.titleMedium?.copyWith(color: fg),
                ),
              ],
            ),
          ),
          Text(
            other,
            key: const ValueKey('hero-other'),
            style: tt.bodyMedium?.copyWith(color: fg.withValues(alpha: 0.8)),
          ),
          if (shares.isNotEmpty) ...[
            const SizedBox(height: 16),
            SpendStrip(
              parts: [
                for (final s in shares) (value: s.monthly, color: colorOf(s)),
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
                      Text(s.name, style: tt.labelMedium?.copyWith(color: fg)),
                    ],
                  ),
                if (shares.length > 4)
                  Text(
                    '+${shares.length - 4}',
                    style: tt.labelMedium?.copyWith(color: fg),
                  ),
              ],
            ),
          ],
          if (due.isNotEmpty) ...[
            const SizedBox(height: 16),
            Container(
              key: const ValueKey('due-soon'),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: surfaceBox(
                scheme,
                color: scheme.surface.withValues(alpha: 0.6),
                radius: Radii.s,
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.notifications_active_outlined,
                    size: 20,
                    color: scheme.tertiary,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          tp('due_soon', {
                            'n': '${due.length}',
                            'amount': rupees(
                              due.fold<double>(0, (a, s) => a + s.price),
                            ),
                          }),
                          style: tt.bodyMedium?.copyWith(
                            color: scheme.onSurface,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          due.map((s) => s.name).join(', '),
                          style: tt.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHead(t('coming_up')),
        if (soon.isEmpty)
          Padding(
            padding: const EdgeInsets.only(left: 4),
            child: Text(t('coming_none'), style: tt.bodyMedium),
          )
        else
          SizedBox(
            height: 150,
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
                return Material(
                  color: hot
                      ? scheme.tertiaryContainer
                      : scheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(Radii.m),
                  child: InkWell(
                    key: ValueKey('upcoming-${s.id}'),
                    borderRadius: BorderRadius.circular(Radii.m),
                    onTap: () => onOpen(s),
                    child: Container(
                      width: 136,
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              DateLeaf(
                                date: s.nextRenewal(today),
                                color: hot
                                    ? scheme.onTertiaryContainer
                                    : scheme.onSurface,
                              ),
                              const Spacer(),
                              ServiceMark(
                                name: s.name,
                                color: serviceColor(s, scheme),
                                size: 30,
                              ),
                            ],
                          ),
                          const Spacer(),
                          Text(
                            s.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: tt.titleSmall,
                          ),
                          Text(
                            rupees(s.price),
                            style: tt.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            s.inTrial(today)
                                ? t('trial_ends')
                                : inDaysText(s.daysUntilRenewal(today)),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: tt.labelSmall?.copyWith(
                              color: hot
                                  ? scheme.onTertiaryContainer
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
    return Container(
      key: const ValueKey('suggestions'),
      padding: const EdgeInsets.all(16),
      decoration: surfaceBox(scheme),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.phone_android, size: 18, color: scheme.primary),
              const SizedBox(width: 8),
              Expanded(child: Text(t('found_title'), style: tt.titleSmall)),
            ],
          ),
          const SizedBox(height: 2),
          Text(t('found_body'), style: tt.bodySmall),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final p in presets)
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: scheme.surface,
                    border: Border.all(color: scheme.outlineVariant),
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
                                size: 26,
                              ),
                              const SizedBox(width: 8),
                              Text(p.name, style: tt.labelLarge),
                              const SizedBox(width: 4),
                              Icon(Icons.add, size: 18, color: scheme.primary),
                            ],
                          ),
                        ),
                      ),
                      IconButton(
                        key: ValueKey('dismiss-${p.id}'),
                        tooltip: t('not_mine'),
                        visualDensity: VisualDensity.compact,
                        iconSize: 18,
                        icon: const Icon(Icons.close),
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
    final tt = Theme.of(context).textTheme;
    final trial = s.inTrial(today);
    final detail = [
      if (s.plan.isNotEmpty) s.plan,
      t('cycle_${s.cycle.wire}'),
    ].join(' · ');
    return Opacity(
      opacity: s.active ? 1 : 0.55,
      child: Material(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(Radii.m),
        child: InkWell(
          borderRadius: BorderRadius.circular(Radii.m),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                ServiceMark(name: s.name, color: serviceColor(s, scheme)),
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
                      Text(
                        detail,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: tt.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      if (trial || s.source == SubSource.detected) ...[
                        const SizedBox(height: 4),
                        Wrap(
                          spacing: 4,
                          runSpacing: 4,
                          children: [
                            if (trial)
                              Tag(
                                text: t('badge_trial'),
                                icon: Icons.card_giftcard,
                              ),
                            if (s.source == SubSource.detected)
                              Tag(
                                text: t('badge_detected'),
                                icon: Icons.auto_awesome,
                              ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      rupees(s.price),
                      style: tt.titleMedium?.copyWith(
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    const SizedBox(height: 4),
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
      ),
    );
  }
}
