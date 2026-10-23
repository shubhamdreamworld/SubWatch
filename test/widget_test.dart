import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:subwatch/data/store.dart';
import 'package:subwatch/main.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Finder k(String key) => find.byKey(ValueKey(key));

  testWidgets(
    'empty at first, then a Netflix plan added in a few taps shows in the totals',
    (t) async {
      final store = SubscriptionStore(clock: () => DateTime(2026, 10, 23));
      await store.load();
      await t.pumpWidget(SubWatchApp(store: store));
      await t.pumpAndSettle();
      expect(find.text('No subscriptions yet'), findsOneWidget);

      await t.tap(k('add-manual'));
      await t.pumpAndSettle();
      await t.tap(k('preset-netflix'));
      await t.pumpAndSettle();
      // Netflix's first plan is chosen for you: Mobile, ₹149 a month.
      expect(find.text('149'), findsOneWidget);
      await t.tap(k('plan-Standard'));
      await t.pumpAndSettle();
      await t.scrollUntilVisible(
        k('save'),
        200,
        scrollable: find
            .descendant(of: k('form-list'), matching: find.byType(Scrollable))
            .first,
      );
      await t.tap(k('save'));
      await t.pumpAndSettle();

      expect(store.items, hasLength(1));
      expect(store.items.single.price, 499);
      expect(
        find.descendant(
          of: k('sub-${store.items.single.id}'),
          matching: find.text('Netflix'),
        ),
        findsOneWidget,
      );
      expect(t.widget<Text>(k('hero-amount')).data, '₹499');
      expect(t.widget<Text>(k('hero-unit')).data, 'a month');
      expect(t.widget<Text>(k('hero-other')).data, '₹5,988 a year · 1 active');

      // The same spend as a year.
      await t.tap(k('period-year'));
      await t.pumpAndSettle();
      expect(t.widget<Text>(k('hero-amount')).data, '₹5,988');
      expect(t.widget<Text>(k('hero-unit')).data, 'a year');
      expect(t.widget<Text>(k('hero-other')).data, '₹499 a month · 1 active');
    },
  );

  testWidgets(
    'an unnamed or priceless "Other" subscription is refused, not saved',
    (t) async {
      final store = SubscriptionStore(clock: () => DateTime(2026, 10, 23));
      await store.load();
      await t.pumpWidget(SubWatchApp(store: store));
      await t.pumpAndSettle();
      await t.tap(k('add-manual'));
      await t.pumpAndSettle();
      await t.tap(k('preset-other'));
      await t.pumpAndSettle();
      await t.scrollUntilVisible(
        k('save'),
        200,
        scrollable: find
            .descendant(of: k('form-list'), matching: find.byType(Scrollable))
            .first,
      );
      await t.tap(k('save'));
      await t.pumpAndSettle();
      await t.scrollUntilVisible(
        find.text('Give it a name'),
        -200,
        scrollable: find
            .descendant(of: k('form-list'), matching: find.byType(Scrollable))
            .first,
      );
      expect(find.text('Give it a name'), findsOneWidget);
      expect(find.text('Enter the price'), findsOneWidget);
      expect(store.items, isEmpty);
    },
  );
}
