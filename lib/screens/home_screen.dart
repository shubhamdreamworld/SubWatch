import 'dart:async';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../data/presets.dart';
import '../data/store.dart';
import '../models/subscription.dart';
import '../platform/device.dart';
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
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('No service, price or date found in that picture. Add it by hand instead.'),
      ));
      return;
    }
    await _open(draft: guess);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final items = store.items;
        final suggestions = store.suggestions;
        return Scaffold(
          appBar: AppBar(
            title: const Text('SubWatch'),
            actions: [
              if (ReceiptReader.supported || widget.readReceipt != null)
                IconButton(
                  key: const ValueKey('scan'),
                  tooltip: 'Read a payment screenshot',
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
            label: const Text('Add subscription'),
          ),
          body: !store.loaded
              ? const Center(child: CircularProgressIndicator())
              : items.isEmpty && suggestions.isEmpty
                  ? const _Empty()
                  : ListView(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                      children: [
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
                          Text('Your subscriptions', style: Theme.of(context).textTheme.titleMedium),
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
    final t = Theme.of(context).textTheme;
    final body = Column(mainAxisSize: MainAxisSize.min, children: [
      if (!compact) ...[
        Icon(Icons.subscriptions_outlined, size: 64, color: Theme.of(context).colorScheme.primary),
        const SizedBox(height: 16),
      ],
      Text('No subscriptions yet', style: t.titleLarge),
      const SizedBox(height: 8),
      Text(
        'Add Netflix, Prime Video, JioHotstar or any other plan you pay for, or read it from a payment '
        'screenshot. SubWatch shows what you spend and reminds you before each renewal.',
        textAlign: TextAlign.center,
        style: t.bodyMedium,
      ),
    ]);
    return compact ? Padding(padding: const EdgeInsets.symmetric(vertical: 24), child: body) : Center(child: Padding(padding: const EdgeInsets.all(32), child: body));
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
    final t = Theme.of(context).textTheme;
    return Card(
      key: const ValueKey('suggestions'),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 8, 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Found on this phone', style: t.titleSmall),
          Text('Tap one you pay for to add it.', style: t.bodySmall),
          const SizedBox(height: 4),
          for (final p in presets)
            ListTile(
              key: ValueKey('suggest-${p.id}'),
              contentPadding: EdgeInsets.zero,
              leading: CircleAvatar(backgroundColor: Color(p.color), radius: 14),
              title: Text(p.name),
              subtitle: p.installHint == null ? null : Text(p.installHint!),
              onTap: () => onAdd(p),
              trailing: IconButton(
                key: ValueKey('dismiss-${p.id}'),
                tooltip: 'Not mine',
                icon: const Icon(Icons.close),
                onPressed: () => onDismiss(p),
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
    final t = Theme.of(context).textTheme;
    final next = store.nextUp;
    return Card(
      color: scheme.primaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('You spend', style: t.labelLarge?.copyWith(color: scheme.onPrimaryContainer)),
          const SizedBox(height: 4),
          Text(
            '${rupeesRounded(store.monthlyTotal)} a month',
            key: const ValueKey('monthly-total'),
            style: t.headlineMedium?.copyWith(color: scheme.onPrimaryContainer, fontWeight: FontWeight.w700),
          ),
          Text(
            '${rupeesRounded(store.yearlyTotal)} a year · ${store.active.length} active',
            key: const ValueKey('yearly-total'),
            style: t.bodyMedium?.copyWith(color: scheme.onPrimaryContainer),
          ),
          if (next != null) ...[
            const Divider(height: 28),
            Text(
              'Next: ${next.name} renews ${inDays(next.daysUntilRenewal(store.today)).toLowerCase()} '
              '(${ddmmyyyy(next.nextRenewal(store.today))}) · ${rupees(next.price)}',
              key: const ValueKey('next-up'),
              style: t.bodyMedium?.copyWith(color: scheme.onPrimaryContainer),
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
        title: Text('${due.length} renewing soon · ${rupees(sum)}',
            style: TextStyle(color: scheme.onTertiaryContainer, fontWeight: FontWeight.w600)),
        subtitle: Text(due.map((s) => s.name).join(', '), style: TextStyle(color: scheme.onTertiaryContainer)),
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
    final subtitle = [
      if (s.plan.isNotEmpty) s.plan,
      '${rupees(s.price)} / ${s.cycle.per}',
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
                    Text(inDays(days),
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: days <= s.remindDaysBefore ? scheme.error : null,
                        )),
                    Text(ddmmyyyy(s.nextRenewal(today)), style: Theme.of(context).textTheme.bodySmall),
                  ],
                )
              : const Text('Paused'),
        ),
      ),
    );
  }
}
