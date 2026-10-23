/// The home-screen widget's three lines, written whenever a subscription
/// changes (android/.../SubWatchWidgetProvider.kt draws them).
library;

import 'package:flutter/foundation.dart';
import 'package:home_widget/home_widget.dart';

import '../data/store.dart';
import '../l10n/strings.dart';
import '../util/format.dart';

/// The widget's lines for [store] now — pure, so a test can check them.
({String label, String total, String next}) widgetLines(
  SubscriptionStore store,
) {
  final next = store.nextUp;
  return (
    label: t('widget_label'),
    total: tp('per_month_short', {'amount': rupeesRounded(store.monthlyTotal)}),
    next: next == null
        ? t('widget_none')
        : tp('widget_next', {
            'name': next.name,
            'when': inDaysText(
              next.daysUntilRenewal(store.today),
            ).toLowerCase(),
            'amount': rupees(next.price),
          }),
  );
}

class WidgetSync {
  WidgetSync(this.store) {
    store.addListener(_push);
    Lang.current.addListener(_push);
  }

  final SubscriptionStore store;

  static bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<void> _push() async {
    if (!supported || !store.loaded) return;
    final l = widgetLines(store);
    try {
      await HomeWidget.saveWidgetData<String>('sw_label', l.label);
      await HomeWidget.saveWidgetData<String>('sw_total', l.total);
      await HomeWidget.saveWidgetData<String>('sw_next', l.next);
      await HomeWidget.updateWidget(
        qualifiedAndroidName: 'com.subwatch.subwatch.SubWatchWidgetProvider',
      );
    } catch (_) {
      // No widget placed, or the launcher is busy: the next change retries.
    }
  }
}
