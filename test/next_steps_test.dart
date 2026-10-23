import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:subwatch/data/presets.dart';
import 'package:subwatch/data/store.dart';
import 'package:subwatch/models/subscription.dart';
import 'package:subwatch/screens/home_screen.dart';
import 'package:subwatch/services/receipt_parser.dart';
import 'package:subwatch/services/reminders.dart';

Finder k(String key) => find.byKey(ValueKey(key));

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('reminders', () {
    test(
      'the next three renewals, at 9 am, the chosen days ahead; none for paused or "never"',
      () {
        final now = DateTime(2026, 10, 23, 10);
        final plan = planReminders([
          Subscription(
            id: 'n',
            name: 'Netflix',
            price: 499,
            cycle: BillingCycle.monthly,
            anchor: DateTime(2026, 10, 28),
          ),
          Subscription(
            id: 'p',
            name: 'Paused',
            price: 99,
            cycle: BillingCycle.monthly,
            anchor: DateTime(2026, 10, 28),
            active: false,
          ),
          Subscription(
            id: 'x',
            name: 'Never',
            price: 99,
            cycle: BillingCycle.monthly,
            anchor: DateTime(2026, 10, 28),
            remindDaysBefore: 0,
          ),
        ], now);
        expect(plan.map((r) => r.at), [
          DateTime(2026, 10, 25, 9),
          DateTime(2026, 11, 25, 9),
          DateTime(2026, 12, 25, 9),
        ]);
        expect(plan.first.title, 'Netflix renews in 3 days');
        expect(plan.first.body, startsWith('₹499 on 28/10/2026.'));
        expect(
          plan.map((r) => r.id).toSet(),
          hasLength(3),
          reason: 'each reminder its own id',
        );
      },
    );

    test(
      'a reminder whose time has passed is skipped, the later ones kept',
      () {
        final plan = planReminders([
          Subscription(
            id: 'n',
            name: 'N',
            price: 1,
            cycle: BillingCycle.monthly,
            anchor: DateTime(2026, 10, 25),
            remindDaysBefore: 3,
          ),
        ], DateTime(2026, 10, 23, 10));
        expect(plan.first.at, DateTime(2026, 11, 22, 9));
        expect(plan, hasLength(2));
      },
    );
  });

  group('receipt reading', () {
    test(
      'a Netflix payment: service, amount on the paid line, the plan by its price, the payment date',
      () {
        final g = parseReceipt('''
Payment successful
Netflix
Amount paid ₹499.00
Paid on 12/10/2026
UPI Ref 123456789012
''');
        expect(g.preset?.id, 'netflix');
        expect(g.amount, 499);
        expect(g.planName, 'Standard');
        expect(g.cycle, BillingCycle.monthly);
        expect(g.date, DateTime(2026, 10, 12));
        expect(g.dateIsRenewal, isFalse);
      },
    );

    test(
      'a "renews on" date is the next renewal; month names and Rs and commas read',
      () {
        final g = parseReceipt(
          'Amazon Prime membership\nTotal: Rs. 1,499\nYour plan renews on 5 Mar 2027\nAnnual plan',
        );
        expect(g.preset?.id, 'prime');
        expect(g.amount, 1499);
        expect(g.cycle, BillingCycle.yearly);
        expect(g.planName, 'Yearly');
        expect(g.date, DateTime(2027, 3, 5));
        expect(g.dateIsRenewal, isTrue);
      },
    );

    test('"Oct 23, 2026", INR, and a service SubWatch does not know', () {
      final g = parseReceipt(
        'Spotify Premium\nCharged INR 119 per month\nOct 23, 2026',
      );
      expect(g.preset, isNull);
      expect(g.amount, 119);
      expect(g.cycle, BillingCycle.monthly);
      expect(g.date, DateTime(2026, 10, 23));
    });

    test('nothing to go on: an empty guess; an impossible date is no date', () {
      expect(parseReceipt('Hello there').isEmpty, isTrue);
      expect(parseReceipt('JioHotstar 31/02/2026').date, isNull);
    });
  });

  group('home', () {
    testWidgets(
      'installed services are suggested; tapping one opens its form; "not mine" hides it for good',
      (t) async {
        final store = SubscriptionStore(clock: () => DateTime(2026, 10, 23));
        await store.load();
        store.setInstalled({'com.netflix.mediaclient', 'in.startv.hotstar'});
        await t.pumpWidget(MaterialApp(home: HomeScreen(store: store)));
        await t.pumpAndSettle();
        expect(k('suggest-netflix'), findsOneWidget);
        expect(k('suggest-jiohotstar'), findsOneWidget);
        expect(k('suggest-prime'), findsNothing, reason: 'not installed');

        await t.ensureVisible(k('dismiss-jiohotstar'));
        await t.pumpAndSettle();
        await t.tap(k('dismiss-jiohotstar'));
        await t.pumpAndSettle();
        expect(k('suggest-jiohotstar'), findsNothing);
        final again = SubscriptionStore();
        await again.load();
        again.setInstalled({'in.startv.hotstar'});
        expect(again.suggestions, isEmpty, reason: 'dismissed for good');

        await t.tap(k('suggest-netflix'));
        await t.pumpAndSettle();
        expect(find.text('Edit subscription'), findsNothing);
        expect(find.text('Netflix'), findsWidgets);
        expect(
          k('plan-Mobile'),
          findsOneWidget,
          reason: 'straight to the Netflix form',
        );
      },
    );

    testWidgets(
      'a screenshot read opens the form filled in, with a note to check it',
      (t) async {
        final store = SubscriptionStore(clock: () => DateTime(2026, 10, 23));
        await store.load();
        await t.pumpWidget(
          MaterialApp(
            home: HomeScreen(
              store: store,
              pickImage: () async => 'shot.png',
              readReceipt: (_) async => parseReceipt(
                'JioHotstar\nAmount paid ₹149\nPaid on 20/10/2026',
              ),
            ),
          ),
        );
        await t.pumpAndSettle();
        await t.tap(k('scan'));
        await t.pumpAndSettle();
        expect(k('draft-note'), findsOneWidget);
        expect(find.text('149'), findsOneWidget);
        expect(
          find.text('20/11/2026'),
          findsOneWidget,
          reason: 'paid 20/10, monthly: renews 20/11',
        );
        expect(presetById('jiohotstar'), isNotNull);
      },
    );

    testWidgets('a picture with nothing in it says so and adds nothing', (
      t,
    ) async {
      final store = SubscriptionStore(clock: () => DateTime(2026, 10, 23));
      await store.load();
      await t.pumpWidget(
        MaterialApp(
          home: HomeScreen(
            store: store,
            pickImage: () async => 'x.png',
            readReceipt: (_) async => const ReceiptGuess(),
          ),
        ),
      );
      await t.pumpAndSettle();
      await t.tap(k('scan'));
      await t.pumpAndSettle();
      expect(
        find.textContaining('No service, price or date found'),
        findsOneWidget,
      );
      expect(store.items, isEmpty);
    });
  });
}
