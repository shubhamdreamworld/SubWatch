import 'dart:async';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../data/presets.dart';
import '../data/store.dart';
import '../l10n/strings.dart';
import '../models/subscription.dart';
import '../platform/device.dart';
import '../services/auto_detect.dart';
import '../services/receipt_parser.dart';
import '../services/receipt_reader.dart';
import '../util/format.dart';
import 'edit_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.store, this.pickImage, this.readReceipt});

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

  @override
  void initState() {
    super.initState();
    // Which of the ready-made services are installed: suggestions.
    Device.instance
        .installed([for (final p in kPresets) if (p.androidPackage != null) p.androidPackage!])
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

  Future<void> _open({Subscription? existing, Preset? preset, ReceiptGuess? draft}) => Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => EditScreen(store: store, existing: existing, startPreset: preset, draft: draft),
        ),
      );

  Future<void> _pickAndRead() async {
    final pick = widget.pickImage ??
        () async => (await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 90))?.path;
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
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t('scan_nothing'))));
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
        return Scaffold(
          appBar: AppBar(
            title: Text(t('app_name')),
            actions: [
              if (ReceiptReader.supported || widget.readReceipt != null)
                IconButton(
                  key: const ValueKey('scan'),
                  tooltip: t('scan_tooltip'),
                  icon: _reading
                      ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.document_scanner_outlined),
                  onPressed: _reading ? null : _pickAndRead,
                ),
            ],
          ),
          floatingActionButton: FloatingActionButton.extended(
            key: const ValueKey('add'),
            onPressed: () => _open(),
            icon: const Icon(Icons.add),
            label: Text(t('add_subscription')),
          ),
          body: !store.loaded
              ? const Center(child: CircularProgressIndicator())
              : items.isEmpty && suggestions.isEmpty && events.isEmpty
                  ? const _Empty()
                  : ListView(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                      children: [
                        if (events.isNotEmpty) ...[
                          _Detected(store: store, events: events),
                          const SizedBox(height: 16),
                        ],
                        if (suggestions.isNotEmpty) ...[
                          _Suggestions(
                            presets: suggestions,
                            onAdd: (p) => _open(preset: p),
                            onDismiss: (p) => store.dismissSuggestion(p.id),
                          ),
                          const SizedBox(height: 16),
                        ],
                        if (items.isEmpty) const _Empty(compact: true) else _Summary(store: store),
                        if (store.dueSoon.isNotEmpty) ...[
                          const SizedBox(height: 16),
                          _DueSoon(store: store),
                        ],
                        if (items.isNotEmpty) ...[
                          const SizedBox(height: 20),
                          Text(t('your_subscriptions'), style: Theme.of(context).textTheme.titleMedium),
                          const SizedBox(height: 8),
                        ],
                        for (final s in items)
                          _SubscriptionTile(
                            key: ValueKey('sub-${s.id}'),
                            s: s,
                            today: store.today,
                            onTap: () => _open(existing: s),
                          ),
                      ],
                    ),
        );
      },
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({this.compact = false});

  /// Under the suggestions card: no big icon, no centring.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    final body = Column(mainAxisSize: MainAxisSize.min, children: [
      if (!compact) ...[
        Icon(Icons.subscriptions_outlined, size: 64, color: Theme.of(context).colorScheme.primary),
        const SizedBox(height: 16),
      ],
      Text(t('empty_title'), style: tt.titleLarge),
      const SizedBox(height: 8),
      Text(t('empty_body'), textAlign: TextAlign.center, style: tt.bodyMedium),
    ]);
    return compact
        ? Padding(padding: const EdgeInsets.symmetric(vertical: 24), child: body)
        : Center(child: Padding(padding: const EdgeInsets.all(32), child: body));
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
    final shown = events.take(5).toList();
    return Card(
      key: const ValueKey('detected'),
      color: scheme.secondaryContainer,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(Icons.auto_awesome, color: scheme.onSecondaryContainer, size: 20),
            const SizedBox(width: 8),
            Expanded(child: Text(t('detected_title'), style: Theme.of(context).textTheme.titleSmall)),
            TextButton(key: const ValueKey('detected-ok'), onPressed: store.clearEvents, child: Text(t('detected_ok'))),
          ]),
          for (final e in shown)
            ListTile(
              key: ValueKey('event-${e.subId}-${e.at.millisecondsSinceEpoch}'),
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: Text(tp(e.kind == DecisionKind.added ? 'detected_added' : 'detected_updated',
                  {'name': e.name, 'amount': rupees(e.amount)})),
              subtitle: Text(tp('detected_when', {'date': ddmmyyyy(e.at), 'time': clock12(e.at)})),
              trailing: TextButton(
                key: ValueKey('undo-${e.subId}'),
                onPressed: () => store.undo(e),
                child: Text(t('undo')),
              ),
            ),
        ]),
      ),
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary({required this.store});
  final SubscriptionStore store;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final next = store.nextUp;
    return Card(
      color: scheme.primaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(t('you_spend'), style: tt.labelLarge?.copyWith(color: scheme.onPrimaryContainer)),
          const SizedBox(height: 4),
          Text(
            tp('per_month', {'amount': rupeesRounded(store.monthlyTotal)}),
            key: const ValueKey('monthly-total'),
            style: tt.headlineMedium?.copyWith(color: scheme.onPrimaryContainer, fontWeight: FontWeight.w700),
          ),
          Text(
            tp('per_year_active', {'amount': rupeesRounded(store.yearlyTotal), 'n': '${store.active.length}'}),
            key: const ValueKey('yearly-total'),
            style: tt.bodyMedium?.copyWith(color: scheme.onPrimaryContainer),
          ),
          if (next != null) ...[
            const Divider(height: 28),
            Text(
              tp('next_line', {
                'name': next.name,
                'when': inDaysText(next.daysUntilRenewal(store.today)).toLowerCase(),
                'date': ddmmyyyy(next.nextRenewal(store.today)),
                'amount': rupees(next.price),
              }),
              key: const ValueKey('next-up'),
              style: tt.bodyMedium?.copyWith(color: scheme.onPrimaryContainer),
            ),
          ],
        ]),
      ),
    );
  }
}

class _DueSoon extends StatelessWidget {
  const _DueSoon({required this.store});
  final SubscriptionStore store;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final due = store.dueSoon;
    final sum = due.fold<double>(0, (a, s) => a + s.price);
    return Card(
      key: const ValueKey('due-soon'),
      color: scheme.tertiaryContainer,
      child: ListTile(
        leading: Icon(Icons.notifications_active_outlined, color: scheme.onTertiaryContainer),
        title: Text(tp('due_soon', {'n': '${due.length}', 'amount': rupees(sum)}),
            style: TextStyle(color: scheme.onTertiaryContainer, fontWeight: FontWeight.w600)),
        subtitle: Text(due.map((s) => s.name).join(', '), style: TextStyle(color: scheme.onTertiaryContainer)),
      ),
    );
  }
}

/// "Found on this phone": installed services, one tap to add, or "not mine".
class _Suggestions extends StatelessWidget {
  const _Suggestions({required this.presets, required this.onAdd, required this.onDismiss});

  final List<Preset> presets;
  final void Function(Preset) onAdd;
  final void Function(Preset) onDismiss;

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    return Card(
      key: const ValueKey('suggestions'),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 8, 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(t('found_title'), style: tt.titleSmall),
          Text(t('found_body'), style: tt.bodySmall),
          const SizedBox(height: 4),
          for (final p in presets)
            ListTile(
              key: ValueKey('suggest-${p.id}'),
              contentPadding: EdgeInsets.zero,
              leading: CircleAvatar(backgroundColor: Color(p.color), radius: 14),
              title: Text(p.name),
              subtitle: p.installHint == null ? null : Text(tp('found_hint', {'name': p.name})),
              onTap: () => onAdd(p),
              trailing: IconButton(
                key: ValueKey('dismiss-${p.id}'),
                tooltip: t('not_mine'),
                icon: const Icon(Icons.close),
                onPressed: () => onDismiss(p),
              ),
            ),
        ]),
      ),
    );
  }
}

class _SubscriptionTile extends StatelessWidget {
  const _SubscriptionTile({super.key, required this.s, required this.today, required this.onTap});

  final Subscription s;
  final DateTime today;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = Color(s.colorValue ?? presetById(s.presetId)?.color ?? scheme.primary.toARGB32());
    final days = s.daysUntilRenewal(today);
    final trial = s.inTrial(today);
    final subtitle = [
      if (trial) t('badge_trial'),
      if (s.plan.isNotEmpty) s.plan,
      '${rupees(s.price)} / ${t('per_${s.cycle.wire}')}',
      if (s.source == SubSource.detected) t('badge_detected'),
    ].join(' · ');
    return Opacity(
      opacity: s.active ? 1 : 0.5,
      child: Card(
        child: ListTile(
          onTap: onTap,
          leading: CircleAvatar(
            backgroundColor: color,
            foregroundColor: Colors.white,
            child: Text(s.name.isEmpty ? '?' : s.name.characters.first.toUpperCase()),
          ),
          title: Text(s.name),
          subtitle: Text(subtitle),
          trailing: s.active
              ? Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(trial ? t('trial_ends') : inDaysText(days),
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: trial || days <= s.remindDaysBefore ? scheme.error : null,
                        )),
                    Text(ddmmyyyy(s.nextRenewal(today)), style: Theme.of(context).textTheme.bodySmall),
                  ],
                )
              : Text(t('paused')),
        ),
      ),
    );
  }
}
