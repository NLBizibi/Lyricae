import 'text_normalizer.dart';

/// Résultat du masquage d'un trou dans des paroles.
class MaskedLyric {
  const MaskedLyric({
    required this.before,
    required this.masked,
    required this.after,
    required this.revealed,
    required this.answerFound,
  });

  final String before;
  final String masked;
  final String after;

  /// Texte réellement affiché à l'écran pour la réponse (peut différer de la
  /// réponse du wiki, plus courte ou reformulée).
  final String revealed;
  final bool answerFound;

  String get display => '$before$masked$after';
  String get plain => '$before$revealed$after';
}

class _Token {
  const _Token(this.start, this.end, this.normalized);

  final int start;
  final int end;
  final String normalized;
}

final RegExp _wordPattern = RegExp(r"[A-Za-zÀ-ÖØ-öø-ÿ0-9œŒ]+");

List<_Token> _tokenize(String text) {
  return _wordPattern
      .allMatches(text)
      .map(
        (match) => _Token(
          match.start,
          match.end,
          normalizeText(match.group(0)!),
        ),
      )
      .where((token) => token.normalized.isNotEmpty)
      .toList();
}

/// Masque la réponse dans un extrait de paroles.
///
/// [lines] contient la strophe entière, [targetLine] l'index de la première
/// ligne du trou, [offsetStart] la position du trou dans cette ligne.
MaskedLyric maskAnswer({
  required List<String> lines,
  required int targetLine,
  required int offsetStart,
  required int span,
  required String answer,
}) {
  if (lines.isEmpty || targetLine < 0 || targetLine >= lines.length) {
    return MaskedLyric(
      before: lines.join('\n'),
      masked: '▁▁▁▁▁▁',
      after: '',
      revealed: answer,
      answerFound: false,
    );
  }

  final joined = lines.join('\n');
  final lineStarts = <int>[];
  var cursor = 0;
  for (final line in lines) {
    lineStarts.add(cursor);
    cursor += line.length + 1; // + saut de ligne
  }

  final targetStart =
      lineStarts[targetLine] + offsetStart.clamp(0, lines[targetLine].length);

  final tokens = _tokenize(joined);
  if (tokens.isEmpty) {
    return _fallback(joined, targetStart, answer);
  }

  var startTokenIndex = tokens.indexWhere(
    (token) => token.start >= targetStart,
  );
  if (startTokenIndex < 0) {
    startTokenIndex = tokens.length - 1;
  }

  final answerWords = normalizeText(answer).split(' ').where(
        (word) => word.isNotEmpty,
      );
  final targets = significantWords(answer);
  if (targets.isEmpty) {
    return _fallback(joined, targetStart, answer);
  }

  final maxSkips = _max(2, (0.34 * answerWords.length).floor());

  var position = 0;
  var skips = 0;
  int? firstToken;
  int? lastToken;

  for (var index = startTokenIndex; index < tokens.length; index++) {
    final token = tokens[index];
    if (position < targets.length && token.normalized == targets[position]) {
      firstToken ??= index;
      lastToken = index;
      position++;
      skips = 0;
      if (position == targets.length) {
        break;
      }
    } else if (firstToken != null) {
      skips++;
      if (skips > maxSkips) {
        break;
      }
    }
  }

  if (firstToken == null || lastToken == null || position < targets.length) {
    return _fallback(joined, targetStart, answer);
  }

  final start = _startOfMask(tokens[firstToken].start, targetStart);
  final end = tokens[lastToken].end;
  return _build(joined, start, end, answerFound: true);
}

int _startOfMask(int firstTokenStart, int targetStart) {
  // L'offset fourni par le catalogue pointe le premier mot de la réponse.
  // On le préfère quand il est très proche, pour inclure les petits mots
  // (« y croire » et non « croire »).
  if (targetStart <= firstTokenStart && firstTokenStart - targetStart <= 4) {
    return targetStart;
  }
  return firstTokenStart;
}

MaskedLyric _fallback(String joined, int targetStart, String answer) {
  final tokens = _tokenize(joined);
  var startTokenIndex = tokens.indexWhere(
    (token) => token.start >= targetStart,
  );
  if (startTokenIndex < 0) {
    return _build(
      joined,
      targetStart.clamp(0, joined.length),
      joined.length,
      answerFound: false,
    );
  }

  final wanted = normalizeText(answer).replaceAll(' ', '').length;
  var consumed = 0;
  var end = tokens[startTokenIndex].end;
  for (var index = startTokenIndex; index < tokens.length; index++) {
    consumed += tokens[index].normalized.length;
    end = tokens[index].end;
    if (consumed >= wanted) {
      break;
    }
  }

  return _build(
    joined,
    tokens[startTokenIndex].start,
    end,
    answerFound: false,
  );
}

MaskedLyric _build(
  String joined,
  int start,
  int end, {
  required bool answerFound,
}) {
  final safeStart = start.clamp(0, joined.length);
  final safeEnd = end.clamp(safeStart, joined.length);
  final revealed = joined.substring(safeStart, safeEnd);
  final visibleLength = revealed.replaceAll(RegExp(r'\s'), '').length;

  return MaskedLyric(
    before: joined.substring(0, safeStart),
    masked: '▁' * visibleLength.clamp(6, 36),
    after: joined.substring(safeEnd),
    revealed: revealed,
    answerFound: answerFound,
  );
}

int _max(int a, int b) => a > b ? a : b;
