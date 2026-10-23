import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/presets.dart';
import '../data/store.dart';
import '../l10n/strings.dart';

/// "Find a film or show in my apps": the title searched inside each streaming
/// service the person pays for (the service's own search page, which hands
/// over to its app where installed). No paid catalogue data is used.
class FindScreen extends StatefulWidget {
  const FindScreen({super.key, required this.store, this.open});
  final SubscriptionStore store;

  /// Tests catch the link instead of opening it.
  final Future<void> Function(Uri uri)? open;

  @override
  State<FindScreen> createState() => _FindScreenState();
}

/// The search link for [title] in [preset], or null when it has none.
Uri? searchLink(Preset preset, String title) {
  final tpl = preset.searchUrl;
  if (tpl == null || title.trim().isEmpty) return null;
  return Uri.parse(
    tpl.replaceAll('{q}', Uri.encodeQueryComponent(title.trim())),
  );
}

class _FindScreenState extends State<FindScreen> {
  final _q = TextEditingController();

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  Future<void> _go(Uri uri) async {
    if (widget.open != null) return widget.open!(uri);
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(t('find_cannot_open'))));
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([widget.store, Lang.current, _q]),
      builder: (context, _) {
        final mine = <Preset>[];
        for (final s in widget.store.active) {
          final p = presetById(s.presetId);
          if (p != null && p.searchUrl != null && !mine.contains(p)) {
            mine.add(p);
          }
        }
        final title = _q.text.trim();
        return Scaffold(
          body: CustomScrollView(
            slivers: [
              SliverAppBar.large(title: Text(t('find_title'))),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                sliver: SliverList.list(
                  children: [
                    TextField(
                      key: const ValueKey('find-q'),
                      controller: _q,
                      textInputAction: TextInputAction.search,
                      decoration: InputDecoration(
                        labelText: t('find_hint'),
                        prefixIcon: const Icon(Icons.search),
                        border: const OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 16),
                    if (mine.isEmpty)
                      Text(t('find_none'))
                    else ...[
                      Text(
                        t('find_in_your_apps'),
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      for (final p in mine)
                        ListTile(
                          key: ValueKey('find-${p.id}'),
                          contentPadding: EdgeInsets.zero,
                          enabled: title.isNotEmpty,
                          leading: CircleAvatar(
                            backgroundColor: Color(p.color),
                            radius: 14,
                          ),
                          title: Text(tp('find_in', {'name': p.name})),
                          trailing: const Icon(Icons.open_in_new),
                          onTap: title.isEmpty
                              ? null
                              : () => _go(searchLink(p, title)!),
                        ),
                    ],
                    if (title.isNotEmpty) ...[
                      const Divider(height: 32),
                      ListTile(
                        key: const ValueKey('find-web'),
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.travel_explore),
                        title: Text(t('find_web')),
                        subtitle: Text(t('find_web_body')),
                        onTap: () => _go(
                          Uri.https('www.google.com', '/search', {
                            'q': '$title watch online India',
                          }),
                        ),
                      ),
                    ],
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
