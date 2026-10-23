import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:subwatch/data/presets.dart';
import 'package:subwatch/data/store.dart';
import 'package:subwatch/l10n/strings.dart';
import 'package:subwatch/main.dart';
import 'package:subwatch/models/subscription.dart';
import 'package:subwatch/screens/find_screen.dart';
import 'package:subwatch/services/auto_detect.dart';
import 'package:subwatch/services/backup.dart';
import 'package:subwatch/services/insights.dart';
import 'package:subwatch/services/reminders.dart';
import 'package:subwatch/services/widget_sync.dart';

Finder k(String key) => find.byKey(ValueKey(key));

// Made-up notifications in the shape Google Pay, BHIM and banks post them.
SeenNotification note(
  String text,
  DateTime at, {
  String package = 'com.example.upi',
}) => SeenNotification(package: package, at: at, text: text);

Subscription netflix({DateTime? anchor, DateTime? trial, double price = 499}) =>
    Subscription(
      id: 'n1',
      name: 'Netflix',
      price: price,
      cycle: BillingCycle.monthly,
      anchor: anchor ?? DateTime(2026, 10, 23),
      plan: 'Standard',
      presetId: 'netflix',
      trialEndsOn: trial,
    );

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(() => Lang.current.value = 'en');

  group('automatic detection', () {
    final oct23 = DateTime(2026, 10, 23, 10, 15);
    var seq = 0;
    String id() => 'new${seq++}';

    test(
      'a payment to a known service not yet listed is added, its plan matched by price',
      () {
        final p = readPayment(
          note('AutoPay of ₹499 to Netflix successful', oct23),
        )!;
        expect(p.preset?.id, 'netflix');
        expect(p.amount, 499);
        final d = decide(p, const [], const [], newId: id);
        expect(d.kind, DecisionKind.added);
        expect(d.after!.plan, 'Standard');
        expect(d.after!.source, SubSource.detected);
        expect(
          d.after!.anchor,
          DateTime(2026, 11, 23),
          reason: 'renews one month after the payment',
        );
      },
    );

    test(
      'a payment for a listed subscription moves its renewal on, ends its trial, takes the new price',
      () {
        final before = netflix(trial: DateTime(2026, 10, 23), price: 199);
        final p = readPayment(
          note('AutoPay of ₹499 to Netflix successful', oct23),
        )!;
        final d = decide(p, [before], const [], newId: id);
        expect(d.kind, DecisionKind.updated);
        expect(d.before, same(before));
        expect(d.after!.anchor, DateTime(2026, 11, 23));
        expect(d.after!.trialEndsOn, isNull);
        expect(d.after!.price, 499);
      },
    );

    test(
      'the same payment told twice (UPI app and bank) changes nothing the second time',
      () {
        final once = netflix(anchor: DateTime(2026, 11, 23));
        final p = readPayment(
          note('Rs.499.00 paid to Netflix via UPI', oct23),
        )!;
        expect(
          decide(p, [once], const [], newId: id).kind,
          DecisionKind.ignored,
        );
      },
    );

    test(
      'an unknown merchant is remembered first, then added when the same amount comes a month later',
      () {
        final first = readPayment(
          note(
            '₹59 paid to CloudBox Storage via UPI',
            DateTime(2026, 9, 22, 9),
          ),
        )!;
        expect(first.preset, isNull);
        expect(first.merchant, 'CloudBox Storage');
        expect(
          decide(first, const [], const [], newId: id).kind,
          DecisionKind.remembered,
        );

        final past = [
          PastPayment(
            first.merchantKey,
            first.amount,
            first.paidOn,
            first.merchant!,
          ),
        ];
        final again = readPayment(
          note('₹59 paid to CloudBox Storage via UPI', oct23),
        )!;
        final d = decide(again, const [], past, newId: id);
        expect(d.kind, DecisionKind.added);
        expect(d.after!.name, 'CloudBox Storage');
        expect(d.after!.cycle, BillingCycle.monthly);

        // A different amount is not the same subscription.
        final other = readPayment(
          note('₹250 paid to CloudBox Storage via UPI', oct23),
        )!;
        expect(
          decide(other, const [], past, newId: id).kind,
          DecisionKind.remembered,
        );
      },
    );

    test('a payment with no amount, or to no one, is not used', () {
      expect(
        readPayment(note('Your Netflix password was changed', oct23)),
        isNull,
      );
      expect(readPayment(note('₹120 received', oct23)), isNull);
    });

    test(
      'OTPs, failures, refunds, money received and the notice before an AutoPay are not payments',
      () {
        for (final text in [
          '123456 is your OTP for a payment of Rs 499 to Netflix. Do not share it.',
          'Your AutoPay of ₹499 to Netflix failed',
          'Payment of ₹499 to Netflix declined',
          'Refund of ₹499 from Netflix processed',
          'Rs.499 will be debited on 25/10/2026 for your Netflix mandate',
          'Pre-debit notification: Rs 499 for Netflix subscription',
          'Rs 499 credited to your a/c from Netflix',
        ]) {
          expect(readPayment(note(text, oct23)), isNull, reason: text);
        }
        // The words above do not stop real payments.
        expect(
          readPayment(note('AutoPay of ₹499 to Netflix successful', oct23)),
          isNotNull,
        );
        expect(
          readPayment(note('Rs.499.00 debited for NETFLIX autopay', oct23)),
          isNotNull,
        );
      },
    );

    test('the gap between two payments gives the cycle', () {
      expect(cycleFromGap(7), BillingCycle.weekly);
      expect(cycleFromGap(31), BillingCycle.monthly);
      expect(cycleFromGap(28), BillingCycle.monthly);
      expect(cycleFromGap(91), BillingCycle.quarterly);
      expect(cycleFromGap(182), BillingCycle.halfYearly);
      expect(cycleFromGap(365), BillingCycle.yearly);
      expect(cycleFromGap(12), isNull);
      expect(cycleFromGap(60), isNull);
    });

    test(
      'the store applies, logs and undoes, and keeps it across a restart',
      () async {
        final store = SubscriptionStore(clock: () => DateTime(2026, 10, 23));
        await store.load();
        final n = await store.applyDetected([
          note('AutoPay of ₹499 to Netflix successful', oct23),
          note(
            'Rs.499.00 debited for NETFLIX autopay',
            oct23.add(const Duration(minutes: 1)),
          ),
          note('₹59 paid to CloudBox Storage via UPI', oct23),
        ]);
        expect(
          n,
          1,
          reason:
              'Netflix added once; the bank copy and the first CloudBox payment change nothing',
        );
        expect(store.items.single.name, 'Netflix');
        expect(store.events.single.kind, DecisionKind.added);

        final again = SubscriptionStore(clock: () => DateTime(2026, 10, 23));
        await again.load();
        expect(again.items, hasLength(1));
        expect(again.events, hasLength(1));

        await again.undo(again.events.single);
        expect(again.items, isEmpty);
        expect(again.events, isEmpty);
      },
    );
  });

  group('insights', () {
    final subs = [
      netflix(anchor: DateTime(2026, 10, 28)),
      Subscription(
        id: 'p',
        name: 'Prime Video',
        price: 299,
        cycle: BillingCycle.monthly,
        anchor: DateTime(2026, 11, 5),
        plan: 'Monthly',
        presetId: 'prime',
      ),
      Subscription(
        id: 'h',
        name: 'JioHotstar',
        price: 1099,
        cycle: BillingCycle.yearly,
        anchor: DateTime(2027, 3, 15),
        plan: 'Super (yearly)',
        presetId: 'jiohotstar',
      ),
      Subscription(
        id: 'x',
        name: 'Paused',
        price: 999,
        cycle: BillingCycle.monthly,
        anchor: DateTime(2026, 11, 1),
        active: false,
      ),
    ];

    test('by service, largest first; paused ones left out', () {
      final s = byService(subs);
      expect(s.map((e) => e.name), ['Netflix', 'Prime Video', 'JioHotstar']);
      expect(s.last.monthly, closeTo(1099 / 12, 0.01));
    });

    test('the next 12 months: what is actually charged each month', () {
      final m = nextMonths(subs, DateTime(2026, 10, 23));
      expect(m, hasLength(12));
      expect(m.first.month, DateTime(2026, 10));
      expect(m[0].amount, 499); // Netflix on 28/10; Prime starts 5/11
      expect(m[1].amount, 499 + 299);
      expect(m[5].amount, 499 + 299 + 1099); // March 2027
      expect(m[5].count, 3);
      expect(
        m.fold<double>(0, (a, x) => a + x.amount),
        499 * 12 + 299 * 11 + 1099,
      );
    });

    test('paying yearly: Prime Video monthly saves ₹2,089 a year', () {
      final y = yearlySavings(subs);
      expect(y, hasLength(1));
      expect(y.single.sub.id, 'p');
      expect(y.single.yearlyPlan.name, 'Yearly');
      expect(y.single.saving, 299 * 12 - 1499);
    });
  });

  group('backup', () {
    test('a backup reads back exactly, trial and source included', () {
      final subs = [
        netflix(trial: DateTime(2026, 11, 1)),
        Subscription(
          id: 'c',
          name: 'CloudBox',
          price: 59,
          cycle: BillingCycle.monthly,
          anchor: DateTime(2026, 11, 22),
          source: SubSource.detected,
        ),
      ];
      final b = decodeBackup(
        encodeBackup(subs, at: DateTime(2026, 10, 23), dismissed: {'prime'}),
      );
      expect(
        b.subscriptions.map((s) => s.toJson()),
        subs.map((s) => s.toJson()),
      );
      expect(b.dismissed, {'prime'});
      expect(b.skipped, 0);
    });

    test(
      'not a backup, or one from a newer SubWatch, is refused; a broken entry is skipped',
      () {
        expect(
          () => decodeBackup('hello'),
          throwsA(
            isA<FormatException>().having(
              (e) => e.message,
              'message',
              'not_backup',
            ),
          ),
        );
        expect(
          () => decodeBackup('{"app":"Other","subscriptions":[]}'),
          throwsFormatException,
        );
        expect(
          () => decodeBackup(
            '{"app":"SubWatch","version":99,"subscriptions":[]}',
          ),
          throwsA(
            isA<FormatException>().having(
              (e) => e.message,
              'message',
              'newer_backup',
            ),
          ),
        );
        final b = decodeBackup(
          '{"app":"SubWatch","version":1,"subscriptions":[{"nonsense":true}]}',
        );
        expect(b.subscriptions, isEmpty);
        expect(b.skipped, 1);
      },
    );

    test('restoring replaces the list', () async {
      final store = SubscriptionStore(clock: () => DateTime(2026, 10, 23));
      await store.load();
      await store.upsert(netflix());
      await store.restore(
        decodeBackup(
          encodeBackup([
            Subscription(
              id: 'c',
              name: 'CloudBox',
              price: 59,
              cycle: BillingCycle.monthly,
              anchor: DateTime(2026, 11, 22),
            ),
          ], at: DateTime(2026, 10, 23)),
        ),
      );
      expect(store.items.map((s) => s.name), ['CloudBox']);
    });
  });

  group('trials, find, widget', () {
    test('the renewal that ends a free trial gets its own reminder', () {
      final plan = planReminders([
        netflix(anchor: DateTime(2026, 10, 30), trial: DateTime(2026, 10, 30)),
      ], DateTime(2026, 10, 23, 10));
      expect(plan.first.title, 'Free trial of Netflix ends in 3 days');
      expect(
        plan.first.body,
        '₹499 will be charged on 30/10/2026 unless you cancel.',
      );
      expect(
        plan[1].title,
        'Netflix renews in 3 days',
        reason: 'later renewals are ordinary',
      );
    });

    test('a title is searched in each service with the words encoded', () {
      expect(
        searchLink(presetById('netflix')!, ' Panchayat season 4 ').toString(),
        'https://www.netflix.com/search?q=Panchayat+season+4',
      );
      expect(searchLink(presetById('prime')!, ''), isNull);
      expect(
        searchLink(presetById('google_one')!, 'x'),
        isNull,
        reason: 'no search for a storage plan',
      );
    });

    test("the widget's lines", () async {
      final store = SubscriptionStore(clock: () => DateTime(2026, 10, 23));
      await store.load();
      expect(widgetLines(store).next, 'Add your subscriptions');
      await store.upsert(netflix(anchor: DateTime(2026, 10, 26)));
      final l = widgetLines(store);
      expect(l.total, '₹499 / month');
      expect(l.next, 'Next: Netflix in 3 days · ₹499');
      Lang.current.value = 'pa';
      expect(widgetLines(store).label, 'ਇਸ ਮਹੀਨੇ');
    });
  });

  group('languages', () {
    final en = kStrings['en']!;
    Set<String> slots(String s) => {
      for (final m in RegExp(r'\{(\w+)\}').allMatches(s)) m.group(1)!,
    };

    test(
      'Hindi and Punjabi have every word English has, with the same {slots}',
      () {
        for (final lang in ['hi', 'pa']) {
          final d = kStrings[lang]!;
          expect(
            d.keys.toSet().difference(en.keys.toSet()),
            isEmpty,
            reason: '$lang has keys English lacks',
          );
          for (final key in en.keys) {
            expect(d.containsKey(key), isTrue, reason: '$lang is missing $key');
            expect(slots(d[key]!), slots(en[key]!), reason: '$lang $key slots');
          }
        }
      },
    );

    test('every key the app asks for exists', () {
      final used = <String>{};
      final call = RegExp(r"""\btp?\(\s*'([a-z0-9_]+)'""");
      final ternary = RegExp(
        r"""\btp?\(\s*[^()]*?\?\s*'([a-z0-9_]+)'\s*:\s*'([a-z0-9_]+)'""",
      );
      for (final f
          in Directory('lib')
              .listSync(recursive: true)
              .whereType<File>()
              .where((f) => f.path.endsWith('.dart'))) {
        final src = f.readAsStringSync();
        for (final m in call.allMatches(src)) {
          used.add(m.group(1)!);
        }
        for (final m in ternary.allMatches(src)) {
          used
            ..add(m.group(1)!)
            ..add(m.group(2)!);
        }
      }
      for (final c in BillingCycle.values) {
        used
          ..add('cycle_${c.wire}')
          ..add('per_${c.wire}');
      }
      for (var i = 1; i <= 12; i++) {
        used.add('month_$i');
      }
      expect(used.length, greaterThan(100));
      expect(used.where((key) => !en.containsKey(key)), isEmpty);
    });

    testWidgets('choosing Hindi in Settings changes the app at once', (
      tester,
    ) async {
      final store = SubscriptionStore(clock: () => DateTime(2026, 10, 23));
      await store.load();
      await tester.pumpWidget(SubWatchApp(store: store));
      await tester.pumpAndSettle();
      expect(find.text('Subscriptions'), findsWidgets);

      await tester.tap(k('tab-settings'));
      await tester.pumpAndSettle();
      await tester.tap(k('lang-hi'));
      await tester.pumpAndSettle();
      expect(Lang.current.value, 'hi');
      expect(find.text('सेटिंग'), findsWidgets);
      expect(
        (await SharedPreferences.getInstance()).getString('subwatch.lang.v1'),
        'hi',
      );

      await tester.tap(k('lang-en'));
      await tester.pumpAndSettle();
      expect(find.text('Settings'), findsWidgets);
    });
  });

  group('screens', () {
    testWidgets(
      'Insights shows the total, each service and the yearly saving',
      (tester) async {
        final store = SubscriptionStore(clock: () => DateTime(2026, 10, 23));
        await store.load();
        await store.upsert(
          Subscription(
            id: 'p',
            name: 'Prime Video',
            price: 299,
            cycle: BillingCycle.monthly,
            anchor: DateTime(2026, 11, 5),
            plan: 'Monthly',
            presetId: 'prime',
          ),
        );
        await tester.pumpWidget(SubWatchApp(store: store));
        await tester.pumpAndSettle();
        await tester.tap(k('tab-insights'));
        await tester.pumpAndSettle();
        expect(k('ins-total'), findsOneWidget);
        expect(k('saving-p'), findsOneWidget);
        expect(find.text('Prime Video: save ₹2,089 a year'), findsOneWidget);
      },
    );

    testWidgets(
      'a detected payment shows on the home card and Undo takes it back',
      (tester) async {
        final store = SubscriptionStore(clock: () => DateTime(2026, 10, 23));
        await store.load();
        await tester.pumpWidget(SubWatchApp(store: store));
        await tester.pumpAndSettle();
        await tester.runAsync(
          () => store.applyDetected([
            note(
              'AutoPay of ₹499 to Netflix successful',
              DateTime(2026, 10, 23, 10, 15),
            ),
          ]),
        );
        await tester.pumpAndSettle();
        expect(k('detected'), findsOneWidget);
        expect(find.text('Netflix added · ₹499'), findsOneWidget);
        expect(
          find.text('From a payment notification, 23/10/2026 10:15 am'),
          findsOneWidget,
        );
        expect(find.text('Detected automatically'), findsWidgets);

        final id = store.items.single.id;
        await tester.tap(k('undo-$id'));
        await tester.pumpAndSettle();
        expect(store.items, isEmpty);
        expect(k('detected'), findsNothing);
      },
    );

    testWidgets('Find searches the title in the streaming apps you pay for', (
      tester,
    ) async {
      final store = SubscriptionStore(clock: () => DateTime(2026, 10, 23));
      await store.load();
      await store.upsert(netflix());
      final opened = <Uri>[];
      await tester.pumpWidget(
        MaterialApp(
          home: FindScreen(store: store, open: (u) async => opened.add(u)),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(k('find-q'), 'Kota Factory');
      await tester.pumpAndSettle();
      await tester.tap(k('find-netflix'));
      await tester.tap(k('find-web'));
      expect(
        opened.first.toString(),
        'https://www.netflix.com/search?q=Kota+Factory',
      );
      expect(opened.last.host, 'www.google.com');
    });
  });
}
