import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lyricae/src/data/catalog.dart';
import 'package:lyricae/src/logic/masking.dart';

void main() {
  final dbPath = '../build/catalog.db';
  final hasCatalog = File(dbPath).existsSync();

  group('catalogue réel', () {
    late Catalog catalog;

    setUpAll(() {
      catalog = Catalog.openFile(dbPath);
    });

    tearDownAll(() => catalog.dispose());

    test('statistiques globales', () {
      final stats = catalog.stats;
      expect(stats.songCount, 3034);
      expect(stats.blankCount, 33680);
      expect(catalog.searchSongs('').length, greaterThan(100));
    });

    test('recherche insensible aux accents', () {
      final results = catalog.searchSongs('aline');
      expect(
        results.any((song) => song.title == 'Aline (Christophe)'),
        isTrue,
      );
    });

    test('les trous d’une chanson sont exploitables', () {
      final song = catalog
          .searchSongs('aline')
          .firstWhere((song) => song.title == 'Aline (Christophe)');
      final blanks = catalog.blanksForSong(song.id);
      expect(blanks, isNotEmpty);

      final item = catalog.buildQuizItem(blanks.first);
      expect(item, isNotNull);
      expect(item!.stanzaLines, isNotEmpty);
      expect(item.targetLineIndex, inInclusiveRange(0, item.stanzaLines.length - 1));

      final masked = maskAnswer(
        lines: item.stanzaLines,
        targetLine: item.targetLineIndex,
        offsetStart: item.blank.offsetStart,
        span: item.blank.lineSpan,
        answer: item.blank.answerText,
      );
      expect(masked.revealed.trim(), isNotEmpty);
      expect(masked.masked, isNotEmpty);
    });

    test('des trous aléatoires sont pondérés', () {
      final blanks = catalog.randomBlanks(limit: 20);
      expect(blanks.length, 20);
      for (final blank in blanks) {
        expect(blank.weight, greaterThanOrEqualTo(10));
        expect(blank.externalKey, isNotEmpty);
      }
    });
  }, skip: hasCatalog ? false : 'build/catalog.db absent');
}
