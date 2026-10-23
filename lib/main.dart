import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'data/store.dart';
import 'l10n/strings.dart';
import 'platform/device.dart';
import 'screens/shell.dart';
import 'services/auto_detect.dart';
import 'services/reminders.dart';
import 'services/widget_sync.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Lang.load();
  final store = SubscriptionStore()..load();
  ReminderSync(store);
  WidgetSync(store);
  AutoDetectSync(store);
  runApp(SubWatchApp(store: store));
}

/// Keeps the phone's reminders in step with the subscriptions: replanned a
/// moment after every change (and once at launch, and when the language
/// changes), and the notification permission asked for the first time a
/// reminder is actually needed.
class ReminderSync {
  ReminderSync(this.store) {
    store.addListener(_changed);
    Lang.current.addListener(_changed);
  }

  static const String _askedKey = 'subwatch.notifications.asked.v1';

  final SubscriptionStore store;
  Timer? _debounce;

  void _changed() {
    if (!store.loaded || !Reminders.supported) return;
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 600), _sync);
  }

  Future<void> _sync() async {
    final needed = store.active.any((s) => s.remindDaysBefore > 0);
    if (needed) {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(_askedKey) != true) {
        await prefs.setBool(_askedKey, true);
        await Reminders.instance.requestPermission();
      }
    }
    await Reminders.instance.replan(store.items);
  }
}

/// Automatic detection: the payment notifications Android kept are read when
/// SubWatch opens and every time it comes back to the screen. With
/// detection off they are thrown away unread.
class AutoDetectSync {
  AutoDetectSync(this.store) {
    store.addListener(_firstLoad);
    _life = AppLifecycleListener(onResume: _run);
  }

  final SubscriptionStore store;
  late final AppLifecycleListener _life;
  bool _ranOnce = false;
  bool _running = false;

  void _firstLoad() {
    if (_ranOnce || !store.loaded) return;
    _ranOnce = true;
    _run();
  }

  Future<void> _run() async {
    if (_running || !store.loaded) return;
    _running = true;
    try {
      final raw = await Device.instance.takeDetected();
      if (!store.autoDetect || raw.isEmpty) return;
      await store.applyDetected([for (final m in raw) ?SeenNotification.fromMap(m)]);
    } finally {
      _running = false;
    }
  }

  void dispose() => _life.dispose();
}

class SubWatchApp extends StatelessWidget {
  const SubWatchApp({super.key, required this.store});

  final SubscriptionStore store;

  @override
  Widget build(BuildContext context) {
    const seed = Color(0xFF3949AB);
    return ValueListenableBuilder<String>(
      valueListenable: Lang.current,
      builder: (context, lang, _) => MaterialApp(
        title: 'SubWatch',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: seed), useMaterial3: true),
        darkTheme: ThemeData(
          colorScheme: ColorScheme.fromSeed(seedColor: seed, brightness: Brightness.dark),
          useMaterial3: true,
        ),
        home: Shell(store: store),
      ),
    );
  }
}
