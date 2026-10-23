/// The person's subscriptions, kept on the phone and nowhere else.
library;

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/subscription.dart';
import 'presets.dart';

class SubscriptionStore extends ChangeNotifier {
  SubscriptionStore({DateTime Function()? clock}) : _clock = clock ?? DateTime.now;

  static const String _key = 'subwatch.subscriptions.v1';
  static const String _dismissedKey = 'subwatch.suggestions.dismissed.v1';

  final DateTime Function() _clock;
  final List<Subscription> _items = [];
  bool _loaded = false;

  /// Android packages of the ready-made services found on this phone.
  Set<String> _installed = {};

  /// Ready-made services the person said "not mine" to.
  Set<String> _dismissed = {};

  /// Installed services not yet added and not dismissed: one tap each.
  List<Preset> get suggestions => [
        for (final p in kPresets)
          if (p.androidPackage != null &&
              _installed.contains(p.androidPackage) &&
              !_dismissed.contains(p.id) &&
              !_items.any((s) => s.presetId == p.id))
            p,
      ];

  void setInstalled(Set<String> packages) {
    _installed = {...packages};
    notifyListeners();
  }

  Future<void> dismissSuggestion(String presetId) async {
    _dismissed = {..._dismissed, presetId};
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_dismissedKey, _dismissed.toList()..sort());
  }

  bool get loaded => _loaded;
  DateTime get today => dayOf(_clock());

  /// Active first, then by the next renewal, soonest first.
  List<Subscription> get items {
    final t = today;
    final list = [..._items];
    list.sort((a, b) {
      if (a.active != b.active) return a.active ? -1 : 1;
      return a.nextRenewal(t).compareTo(b.nextRenewal(t));
    });
    return list;
  }

  List<Subscription> get active => items.where((s) => s.active).toList();
  double get monthlyTotal => _items.fold(0, (sum, s) => sum + s.monthlyCost);
  double get yearlyTotal => monthlyTotal * 12;

  /// The active subscription renewing soonest, or null.
  Subscription? get nextUp {
    final a = active;
    return a.isEmpty ? null : a.first;
  }

  /// Active ones whose reminder window has started.
  List<Subscription> get dueSoon => active.where((s) => s.reminderDue(today)).toList();

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    _items.clear();
    final raw = prefs.getString(_key);
    if (raw != null) {
      try {
        final list = jsonDecode(raw);
        if (list is List) {
          for (final e in list) {
            if (e is Map) {
              final s = Subscription.fromJson(Map<String, Object?>.from(e));
              if (s != null) _items.add(s);
            }
          }
        }
      } catch (_) {
        // A corrupt store starts empty rather than crashing the app.
      }
    }
    _dismissed = {...?prefs.getStringList(_dismissedKey)};
    _loaded = true;
    notifyListeners();
  }

  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, jsonEncode([for (final s in _items) s.toJson()]));
  }

  Future<void> upsert(Subscription s) async {
    final i = _items.indexWhere((x) => x.id == s.id);
    if (i >= 0) {
      _items[i] = s;
    } else {
      _items.add(s);
    }
    notifyListeners();
    await _save();
  }

  Future<void> remove(String id) async {
    _items.removeWhere((x) => x.id == id);
    notifyListeners();
    await _save();
  }

  /// A new id: time-based, unique on one phone.
  String newId() => 's${DateTime.now().microsecondsSinceEpoch}';
}
