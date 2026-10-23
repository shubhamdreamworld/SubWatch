import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'data/store.dart';
import 'screens/home_screen.dart';
import 'services/reminders.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final store = SubscriptionStore()..load();
  ReminderSync(store);
  runApp(SubWatchApp(store: store));
}

/// Keeps the phone's reminders in step with the subscriptions: replanned a
/// moment after every change (and once at launch), and the notification
/// permission asked for the first time a reminder is actually needed.
class ReminderSync {
  ReminderSync(this.store) {
    store.addListener(_changed);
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

class SubWatchApp extends StatelessWidget {
  const SubWatchApp({super.key, required this.store});

  final SubscriptionStore store;

  @override
  Widget build(BuildContext context) {
    const seed = Color(0xFF3949AB);
    return MaterialApp(
      title: 'SubWatch',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: seed),
        useMaterial3: true,
      ),
      darkTheme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: seed, brightness: Brightness.dark),
        useMaterial3: true,
      ),
      home: HomeScreen(store: store),
    );
  }
}
