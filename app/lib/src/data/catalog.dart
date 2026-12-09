import 'dart:io';

import 'package:flutter/services.dart' show rootBundle;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/sqlite3.dart';

import '../logic/text_normalizer.dart';
import 'models.dart';

/// Accès en lecture au catalogue embarqué (`catalog.db`).
///
/// Le fichier est copié dans le dossier de support de l'application au premier
/// lancement, puis remplacé quand la version du catalogue change.
class Catalog {
  Catalog._(this._db, this._songs) {
    _songs.sort(
      (a, b) => normalizeText(a.title).compareTo(normalizeText(b.title)),
    );
  }

  final Database _db;
  final List<SongSummary> _songs;

  static const _dbAsset = 'assets/catalog.db';
  static const _manifestAsset = 'assets/catalog_manifest.json';

  static Future<Catalog> open() async {
    final support = await getApplicationSupportDirectory();
    final dbFile = File(p.join(support.path, 'catalog.db'));
    final versionFile = File(p.join(support.path, 'catalog.version'));

    final manifest = await rootBundle.loadString(_manifestAsset);
    final version = _readVersion(manifest);

    final upToDate = await dbFile.exists() &&
        await versionFile.exists() &&
        (await versionFile.readAsString()).trim() == version;

    if (!upToDate) {
      final data = await rootBundle.load(_dbAsset);
      final bytes = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
      await dbFile.parent.create(recursive: true);
      final temp = File('${dbFile.path}.tmp');
      await temp.writeAsBytes(bytes, flush: true);
      await temp.rename(dbFile.path);
      await versionFile.writeAsString(version);
    }

    final db = sqlite3.open(dbFile.path, mode: OpenMode.readOnly);
    final catalog = Catalog._(db, _loadSongs(db));
    return catalog;
  }

  /// Ouvre un catalogue déjà présent sur le disque (tests, outils hors app).
  static Catalog openFile(String path) {
    final db = sqlite3.open(path, mode: OpenMode.readOnly);
    return Catalog._(db, _loadSongs(db));
  }

  static String _readVersion(String manifest) {
    final catalog = RegExp(
      r'"catalog_version"\s*:\s*"([^"]+)"',
    ).firstMatch(manifest)?.group(1);
    final schema = RegExp(
      r'"schema_version"\s*:\s*(\d+)',
    ).firstMatch(manifest)?.group(1);
    final hash = RegExp(
      r'"sha256"\s*:\s*"([0-9a-fA-F]+)"',
    ).firstMatch(manifest)?.group(1);
    if (catalog == null || schema == null || hash == null || hash.length < 12) {
      return 'inconnu';
    }
    return '$catalog-s$schema-${hash.substring(0, 12)}';
  }

  static List<SongSummary> _loadSongs(Database db) {
    final rows = db.select('''
      SELECT s.id, s.title, s.year, COALESCE(s.interpreter_raw, '') AS interpreter,
             COUNT(b.id) AS blank_count
      FROM song s
      LEFT JOIN blank b ON b.song_id = s.id AND b.line_id IS NOT NULL
      GROUP BY s.id
    ''');

    return [
      for (final row in rows)
        SongSummary(
          id: row['id'] as int,
          title: row['title'] as String,
          year: row['year'] as int?,
          interpreter: row['interpreter'] as String,
          blankCount: row['blank_count'] as int,
        ),
    ];
  }

  CatalogStats get stats {
    final songCount = _db.select('SELECT COUNT(*) AS n FROM song').first['n'] as int;
    final blankCount = _db.select(
      "SELECT COUNT(*) AS n FROM blank WHERE line_id IS NOT NULL AND match_status = 'matched'",
    ).first['n'] as int;
    return CatalogStats(songCount: songCount, blankCount: blankCount);
  }

  /// Recherche insensible aux accents et à la casse.
  List<SongSummary> searchSongs(String query, {int limit = 120}) {
    final needle = normalizeText(query);
    if (needle.isEmpty) {
      return _songs.take(limit).toList();
    }

    final matches = <SongSummary>[];
    for (final song in _songs) {
      final haystack =
          '${normalizeText(song.title)} ${normalizeText(song.interpreter)}';
      if (haystack.contains(needle)) {
        matches.add(song);
        if (matches.length >= limit) {
          break;
        }
      }
    }
    return matches;
  }

  SongSummary? songById(int id) {
    for (final song in _songs) {
      if (song.id == id) {
        return song;
      }
    }
    return null;
  }

  List<BlankView> blanksForSong(int songId) {
    return _mapBlanks(
      _db.select(
        '''
        $_blankSelect
        WHERE b.song_id = ? AND b.line_id IS NOT NULL
              AND b.match_status IN ('matched', 'partial')
        ORDER BY l.section_id, l.position, b.id
        ''',
        [songId],
      ),
    );
  }

  List<BlankView> blanksByKeys(List<String> keys) {
    if (keys.isEmpty) {
      return [];
    }
    final placeholders = List.filled(keys.length, '?').join(', ');
    final rows = _db.select(
      '''
      $_blankSelect
      WHERE b.external_key IN ($placeholders)
            AND b.line_id IS NOT NULL
      ''',
      keys,
    );
    final byKey = {for (final blank in _mapBlanks(rows)) blank.externalKey: blank};
    return [
      for (final key in keys)
        if (byKey[key] != null) byKey[key]!,
    ];
  }

  List<BlankView> randomBlanks({
    required int limit,
    Set<String> excludeKeys = const {},
    int minWeight = 10,
  }) {
    if (limit <= 0) {
      return [];
    }
    final excluded = excludeKeys.take(200).toList();
    final filter = excluded.isEmpty
        ? ''
        : 'AND b.external_key NOT IN (${List.filled(excluded.length, '?').join(', ')})';

    final rows = _db.select(
      '''
      $_blankSelect
      WHERE b.line_id IS NOT NULL
            AND b.match_status = 'matched'
            AND b.weight >= ?
            $filter
      ORDER BY RANDOM()
      LIMIT ?
      ''',
      [minWeight, ...excluded, limit],
    );
    return _mapBlanks(rows);
  }

  /// Construit l'extrait de strophe autour du trou.
  QuizItem? buildQuizItem(BlankView blank, {int contextRadius = 3}) {
    final rows = _db.select(
      'SELECT id, text FROM line WHERE section_id = ? ORDER BY position',
      [blank.sectionId],
    );
    if (rows.isEmpty) {
      return null;
    }

    var targetIndex = rows.indexWhere((row) => row['id'] == blank.lineId);
    if (targetIndex < 0) {
      targetIndex = 0;
    }

    final lastTarget = (targetIndex + blank.lineSpan - 1).clamp(
      0,
      rows.length - 1,
    );
    final start = (targetIndex - contextRadius).clamp(0, rows.length - 1);
    final end = (lastTarget + contextRadius).clamp(0, rows.length - 1);

    return QuizItem(
      blank: blank,
      stanzaLines: [
        for (var index = start; index <= end; index++)
          rows[index]['text'] as String,
      ],
      targetLineIndex: targetIndex - start,
    );
  }

  void dispose() => _db.close();

  static const _blankSelect = '''
    SELECT b.id, b.external_key, b.song_id, s.title AS song_title,
           b.line_id, b.line_span, COALESCE(b.offset_start, 0) AS offset_start,
           b.answer_text, b.format, b.points, b.amount, b.weight,
           b.match_status, l.section_id, l.position AS line_position
    FROM blank b
    JOIN song s ON s.id = b.song_id
    JOIN line l ON l.id = b.line_id
  ''';

  static List<BlankView> _mapBlanks(ResultSet rows) {
    return [
      for (final row in rows)
        BlankView(
          id: row['id'] as int,
          externalKey: row['external_key'] as String,
          songId: row['song_id'] as int,
          songTitle: row['song_title'] as String,
          lineId: row['line_id'] as int,
          lineSpan: row['line_span'] as int,
          offsetStart: row['offset_start'] as int,
          answerText: row['answer_text'] as String,
          format: BlankFormat.parse(row['format'] as String),
          points: row['points'] as int?,
          amount: row['amount'] as int?,
          weight: row['weight'] as int,
          matchStatus: row['match_status'] as String,
          sectionId: row['section_id'] as int,
          linePosition: row['line_position'] as int,
        ),
    ];
  }
}
