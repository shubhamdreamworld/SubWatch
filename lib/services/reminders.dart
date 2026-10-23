/// Renewal reminders as phone notifications.
///
/// The next [kRemindersAhead] renewals of every active subscription are
/// scheduled at [kReminderHour] o'clock, [Subscription.remindDaysBefore]
/// days ahead, so reminders keep coming for months even if SubWatch is not
/// opened. Every change, and every launch, replans them all from scratch.
/// Times are inexact (no exact-alarm permission): a reminder a few minutes
/// late is fine.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../l10n/strings.dart';
import '../models/subscription.dart';
import '../util/format.dart';

const int kReminderHour = 9;
const int kRemindersAhead = 3;

/// One reminder: when, and what it says.
class PlannedReminder {
  const PlannedReminder({
    required this.id,
    required this.at,
    required this.title,
    required this.body,
  });
  final int id;
  final DateTime at;
  final String title;
  final String body;
}

/// The reminders [subs] need from [now] on — pure, so a test can check it.
List<PlannedReminder> planReminders(List<Subscription> subs, DateTime now) {
  final out = <PlannedReminder>[];
  for (var i = 0; i < subs.length; i++) {
    final s = subs[i];
    if (!s.active || s.remindDaysBefore <= 0) continue;
    var renewal = s.nextRenewal(now);
    for (var n = 0; n < kRemindersAhead; n++) {
      final day = renewal.subtract(Duration(days: s.remindDaysBefore));
      final at = DateTime(day.year, day.month, day.day, kReminderHour);
      if (at.isAfter(now)) {
        final when = inDaysText(s.remindDaysBefore).toLowerCase();
        // The first charge after a free trial is the one people forget.
        final trialEnd =
            s.trialEndsOn != null && dayOf(s.trialEndsOn!) == renewal;
        final args = {
          'name': s.name,
          'when': when,
          'amount': rupees(s.price),
          'date': ddmmyyyy(renewal),
        };
        out.add(
          PlannedReminder(
            // Stable per subscription and renewal: 32 slots each.
            id: (_stableHash(s.id) % 60000) * 32 + n,
            at: at,
            title: tp(trialEnd ? 'rem_trial_title' : 'rem_title', args),
            body: tp(trialEnd ? 'rem_trial_body' : 'rem_body', args),
          ),
        );
      }
      // The renewal after this one.
      renewal = s.nextRenewal(renewal.add(const Duration(days: 1)));
    }
  }
  return out;
}

int _stableHash(String s) {
  var h = 0;
  for (final c in s.codeUnits) {
    h = (h * 31 + c) & 0x7fffffff;
  }
  return h;
}

class Reminders {
  Reminders._();
  static final Reminders instance = Reminders._();

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  bool _ready = false;

  static bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static AndroidNotificationDetails get _android => AndroidNotificationDetails(
    'renewals',
    t('rem_channel'),
    channelDescription: t('rem_channel_body'),
    importance: Importance.defaultImportance,
    priority: Priority.defaultPriority,
  );

  Future<void> init() async {
    if (!supported || _ready) return;
    tzdata.initializeTimeZones();
    try {
      final local = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(local.identifier));
    } catch (_) {
      tz.setLocalLocation(tz.getLocation('Asia/Kolkata'));
    }
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      ),
    );
    _ready = true;
  }

  /// Asks for permission to notify (Android 13+). True when allowed.
  Future<bool> requestPermission() async {
    if (!supported) return false;
    await init();
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    return await android?.requestNotificationsPermission() ?? false;
  }

  /// Cancels every reminder and schedules the ones [subs] need now.
  Future<int> replan(List<Subscription> subs) async {
    if (!supported) return 0;
    await init();
    await _plugin.cancelAll();
    final plan = planReminders(subs, DateTime.now());
    for (final r in plan) {
      await _plugin.zonedSchedule(
        id: r.id,
        scheduledDate: tz.TZDateTime.from(r.at, tz.local),
        notificationDetails: NotificationDetails(android: _android),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        title: r.title,
        body: r.body,
      );
    }
    return plan.length;
  }
}
