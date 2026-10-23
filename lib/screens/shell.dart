import 'package:flutter/material.dart';

import '../data/store.dart';
import '../l10n/strings.dart';
import '../services/receipt_parser.dart';
import 'find_screen.dart';
import 'home_screen.dart';
import 'insights_screen.dart';
import 'settings_screen.dart';

/// The four tabs: Subscriptions, Insights, Find, Settings.
class Shell extends StatefulWidget {
  const Shell({
    super.key,
    required this.store,
    this.pickImage,
    this.readReceipt,
  });

  final SubscriptionStore store;
  final Future<String?> Function()? pickImage;
  final Future<ReceiptGuess> Function(String path)? readReceipt;

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final pages = [
      HomeScreen(
        store: widget.store,
        pickImage: widget.pickImage,
        readReceipt: widget.readReceipt,
      ),
      InsightsScreen(store: widget.store),
      FindScreen(store: widget.store),
      SettingsScreen(store: widget.store),
    ];
    return Scaffold(
      body: IndexedStack(index: _tab, children: pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: [
          NavigationDestination(
            key: const ValueKey('tab-home'),
            icon: const Icon(Icons.subscriptions_outlined),
            selectedIcon: const Icon(Icons.subscriptions),
            label: t('tab_subscriptions'),
          ),
          NavigationDestination(
            key: const ValueKey('tab-insights'),
            icon: const Icon(Icons.insights_outlined),
            selectedIcon: const Icon(Icons.insights),
            label: t('tab_insights'),
          ),
          NavigationDestination(
            key: const ValueKey('tab-find'),
            icon: const Icon(Icons.search),
            label: t('tab_find'),
          ),
          NavigationDestination(
            key: const ValueKey('tab-settings'),
            icon: const Icon(Icons.settings_outlined),
            selectedIcon: const Icon(Icons.settings),
            label: t('tab_settings'),
          ),
        ],
      ),
    );
  }
}
