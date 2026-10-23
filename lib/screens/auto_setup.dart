import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../data/store.dart';
import '../l10n/strings.dart';
import '../platform/device.dart';

/// Whether this phone can detect payments (Android only).
bool get canAutoDetect =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

/// Turns automatic detection on: the prominent disclosure Google Play asks
/// for, then Android's Notification access page when it is not granted yet.
/// True when the person agreed.
Future<bool> turnOnAutoDetect(
  BuildContext context,
  SubscriptionStore store,
) async {
  final yes = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      key: const ValueKey('auto-disclosure'),
      icon: const Icon(Icons.notifications_active_outlined),
      title: Text(t('auto_disclose_title')),
      content: SingleChildScrollView(child: Text(t('auto_disclose_body'))),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: Text(t('not_now')),
        ),
        FilledButton(
          key: const ValueKey('auto-agree'),
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(t('agree_continue')),
        ),
      ],
    ),
  );
  if (yes != true) return false;
  await store.setAutoDetect(true);
  if (!await Device.instance.notificationAccess()) {
    await Device.instance.openNotificationAccess();
  }
  return true;
}
