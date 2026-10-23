import 'package:flutter/material.dart';

import '../data/presets.dart';
import '../data/store.dart';
import '../models/subscription.dart';
import '../util/format.dart';
import 'edit_screen.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, required this.store});

  final SubscriptionStore store;

  Future<void> _open(BuildContext context, [Subscription? s]) => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => EditScreen(store: store, existing: s)),
      );

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final items = store.items;
        return Scaffold(
          appBar: AppBar(title: const Text('SubWatch')),
          floatingActionButton: FloatingActionButton.extended(
            key: const ValueKey('add'),
            onPressed: () => _open(context),
            icon: const Icon(Icons.add),
            label: const Text('Add subscription'),
          ),
          body: !store.loaded
              ? const Center(child: CircularProgressIndicator())
              : items.isEmpty
                  ? const _Empty()
                  : ListView(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                      children: [
                        _Summary(store: store),
                        if (store.dueSoon.isNotEmpty) ...[
                          const SizedBox(height: 16),
                          _DueSoon(store: store),
                        ],
                        const SizedBox(height: 20),
                        Text('Your subscriptions', style: Theme.of(context).textTheme.titleMedium),
                        const SizedBox(height: 8),
                        for (final s in items)
                          _SubscriptionTile(
                            key: ValueKey('sub-${s.id}'),
                            s: s,
                            today: store.today,
                            onTap: () => _open(context, s),
                          ),
                      ],
                    ),
        );
      },
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.subscriptions_outlined, size: 64, color: Theme.of(context).colorScheme.primary),
          const SizedBox(height: 16),
          Text('No subscriptions yet', style: t.titleLarge),
          const SizedBox(height: 8),
          Text(
            'Add Netflix, Prime Video, JioHotstar or any other plan you pay for. '
            'SubWatch shows what you spend and reminds you before each renewal.',
            textAlign: TextAlign.center,
            style: t.bodyMedium,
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
