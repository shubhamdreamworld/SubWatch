/// The person's subscriptions, kept on the phone and nowhere else.
library;

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/subscription.dart';
import '../services/auto_detect.dart';
import '../services/backup.dart';
import 'presets.dart';

class SubscriptionStore extends ChangeNotifier {
  SubscriptionStore({DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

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
  List<Subscription> get dueSoon =>
      active.where((s) => s.reminderDue(today)).toList();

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
    await loadDetection();
    _loaded = true;
    notifyListeners();
  }

  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _key,
      jsonEncode([for (final s in _items) s.toJson()]),
    );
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

  int _idSeq = 0;

  /// A new id: time-based, unique on one phone even within one batch.
  String newId() => 's${DateTime.now().microsecondsSinceEpoch}_${_idSeq++}';

  Set<String> get dismissed => {..._dismissed};

  // ── backup ────────────────────────────────────────────────────────────

  /// Replaces everything with a backup's contents.
  Future<void> restore(BackupContents b) async {
    _items
      ..clear()
      ..addAll(b.subscriptions);
    _dismissed = {...b.dismissed};
    notifyListeners();
    await _save();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_dismissedKey, _dismissed.toList()..sort());
  }

  // ── automatic detection ───────────────────────────────────────────────

  static const String _eventsKey = 'subwatch.detect.events.v1';
  static const String _pastKey = 'subwatch.detect.past.v1';
  static const String _autoKey = 'subwatch.detect.on.v1';

  final List<DetectEvent> _events = [];
  final List<PastPayment> _past = [];
  bool _autoOn = false;

  /// What detection did lately, newest first (for the card with Undo).
  List<DetectEvent> get events => List.unmodifiable(_events);

  /// The person turned automatic detection on (the Android permission is
  /// separate and checked by the Settings screen).
  bool get autoDetect => _autoOn;

  Future<void> setAutoDetect(bool on) async {
    _autoOn = on;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_autoKey, on);
  }

  Future<void> loadDetection() async {
    final prefs = await SharedPreferences.getInstance();
    _autoOn = prefs.getBool(_autoKey) ?? false;
    _events
      ..clear()
      ..addAll([
        for (final e in _decodeList(prefs.getString(_eventsKey)))
          ?DetectEvent.fromJson(e),
      ]);
    _past
      ..clear()
      ..addAll([
        for (final e in _decodeList(prefs.getString(_pastKey)))
          ?PastPayment.fromJson(e),
      ]);
  }

  static List<Object?> _decodeList(String? raw) {
    if (raw == null) return const [];
    try {
      final v = jsonDecode(raw);
      return v is List ? v : const [];
    } catch (_) {
      return const [];
    }
  }

  /// Applies the payments in [seen]; returns how many subscriptions were
  /// added or updated.
  Future<int> applyDetected(List<SeenNotification> seen) async {
    var changed = 0;
    for (final n in seen) {
      final p = readPayment(n);
      if (p == null) continue;
      final d = decide(p, _items, _past, newId: newId);
      switch (d.kind) {
        case DecisionKind.added:
          _items.add(d.after!);
          _events.insert(
            0,
            DetectEvent(
              at: n.at,
              kind: d.kind,
              subId: d.after!.id,
              name: d.after!.name,
              amount: p.amount,
            ),
          );
          changed++;
        case DecisionKind.updated:
          final i = _items.indexWhere((x) => x.id == d.before!.id);
          if (i >= 0) _items[i] = d.after!;
          _events.insert(
            0,
            DetectEvent(
              at: n.at,
              kind: d.kind,
              subId: d.after!.id,
              name: d.after!.name,
              amount: p.amount,
              before: d.before,
            ),
          );
          changed++;
        case DecisionKind.remembered:
          _past.add(
            PastPayment(p.merchantKey, p.amount, p.paidOn, p.merchant ?? ''),
          );
        case DecisionKind.ignored:
          break;
      }
    }
    // Keep the logs small: 30 events, a year and a bit of payments.
    if (_events.length > 30) _events.removeRange(30, _events.length);
    final cutoff = today.subtract(const Duration(days: 400));
    _past.removeWhere((x) => x.on.isBefore(cutoff));
    if (_past.length > 300) _past.removeRange(0, _past.length - 300);
    notifyListeners();
    await _save();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _eventsKey,
      jsonEncode([for (final e in _events) e.toJson()]),
    );
    await prefs.setString(
      _pastKey,
      jsonEncode([for (final x in _past) x.toJson()]),
    );
    return changed;
  }

  /// Undoes one automatic change: an added subscription goes, an updated one
  /// is put back as it was.
  Future<void> undo(DetectEvent e) async {
    if (e.kind == DecisionKind.added) {
      _items.removeWhere((x) => x.id == e.subId);
    } else if (e.before != null) {
      final i = _items.indexWhere((x) => x.id == e.subId);
      if (i >= 0) _items[i] = e.before!;
    }
    _events.remove(e);
    notifyListeners();
    await _save();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _eventsKey,
      jsonEncode([for (final x in _events) x.toJson()]),
    );
  }

  /// Hides the detection card's events without undoing them.
  Future<void> clearEvents() async {
    _events.clear();
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_eventsKey);
  }
}

/// One automatic change, for the "Detected automatically" card.
class DetectEvent {
  const DetectEvent({
    required this.at,
    required this.kind,
    required this.subId,
    required this.name,
    required this.amount,
    this.before,
  });

  final DateTime at;
  final DecisionKind kind;
  final String subId;
  final String name;
  final double amount;

  /// The subscription before an update, to put it back.
  final Subscription? before;

  Map<String, Object?> toJson() => {
    'at': at.millisecondsSinceEpoch,
    'kind': kind.name,
    'subId': subId,
    'name': name,
    'amount': amount,
    if (before != null) 'before': before!.toJson(),
  };

  static DetectEvent? fromJson(Object? o) {
    if (o is! Map) return null;
    final at = o['at'],
        kind = o['kind'],
        subId = o['subId'],
        name = o['name'],
        amount = o['amount'];
    if (at is! int ||
        kind is! String ||
        subId is! String ||
        name is! String ||
        amount is! num) {
      return null;
    }
    final k = DecisionKind.values.where((x) => x.name == kind).firstOrNull;
    if (k == null) return null;
    final b = o['before'];
    return DetectEvent(
      at: DateTime.fromMillisecondsSinceEpoch(at),
      kind: k,
      subId: subId,
      name: name,
      amount: amount.toDouble(),
      before: b is Map
          ? Subscription.fromJson(Map<String, Object?>.from(b))
          : null,
    );
  }
}
