/// A backup file: every subscription and setting, as JSON the person keeps
/// wherever they like (Drive, WhatsApp, a computer). Nothing is sent
/// anywhere by SubWatch itself.
library;

import 'dart:convert';

import '../models/subscription.dart';

const String kBackupApp = 'SubWatch';
const int kBackupVersion = 1;

String encodeBackup(
  List<Subscription> subs, {
  required DateTime at,
  Set<String> dismissed = const {},
}) => const JsonEncoder.withIndent('  ').convert({
  'app': kBackupApp,
  'version': kBackupVersion,
  'exportedAt': at.toIso8601String(),
  'subscriptions': [for (final s in subs) s.toJson()],
  'dismissedSuggestions': dismissed.toList()..sort(),
});

class BackupContents {
  const BackupContents(this.subscriptions, this.dismissed, this.skipped);
  final List<Subscription> subscriptions;
  final Set<String> dismissed;

  /// Entries that could not be read and were left out.
  final int skipped;
}

/// Reads a backup. Throws [FormatException] when the file is not one.
BackupContents decodeBackup(String text) {
  final Object? root;
  try {
    root = jsonDecode(text);
  } catch (_) {
    throw const FormatException('not_backup');
  }
  if (root is! Map ||
      root['app'] != kBackupApp ||
      root['subscriptions'] is! List) {
    throw const FormatException('not_backup');
  }
  if (root['version'] is int && (root['version'] as int) > kBackupVersion) {
    throw const FormatException('newer_backup');
  }
  final subs = <Subscription>[];
  var skipped = 0;
  for (final e in root['subscriptions'] as List) {
    final s = e is Map
        ? Subscription.fromJson(Map<String, Object?>.from(e))
        : null;
    if (s == null) {
      skipped++;
    } else {
      subs.add(s);
    }
  }
  final dismissed = {
    for (final d
        in (root['dismissedSuggestions'] is List
            ? root['dismissedSuggestions'] as List
            : const []))
      if (d is String) d,
  };
  return BackupContents(subs, dismissed, skipped);
}
