import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app.dart';
import '../data/models.dart';
import 'quiz_screen.dart';
import 'song_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  String _query = '';
  late ProgressStats _stats;
  late CatalogStats _catalogStats;
  bool _initialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) {
      return;
    }
    _initialized = true;
    _stats = AppScope.of(context).progressStats;
    _catalogStats = AppScope.of(context).catalogStats;
  }

  void _refreshStats() {
    final services = AppScope.of(context);
    setState(() {
      _stats = services.progressStats;
      _catalogStats = services.catalogStats;
    });
  }

  Future<void> _startReview() async {
    final services = AppScope.of(context);
    final items = services.startReviewSession();
    if (items.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Aucun trou disponible pour le moment.')),
      );
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => QuizScreen(items: items, title: 'Révision du jour'),
      ),
    );
    if (mounted) {
      _refreshStats();
      setState(() {});
    }
  }

  void _showAbout() {
    final services = AppScope.of(context);
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) {
        final stats = services.catalogStats;
        return Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'À propos de Lyricae',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 12),
              Text(
                'Catalogue de ${stats.songCount} chansons et '
                '${stats.blankCount} trous, importé depuis le wiki '
                'N\'oubliez pas les paroles.',
              ),
              const SizedBox(height: 8),
              const Text(
                'Les données du wiki sont sous licence CC-BY-SA. Les paroles '
                'restent la propriété de leurs auteurs et éditeurs. '
                'Usage personnel.',
                style: TextStyle(fontSize: 13),
              ),
              const SizedBox(height: 16),
              const Text(
                'Version 1.0.0 · mode « Le Trou »',
                style: TextStyle(fontSize: 13),
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => _openWiki(context),
                  icon: const Icon(Icons.open_in_new, size: 18),
                  label: const Text('Wiki NOPLP (CC-BY-SA)'),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _openWiki(BuildContext context) async {
    final uri = Uri.parse(
      'https://n-oubliez-pas-les-paroles.fandom.com/fr/wiki/'
      'Wiki_N%27oubliez_pas_les_paroles',
    );
    final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!launched && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Impossible d’ouvrir le navigateur.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final services = AppScope.of(context);
    final songs = services.catalog.searchSongs(_query, limit: 4000);
    final due = _stats.dueCount;
    final success = (_stats.successRate * 100).round();

    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 12, 0),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Lyricae',
                          style: theme.textTheme.headlineMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.5,
                          ),
                        ),
                        Text(
                          'Répète les paroles, pas les regrets.',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: _showAbout,
                    icon: const Icon(Icons.info_outline),
                    tooltip: 'À propos',
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                children: [
                  _StatTile(
                    label: 'À réviser',
                    value: '$due',
                    icon: Icons.event_repeat,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(width: 10),
                  _StatTile(
                    label: 'Aujourd\'hui',
                    value: '${_stats.attemptsToday}',
                    icon: Icons.today,
                    color: theme.colorScheme.tertiary,
                  ),
                  const SizedBox(width: 10),
                  _StatTile(
                    label: 'Réussite 7 j',
                    value: _stats.attemptsWeek == 0 ? '—' : '$success %',
                    icon: Icons.trending_up,
                    color: theme.colorScheme.secondary,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: FilledButton.icon(
                onPressed: _startReview,
                icon: const Icon(Icons.play_arrow_rounded),
                label: Text(
                  due > 0 ? 'Réviser · $due trou${due > 1 ? 's' : ''} dû${due > 1 ? 's' : ''}' : 'Réviser maintenant',
                ),
              ),
            ),
            const SizedBox(height: 16),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: TextField(
                onChanged: (value) => setState(() => _query = value),
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: 'Chanson, artiste…',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: _query.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Effacer',
                          onPressed: () => setState(() => _query = ''),
                          icon: const Icon(Icons.close),
                        ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 4),
              child: Text(
                _query.isEmpty
                    ? '${_catalogStats.songCount} chansons · ${_catalogStats.blankCount} trous'
                    : '${songs.length} résultat${songs.length > 1 ? 's' : ''}',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            Expanded(
              child: songs.isEmpty
                  ? Center(
                      child: Text(
                        'Aucune chanson ne correspond.',
                        style: theme.textTheme.bodyLarge?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
                      itemCount: songs.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 4),
                      itemBuilder: (context, index) {
                        final song = songs[index];
                        return ListTile(
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                          leading: CircleAvatar(
                            backgroundColor: theme.colorScheme.primaryContainer,
                            foregroundColor:
                                theme.colorScheme.onPrimaryContainer,
                            child: Text(
                              song.title.substring(0, 1).toUpperCase(),
                              style:
                                  const TextStyle(fontWeight: FontWeight.w700),
                            ),
                          ),
                          title: Text(
                            song.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style:
                                const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          subtitle: Text(
                            song.subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: song.blankCount == 0
                              ? null
                              : () async {
                                  await Navigator.of(context).push(
                                    MaterialPageRoute<void>(
                                      builder: (_) =>
                                          SongScreen(song: song),
                                    ),
                                  );
                                  if (context.mounted) {
                                    _refreshStats();
                                  }
                                },
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 18, color: color),
            const SizedBox(height: 8),
            Text(
              value,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
