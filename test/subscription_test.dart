import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:subwatch/data/store.dart';
import 'package:subwatch/models/subscription.dart';

Subscription sub({
  String id = 'a',
  double price = 149,
  BillingCycle cycle = BillingCycle.monthly,
  required DateTime anchor,
  bool active = true,
  int remind = 3,
}) => Subscription(
  id: id,
  name: id,
  price: price,
  cycle: cycle,
  anchor: anchor,
  active: active,
  remindDaysBefore: remind,
);

void main() {
  group('addMonths', () {
    test('keeps the day, or the month\'s last day when it has fewer', () {
      expect(addMonths(DateTime(2026, 1, 31), 1), DateTime(2026, 2, 28));
      expect(addMonths(DateTime(2028, 1, 31), 1), DateTime(2028, 2, 29));
      expect(addMonths(DateTime(2026, 1, 31), 2), DateTime(2026, 3, 31));
      expect(addMonths(DateTime(2026, 11, 15), 3), DateTime(2027, 2, 15));
      expect(addMonths(DateTime(2026, 3, 10), -3), DateTime(2025, 12, 10));
    });
  });

  group('next renewal', () {
    test(
      'a renewal on the 31st comes back to the 31st after a short month',
      () {
        final s = sub(anchor: DateTime(2026, 1, 31));
        expect(s.nextRenewal(DateTime(2026, 2, 10)), DateTime(2026, 2, 28));
        expect(s.nextRenewal(DateTime(2026, 3, 1)), DateTime(2026, 3, 31));
      },
    );

    test('today is the renewal day: it is today, 0 days away', () {
      final s = sub(anchor: DateTime(2026, 9, 23));
      expect(s.nextRenewal(DateTime(2026, 10, 23)), DateTime(2026, 10, 23));
      expect(s.daysUntilRenewal(DateTime(2026, 10, 23)), 0);
    });

    test('a future first renewal is itself', () {
      final s = sub(anchor: DateTime(2026, 12, 5));
      expect(s.nextRenewal(DateTime(2026, 10, 23)), DateTime(2026, 12, 5));
    });

    test(
      'weekly, quarterly and yearly cycles roll forward from the anchor',
      () {
        expect(
          sub(
            cycle: BillingCycle.weekly,
            anchor: DateTime(2026, 10, 1),
          ).nextRenewal(DateTime(2026, 10, 23)),
          DateTime(2026, 10, 29),
        );
        expect(
          sub(
            cycle: BillingCycle.quarterly,
            anchor: DateTime(2026, 1, 15),
          ).nextRenewal(DateTime(2026, 10, 23)),
          DateTime(2027, 1, 15),
        );
        expect(
          sub(
            cycle: BillingCycle.yearly,
            anchor: DateTime(2024, 2, 29),
          ).nextRenewal(DateTime(2026, 10, 23)),
          DateTime(2027, 2, 28),
        );
      },
    );
  });

  group('costs and reminders', () {
    test('each cycle is spread over a month; paused ones count nothing', () {
      expect(
        sub(
          price: 1499,
          cycle: BillingCycle.yearly,
          anchor: DateTime(2026),
        ).monthlyCost,
        closeTo(124.92, 0.01),
      );
      expect(
        sub(
          price: 349,
          cycle: BillingCycle.quarterly,
          anchor: DateTime(2026),
        ).monthlyCost,
        closeTo(116.33, 0.01),
      );
      expect(
        sub(
          price: 100,
          cycle: BillingCycle.weekly,
          anchor: DateTime(2026),
        ).monthlyCost,
        closeTo(433.33, 0.01),
      );
      expect(sub(active: false, anchor: DateTime(2026)).monthlyCost, 0);
    });

    test('the reminder is due within its window, never when set to none', () {
      final s = sub(anchor: DateTime(2026, 10, 25), remind: 3);
      expect(s.reminderDue(DateTime(2026, 10, 21)), isFalse);
      expect(s.reminderDue(DateTime(2026, 10, 22)), isTrue);
      expect(
        sub(
          anchor: DateTime(2026, 10, 24),
          remind: 0,
        ).reminderDue(DateTime(2026, 10, 23)),
        isFalse,
      );
    });
  });

  group('store', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    test(
      'saved subscriptions come back after a restart, soonest renewal first, paused last',
      () async {
        final today = DateTime(2026, 10, 23);
        final a = SubscriptionStore(clock: () => today);
        await a.load();
        await a.upsert(sub(id: 'later', anchor: DateTime(2026, 11, 20)));
        await a.upsert(
          sub(id: 'soon', price: 299, anchor: DateTime(2026, 10, 25)),
        );
        await a.upsert(
          sub(id: 'paused', anchor: DateTime(2026, 10, 24), active: false),
        );

        final b = SubscriptionStore(clock: () => today);
        await b.load();
        expect(b.items.map((s) => s.id), ['soon', 'later', 'paused']);
        expect(b.monthlyTotal, 448);
        expect(b.nextUp!.id, 'soon');
        expect(b.dueSoon.map((s) => s.id), ['soon']);
      },
    );

    test('a corrupt or partly broken store loads what it can', () async {
      SharedPreferences.setMockInitialValues({
        'subwatch.subscriptions.v1':
            '[{"id":"x","name":"Ok","price":99,"anchor":"2026-11-01"},{"id":"y"},7]',
      });
      final s = SubscriptionStore(clock: () => DateTime(2026, 10, 23));
      await s.load();
      expect(s.items.map((e) => e.id), ['x']);

      SharedPreferences.setMockInitialValues({
        'subwatch.subscriptions.v1': 'not json',
      });
      final t = SubscriptionStore();
      await t.load();
      expect(t.items, isEmpty);
      expect(t.loaded, isTrue);
    });
  });
}
