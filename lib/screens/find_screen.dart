import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/presets.dart';
import '../data/store.dart';
import '../l10n/strings.dart';
import '../ui/parts.dart';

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
        final scheme = Theme.of(context).colorScheme;
        final tt = Theme.of(context).textTheme;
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
              SliverSafeArea(
                bottom: false,
                sliver: SliverToBoxAdapter(
                  child: ScreenHead(title: t('find_title')),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                sliver: SliverList.list(
                  children: [
                    TextField(
                      key: const ValueKey('find-q'),
                      controller: _q,
                      textInputAction: TextInputAction.search,
                      style: tt.titleMedium,
                      decoration: InputDecoration(
                        hintText: t('find_hint'),
                        prefixIcon: const Icon(Icons.search_rounded),
                        suffixIcon: title.isEmpty
                            ? null
                            : IconButton(
                                icon: const Icon(Icons.close_rounded),
                                onPressed: _q.clear,
                              ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    if (mine.isEmpty)
                      Panel(
                        child: Row(
                          children: [
                            Icon(Icons.live_tv_rounded, color: scheme.outline),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Text(
                                t('find_none'),
                                style: tt.bodyMedium?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ],
                        ),
                      )
                    else ...[
                      SectionHead(t('find_in_your_apps')),
                      Panel(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Column(
                          children: [
                            for (var i = 0; i < mine.length; i++) ...[
                              if (i > 0) const Divider(indent: 68),
                              ListTile(
                                key: ValueKey('find-${mine[i].id}'),
                                enabled: title.isNotEmpty,
                                leading: ServiceMark(
                                  name: mine[i].name,
                                  color: Color(mine[i].color),
                                  size: 40,
                                  glow: false,
                                ),
                                title: Text(
                                  tp('find_in', {'name': mine[i].name}),
                                ),
                                trailing: Icon(
                                  Icons.open_in_new_rounded,
                                  size: 20,
                                  color: title.isEmpty
                                      ? scheme.outline
                                      : scheme.primary,
                                ),
                                onTap: title.isEmpty
                                    ? null
                                    : () => _go(searchLink(mine[i], title)!),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                    if (title.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      Panel(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: ListTile(
                          key: const ValueKey('find-web'),
                          leading: Container(
                            width: 40,
                            height: 40,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: scheme.surfaceContainer,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Icon(Icons.travel_explore_rounded),
                          ),
                          title: Text(t('find_web')),
                          subtitle: Text(t('find_web_body')),
                          trailing: Icon(
                            Icons.open_in_new_rounded,
                            size: 20,
                            color: scheme.primary,
                          ),
                          onTap: () => _go(
                            Uri.https('www.google.com', '/search', {
                              'q': '$title watch online India',
                            }),
                          ),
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
