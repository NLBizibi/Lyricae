import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/sqlite3.dart';

import '../logic/answer_check.dart';
import '../logic/srs.dart';
import 'models.dart';

/// Progression locale de l'utilisateur, séparée du catalogue.
///
/// Les clés sont les `blank.external_key` du catalogue : remplacer le catalogue
/// ne fait donc pas perdre l'historique.
class Progress {
  Progress._(this._db);

  final Database _db;

  static Future<Progress> open() async {
    final support = await getApplicationSupportDirectory();
    final file = File(p.join(support.path, 'progress.db'));
    final db = sqlite3.open(file.path);
    db.execute('''
      CREATE TABLE IF NOT EXISTS srs (
        blank_key     TEXT PRIMARY KEY,
        ease          REAL NOT NULL DEFAULT 2.3,
        streak        INTEGER NOT NULL DEFAULT 0,
        lapses        INTEGER NOT NULL DEFAULT 0,
        interval_days INTEGER NOT NULL DEFAULT 0,
        due_at        TEXT,
        last_seen     TEXT
      );
    ''');
    db.execute('''
      CREATE TABLE IF NOT EXISTS attempt (
        id         INTEGER PRIMARY KEY AUTOINCREMENT,
        blank_key  TEXT NOT NULL,
        song_id    INTEGER NOT NULL,
        verdict    TEXT NOT NULL,
        success    INTEGER NOT NULL,
        given      TEXT NOT NULL,
        created_at TEXT NOT NULL
      );
    ''');
    db.execute(
      'CREATE INDEX IF NOT EXISTS idx_attempt_created ON attempt(created_at)',
    );
    return Progress._(db);
  }

  List<String> dueKeys({int limit = 20}) {
    final now = DateTime.now().toUtc().toIso8601String();
    final rows = _db.select(
      '''
      SELECT blank_key FROM srs
      WHERE due_at IS NULL OR due_at <= ?
      ORDER BY CASE WHEN due_at IS NULL THEN 0 ELSE 1 END, due_at
      LIMIT ?
      ''',
      [now, limit],
    );
    return [for (final row in rows) row['blank_key'] as String];
  }

  Set<String> seenKeys() {
    final rows = _db.select('SELECT DISTINCT blank_key FROM attempt');
    return {for (final row in rows) row['blank_key'] as String};
  }

  void record({
    required BlankView blank,
    required AnswerVerdict verdict,
    required String given,
  }) {
    final now = DateTime.now();
    final state = _stateFor(blank.externalKey);
    final next = state.review(success: verdict != AnswerVerdict.wrong, now: now);

    _db.execute(
      '''
      INSERT INTO srs (blank_key, ease, streak, lapses, interval_days, due_at, last_seen)
      VALUES (?, ?, ?, ?, ?, ?, ?)
      ON CONFLICT(blank_key) DO UPDATE SET
        ease = excluded.ease,
        streak = excluded.streak,
        lapses = excluded.lapses,
        interval_days = excluded.interval_days,
        due_at = excluded.due_at,
        last_seen = excluded.last_seen
      ''',
      [
        blank.externalKey,
        next.ease,
        next.streak,
        next.lapses,
        next.intervalDays,
        next.dueAt?.toUtc().toIso8601String(),
        now.toUtc().toIso8601String(),
      ],
    );

    _db.execute(
      '''
      INSERT INTO attempt (blank_key, song_id, verdict, success, given, created_at)
      VALUES (?, ?, ?, ?, ?, ?)
      ''',
      [
        blank.externalKey,
        blank.songId,
        verdict.name,
        verdict == AnswerVerdict.wrong ? 0 : 1,
        given,
        now.toUtc().toIso8601String(),
      ],
    );
  }

  ProgressStats stats() {
    final now = DateTime.now();
    final startOfDay = DateTime(now.year, now.month, now.day).toUtc();
    final weekAgo = now.subtract(const Duration(days: 7)).toUtc();
    final nowIso = now.toUtc().toIso8601String();

    final due = _db.select(
      'SELECT COUNT(*) AS n FROM srs WHERE due_at IS NULL OR due_at <= ?',
      [nowIso],
    ).first['n'] as int;

    final today = _db.select(
      'SELECT COUNT(*) AS n FROM attempt WHERE created_at >= ?',
      [startOfDay.toIso8601String()],
    ).first['n'] as int;

    final week = _db.select(
      'SELECT COUNT(*) AS n, COALESCE(SUM(success), 0) AS ok FROM attempt WHERE created_at >= ?',
      [weekAgo.toIso8601String()],
    ).first;
    final attemptsWeek = week['n'] as int;
    final successes = week['ok'] as int;

    return ProgressStats(
      dueCount: due,
      attemptsToday: today,
      attemptsWeek: attemptsWeek,
      successRate: attemptsWeek == 0 ? 0 : successes / attemptsWeek,
    );
  }

  SrsState _stateFor(String key) {
    final rows = _db.select(
      'SELECT ease, streak, lapses, interval_days, due_at FROM srs WHERE blank_key = ?',
      [key],
    );
    if (rows.isEmpty) {
      return const SrsState();
    }
    final row = rows.first;
    final due = row['due_at'] as String?;
    return SrsState(
      ease: (row['ease'] as num).toDouble(),
      streak: row['streak'] as int,
      lapses: row['lapses'] as int,
      intervalDays: row['interval_days'] as int,
      dueAt: due == null ? null : DateTime.tryParse(due),
    );
  }

  void dispose() => _db.close();
}
