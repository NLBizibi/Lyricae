class SongSummary {
  const SongSummary({
    required this.id,
    required this.title,
    required this.year,
    required this.interpreter,
    required this.blankCount,
  });

  final int id;
  final String title;
  final int? year;
  final String interpreter;
  final int blankCount;

  String get subtitle {
    final parts = <String>[
      if (year != null) '$year',
      if (interpreter.isNotEmpty) interpreter,
      '$blankCount trou${blankCount > 1 ? 's' : ''}',
    ];
    return parts.join(' · ');
  }
}

enum BlankFormat {
  points,
  maestro,
  legacy,
  unknown;

  static BlankFormat parse(String value) {
    return switch (value) {
      'points' => BlankFormat.points,
      'maestro' => BlankFormat.maestro,
      'legacy' => BlankFormat.legacy,
      _ => BlankFormat.unknown,
    };
  }
}

class BlankView {
  const BlankView({
    required this.id,
    required this.externalKey,
    required this.songId,
    required this.songTitle,
    required this.lineId,
    required this.lineSpan,
    required this.offsetStart,
    required this.answerText,
    required this.format,
    required this.points,
    required this.amount,
    required this.weight,
    required this.matchStatus,
    required this.sectionId,
    required this.linePosition,
  });

  final int id;
  final String externalKey;
  final int songId;
  final String songTitle;
  final int lineId;
  final int lineSpan;
  final int offsetStart;
  final String answerText;
  final BlankFormat format;
  final int? points;
  final int? amount;
  final int weight;
  final String matchStatus;
  final int sectionId;
  final int linePosition;

  String get valueLabel {
    switch (format) {
      case BlankFormat.points:
        return points == null ? 'Trou' : '$points points';
      case BlankFormat.maestro:
      case BlankFormat.legacy:
        if (amount == null) {
          return 'Maestro';
        }
        final formatted = amount!
            .toString()
            .replaceAllMapped(
              RegExp(r'(\d)(?=(\d{3})+$)'),
              (match) => '${match[1]} ',
            );
        return format == BlankFormat.legacy
            ? 'Ancienne formule · $formatted €'
            : 'Maestro · $formatted €';
      case BlankFormat.unknown:
        return 'Trou';
    }
  }

  String get shortValueLabel {
    switch (format) {
      case BlankFormat.points:
        return points == null ? '?' : '$points pts';
      case BlankFormat.maestro:
      case BlankFormat.legacy:
        if (amount == null) {
          return '€';
        }
        final thousands = amount! >= 1000
            ? '${(amount! / 1000).round()} k€'
            : '$amount €';
        return format == BlankFormat.legacy ? 'AF · $thousands' : thousands;
      case BlankFormat.unknown:
        return '?';
    }
  }
}

class QuizItem {
  const QuizItem({
    required this.blank,
    required this.stanzaLines,
    required this.targetLineIndex,
  });

  final BlankView blank;
  final List<String> stanzaLines;
  final int targetLineIndex;
}

class CatalogStats {
  const CatalogStats({required this.songCount, required this.blankCount});

  final int songCount;
  final int blankCount;
}

class ProgressStats {
  const ProgressStats({
    required this.dueCount,
    required this.attemptsToday,
    required this.attemptsWeek,
    required this.successRate,
  });

  final int dueCount;
  final int attemptsToday;
  final int attemptsWeek;

  /// Taux de réussite sur 7 jours, entre 0 et 1.
  final double successRate;
}
