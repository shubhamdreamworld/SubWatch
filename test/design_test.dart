import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:subwatch/data/store.dart';
import 'package:subwatch/main.dart';
import 'package:subwatch/models/subscription.dart';
import 'package:subwatch/screens/calendar_screen.dart';
import 'package:subwatch/screens/insights_screen.dart';
import 'package:subwatch/ui/parts.dart';

Finder k(String key) => find.byKey(ValueKey(key));

Subscription sub(
  String id,
  String name,
  double price,
  DateTime anchor, {
  BillingCycle cycle = BillingCycle.monthly,
  String? preset,
}) => Subscription(
  id: id,
  name: name,
  price: price,
  cycle: cycle,
  anchor: anchor,
  presetId: preset,
);

/// A phone: 360 × 780.
void phone(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<SubscriptionStore> storeWith(List<Subscription> subs) async {
    final store = SubscriptionStore(clock: () => DateTime(2026, 10, 23));
    await store.load();
    for (final s in subs) {
      await store.upsert(s);
    }
    return store;
  }

  test(
    'a month of renewals, by day; paused ones and other months left out',
    () {
      final m = renewalsIn([
        sub('n', 'Netflix', 499, DateTime(2026, 10, 28)),
        sub(
          'w',
          'Weekly',
          10,
          DateTime(2026, 11, 2),
          cycle: BillingCycle.weekly,
        ),
        sub(
          'y',
          'Yearly',
          999,
          DateTime(2027, 3, 1),
          cycle: BillingCycle.yearly,
        ),
        Subscription(
          id: 'p',
          name: 'Paused',
          price: 1,
          cycle: BillingCycle.monthly,
          anchor: DateTime(2026, 11, 5),
          active: false,
        ),
      ], DateTime(2026, 11));
      expect(m.keys.toList()..sort(), [2, 9, 16, 23, 28, 30]);
      expect(m[28]!.single.name, 'Netflix');
      expect(
        m.values.expand((l) => l).where((s) => s.name == 'Yearly'),
        isEmpty,
      );
    },
  );

  test('initials and urgency', () {
    expect(ServiceMark.initials('Netflix'), 'NE');
    expect(ServiceMark.initials('Prime Video'), 'PV');
    expect(ServiceMark.initials('  '), '?');
    final today = DateTime(2026, 10, 23);
    expect(
      urgencyOf(sub('a', 'A', 1, DateTime(2026, 10, 24)), today),
      Urgency.now,
    );
    expect(
      urgencyOf(sub('a', 'A', 1, DateTime(2026, 10, 26)), today),
      Urgency.soon,
    );
    expect(
      urgencyOf(sub('a', 'A', 1, DateTime(2026, 11, 10)), today),
      Urgency.calm,
    );
  });

  testWidgets(
    'with nothing yet, home leads with finding subscriptions automatically',
    (tester) async {
      final store = await storeWith([]);
      phone(tester);
      await tester.pumpWidget(SubWatchApp(store: store));
      await tester.pumpAndSettle();
      expect(find.text('No subscriptions yet'), findsOneWidget);
      expect(
        k('add'),
        findsNothing,
        reason: 'the welcome card has its own add',
      );
      expect(
        tester.getBottomLeft(k('auto-setup')).dy,
        lessThan(600),
        reason: 'the main action sits well above the fold',
      );
      await tester.tap(k('auto-setup'));
      await tester.pumpAndSettle();
      expect(
        k('auto-disclosure'),
        findsOneWidget,
        reason: 'the disclosure comes before any access',
      );
      await tester.tap(k('auto-agree'));
      await tester.pumpAndSettle();
      expect(store.autoDetect, isTrue);
      expect(k('auto-setup'), findsNothing);
      expect(find.textContaining('Automatic detection is on'), findsOneWidget);
    },
  );

  testWidgets(
    'coming up shows the next 30 days, soonest first; the calendar shows the month',
    (tester) async {
      final store = await storeWith([
        sub('n', 'Netflix', 499, DateTime(2026, 10, 28), preset: 'netflix'),
        sub('p', 'Prime Video', 299, DateTime(2026, 11, 5), preset: 'prime'),
        sub(
          'y',
          'Hotstar',
          1099,
          DateTime(2027, 3, 15),
          cycle: BillingCycle.yearly,
        ),
      ]);
      phone(tester);
      await tester.pumpWidget(SubWatchApp(store: store));
      await tester.pumpAndSettle();
      expect(k('upcoming-n'), findsOneWidget);
      expect(k('upcoming-p'), findsOneWidget);
      expect(
        k('upcoming-y'),
        findsNothing,
        reason: 'March is not in the next 30 days',
      );
      expect(
        tester.getTopLeft(k('upcoming-n')).dx,
        lessThan(tester.getTopLeft(k('upcoming-p')).dx),
      );

      await tester.tap(k('calendar'));
      await tester.pumpAndSettle();
      expect(find.text('Oct 2026'), findsOneWidget);
      expect(tester.widget<Text>(k('cal-total')).data, '₹499 due this month');
      expect(
        k('cal-none'),
        findsOneWidget,
        reason: 'nothing renews today, 23/10',
      );
      await tester.tap(k('cal-day-28'));
      await tester.pumpAndSettle();
      expect(k('cal-sub-n'), findsOneWidget);

      await tester.tap(k('cal-next'));
      await tester.pumpAndSettle();
      expect(find.text('Nov 2026'), findsOneWidget);
      expect(tester.widget<Text>(k('cal-total')).data, '₹798 due this month');
    },
  );

  testWidgets('Insights: tapping a month shows what it costs', (tester) async {
    final store = await storeWith([
      sub('n', 'Netflix', 499, DateTime(2026, 10, 28)),
      sub(
        'y',
        'Hotstar',
        1099,
        DateTime(2027, 3, 15),
        cycle: BillingCycle.yearly,
      ),
    ]);
    phone(tester);
    await tester.pumpWidget(SubWatchApp(store: store));
    await tester.pumpAndSettle();
    await tester.tap(k('tab-insights'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      k('ins-col-1'),
      200,
      scrollable: find
          .descendant(
            of: find.byType(InsightsScreen),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.ensureVisible(k('ins-col-1'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<Text>(k('ins-month-pick')).data,
      'Mar 2027 · ₹1,598 · renewals: 2',
      reason: 'the dearest month first',
    );
    await tester.tap(k('ins-col-1'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<Text>(k('ins-month-pick')).data,
      'Nov 2026 · ₹499 · renewals: 1',
    );
  });
}
