import '../data/catalog.dart';
import '../data/models.dart';
import '../data/progress.dart';

/// Point d'accès unique aux données de l'application.
class AppServices {
  AppServices({required this.catalog, required this.progress});

  final Catalog catalog;
  final Progress progress;

  static Future<AppServices> load() async {
    final catalog = await Catalog.open();
    final progress = await Progress.open();
    return AppServices(catalog: catalog, progress: progress);
  }

  CatalogStats get catalogStats => catalog.stats;

  ProgressStats get progressStats => progress.stats();

  /// Séance de révision : d'abord les trous dus, puis des nouveautés.
  List<QuizItem> startReviewSession({int limit = 12}) {
    final due = progress.dueKeys(limit: limit);
    final items = <QuizItem>[];
    final usedKeys = <String>{};

    for (final blank in catalog.blanksByKeys(due)) {
      final item = catalog.buildQuizItem(blank);
      if (item != null) {
        items.add(item);
        usedKeys.add(blank.externalKey);
      }
      if (items.length >= limit) {
        return items;
      }
    }

    final seen = progress.seenKeys();
    final fresh = catalog.randomBlanks(
      limit: limit - items.length,
      excludeKeys: {...seen, ...usedKeys},
    );
    for (final blank in fresh) {
      final item = catalog.buildQuizItem(blank);
      if (item != null) {
        items.add(item);
        usedKeys.add(blank.externalKey);
      }
    }

    if (items.length < limit) {
      final fallback = catalog.randomBlanks(
        limit: limit - items.length,
        excludeKeys: usedKeys,
      );
      for (final blank in fallback) {
        final item = catalog.buildQuizItem(blank);
        if (item != null) {
          items.add(item);
        }
      }
    }

    return items;
  }

  List<QuizItem> sessionForSong(int songId) {
    final items = <QuizItem>[];
    for (final blank in catalog.blanksForSong(songId)) {
      final item = catalog.buildQuizItem(blank);
      if (item != null) {
        items.add(item);
      }
    }
    return items;
  }

  void dispose() {
    catalog.dispose();
    progress.dispose();
  }
}
