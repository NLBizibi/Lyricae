import 'package:material_ui/material_ui.dart';

import '../app.dart';
import '../data/models.dart';
import '../logic/masking.dart';
import 'quiz_screen.dart';

class SongScreen extends StatefulWidget {
  const SongScreen({super.key, required this.song});

  final SongSummary song;

  @override
  State<SongScreen> createState() => _SongScreenState();
}

class _SongScreenState extends State<SongScreen> {
  List<QuizItem>? _items;
  bool _loaded = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_loaded) {
      return;
    }
    _loaded = true;
    _items = AppScope.of(context).sessionForSong(widget.song.id);
  }

  MaskedLyric _mask(QuizItem item) {
    return maskAnswer(
      lines: item.stanzaLines,
      targetLine: item.targetLineIndex,
      offsetStart: item.blank.offsetStart,
      span: item.blank.lineSpan,
      answer: item.blank.answerText,
    );
  }

  Future<void> _start({int index = 0}) async {
    final items = _items;
    if (items == null || items.isEmpty) {
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => QuizScreen(
          items: items,
          title: widget.song.title,
          startIndex: index,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final items = _items ?? const <QuizItem>[];
    final maestro = items
        .where((item) =>
            item.blank.format == BlankFormat.maestro ||
            item.blank.format == BlankFormat.legacy)
        .length;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.song.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.song.subtitle,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    _Badge(
                      icon: Icons.format_list_numbered,
                      label: '${items.length} trous',
                    ),
                    if (maestro > 0) ...[
                      const SizedBox(width: 8),
                      _Badge(
                        icon: Icons.euro,
                        label: '$maestro Maestro',
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: items.isEmpty ? null : () => _start(),
                  icon: const Icon(Icons.play_arrow_rounded),
                  label: Text(
                    items.isEmpty
                        ? 'Pas de trou jouable'
                        : 'Réviser cette chanson',
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: items.isEmpty
                ? Center(
                    child: Text(
                      'Aucun trou exploitable pour cette chanson.',
                      style: theme.textTheme.bodyLarge?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                    itemCount: items.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final item = items[index];
                      final masked = _mask(item);
                      return Card(
                        child: InkWell(
                          borderRadius: BorderRadius.circular(20),
                          onTap: () => _start(index: index),
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        'Trou ${index + 1}',
                                        style: theme.textTheme.labelMedium
                                            ?.copyWith(
                                          color: theme
                                              .colorScheme.onSurfaceVariant,
                                        ),
                                      ),
                                    ),
                                    _ValueChip(blank: item.blank),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Text.rich(
                                  TextSpan(
                                    children: [
                                      TextSpan(text: masked.before),
                                      TextSpan(
                                        text: masked.masked,
                                        style: TextStyle(
                                          color: theme.colorScheme.primary,
                                          fontWeight: FontWeight.w700,
                                          letterSpacing: 1,
                                        ),
                                      ),
                                      TextSpan(text: masked.after),
                                    ],
                                  ),
                                  maxLines: 3,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    height: 1.45,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _ValueChip extends StatelessWidget {
  const _ValueChip({required this.blank});

  final BlankView blank;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = blank.format == BlankFormat.points
        ? theme.colorScheme.primary
        : theme.colorScheme.tertiary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        blank.shortValueLabel,
        style: theme.textTheme.labelSmall?.copyWith(
          color: color,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(width: 6),
          Text(label, style: theme.textTheme.labelMedium),
        ],
      ),
    );
  }
}
