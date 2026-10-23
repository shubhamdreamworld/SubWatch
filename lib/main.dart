import 'package:flutter/material.dart';

import 'data/store.dart';
import 'screens/home_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final store = SubscriptionStore()..load();
  runApp(SubWatchApp(store: store));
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
