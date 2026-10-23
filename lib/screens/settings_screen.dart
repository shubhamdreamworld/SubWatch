import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../data/store.dart';
import '../l10n/strings.dart';
import '../platform/device.dart';
import '../services/auto_detect.dart';
import '../services/backup.dart';
import '../ui/parts.dart';
import '../ui/theme.dart';
import '../util/format.dart';
import 'auto_setup.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, required this.store});
  final SubscriptionStore store;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen>
    with WidgetsBindingObserver {
  bool _access = false;

  SubscriptionStore get store => widget.store;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _checkAccess();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // Back from Android's settings page: the access may have changed.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _checkAccess();
  }

  Future<void> _checkAccess() async {
    final a = await Device.instance.notificationAccess();
    if (mounted) setState(() => _access = a);
  }

  void _say(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> _toggleAuto(bool on) async {
    if (!on) {
      await store.setAutoDetect(false);
      return;
    }
    await turnOnAutoDetect(context, store);
  }

  Future<void> _checkNow() async {
    final raw = await Device.instance.takeDetected();
    final seen = [for (final m in raw) ?SeenNotification.fromMap(m)];
    final n = await store.applyDetected(seen);
    if (mounted) {
      _say(n == 0 ? t('auto_nothing_new') : tp('auto_changed', {'n': '$n'}));
    }
  }

  Future<void> _export() async {
    try {
      final now = DateTime.now();
      final text = encodeBackup(
        store.items,
        at: now,
        dismissed: store.dismissed,
      );
      final dir = await getTemporaryDirectory();
      final name = 'subwatch-backup-${ddmmyyyy(now).replaceAll('/', '-')}.json';
      final f = File('${dir.path}/$name');
      await f.writeAsString(text);
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(f.path, mimeType: 'application/json')],
          subject: name,
          text: t('backup_share_text'),
        ),
      );
    } catch (_) {
      if (mounted) _say(t('backup_failed'));
    }
  }

  Future<void> _restore() async {
    final f = await FilePicker.pickFile(type: FileType.any);
    if (f == null) return;
    BackupContents b;
    try {
      b = decodeBackup(utf8.decode(await f.readAsBytes()));
    } on FormatException catch (e) {
      if (mounted) {
        _say(
          t(
            e.message == 'newer_backup'
                ? 'restore_newer'
                : 'restore_not_backup',
          ),
        );
      }
      return;
    } catch (_) {
      if (mounted) _say(t('restore_not_backup'));
      return;
    }
    if (!mounted) return;
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t('restore_title')),
        content: Text(
          tp('restore_body', {
            'now': '${store.items.length}',
            'backup': '${b.subscriptions.length}',
          }),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(t('cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(t('restore_do')),
          ),
        ],
      ),
    );
    if (yes != true) return;
    await store.restore(b);
    if (mounted) _say(tp('restore_done', {'n': '${b.subscriptions.length}'}));
  }

  @override
  Widget build(BuildContext context) {
    final android = canAutoDetect;
    return ListenableBuilder(
      listenable: Listenable.merge([store, Lang.current]),
      builder: (context, _) {
        final tt = Theme.of(context).textTheme;
        final scheme = Theme.of(context).colorScheme;
        final tones = Theme.of(context).tones;
        return Scaffold(
          body: CustomScrollView(
            slivers: [
              SliverSafeArea(
                bottom: false,
                sliver: SliverToBoxAdapter(
                  child: ScreenHead(title: t('tab_settings')),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                sliver: SliverList.list(
                  children: [
                    _Head(t('set_language')),
                    Panel(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: RadioGroup<String>(
                        groupValue: Lang.current.value,
                        onChanged: (v) => Lang.set(v!),
                        child: Column(
                          children: [
                            for (final code in kLanguages.keys)
                              RadioListTile<String>(
                                key: ValueKey('lang-$code'),
                                value: code,
                                title: Text(kLanguages[code]!),
                              ),
                          ],
                        ),
                      ),
                    ),
                    _Head(t('set_auto')),
                    Panel(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Column(
                        children: [
                          SwitchListTile(
                            key: const ValueKey('auto-switch'),
                            secondary: _LeadIcon(
                              Icons.auto_awesome_rounded,
                              color: tones.lime,
                              onColor: tones.onLime,
                            ),
                            title: Text(t('set_auto_switch')),
                            subtitle: Text(t('set_auto_body')),
                            value: store.autoDetect,
                            onChanged: android ? _toggleAuto : null,
                          ),
                          if (store.autoDetect) ...[
                            const Divider(indent: 16, endIndent: 16),
                            ListTile(
                              key: const ValueKey('auto-status'),
                              leading: _LeadIcon(
                                _access
                                    ? Icons.check_circle_rounded
                                    : Icons.error_outline_rounded,
                                color: _access ? tones.good : tones.now,
                                onColor: _access ? tones.onGood : tones.onNow,
                              ),
                              title: Text(
                                t(
                                  _access
                                      ? 'auto_access_on'
                                      : 'auto_access_off',
                                ),
                              ),
                              trailing: _access
                                  ? TextButton(
                                      key: const ValueKey('auto-check'),
                                      onPressed: _checkNow,
                                      child: Text(t('auto_check_now')),
                                    )
                                  : TextButton(
                                      onPressed: Device
                                          .instance
                                          .openNotificationAccess,
                                      child: Text(t('auto_open_settings')),
                                    ),
                            ),
                          ],
                          if (!android)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                              child: Text(
                                t('auto_android_only'),
                                style: tt.bodySmall?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    _Head(t('set_backup')),
                    Panel(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Column(
                        children: [
                          ListTile(
                            key: const ValueKey('backup-export'),
                            leading: const _LeadIcon(Icons.upload_file_rounded),
                            title: Text(t('backup_export')),
                            subtitle: Text(t('backup_export_body')),
                            trailing: const Icon(Icons.chevron_right_rounded),
                            onTap: _export,
                          ),
                          const Divider(indent: 16, endIndent: 16),
                          ListTile(
                            key: const ValueKey('backup-restore'),
                            leading: const _LeadIcon(Icons.restore_rounded),
                            title: Text(t('backup_restore')),
                            subtitle: Text(t('backup_restore_body')),
                            trailing: const Icon(Icons.chevron_right_rounded),
                            onTap: _restore,
                          ),
                        ],
                      ),
                    ),
                    _Head(t('set_privacy')),
                    Panel(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const _LeadIcon(Icons.lock_rounded),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Text(
                              t('privacy_body'),
                              style: tt.bodyMedium?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _Head extends StatelessWidget {
  const _Head(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 18, 4, 8),
    child: Text(
      text.toUpperCase(),
      style: Theme.of(context).textTheme.labelMedium?.copyWith(
        color: Theme.of(context).colorScheme.onSurfaceVariant,
        letterSpacing: 1.4,
      ),
    ),
  );
}

/// A small tinted square with an icon, the leading of a settings row.
class _LeadIcon extends StatelessWidget {
  const _LeadIcon(this.icon, {this.color, this.onColor});
  final IconData icon;
  final Color? color;
  final Color? onColor;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: 40,
      height: 40,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color ?? scheme.surfaceContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(icon, size: 20, color: onColor ?? scheme.onSurface),
    );
  }
}
