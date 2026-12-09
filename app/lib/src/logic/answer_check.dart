import 'text_normalizer.dart';

enum AnswerVerdict { correct, almost, wrong }

class AnswerCheck {
  const AnswerCheck({
    required this.verdict,
    required this.similarity,
    required this.normalizedExpected,
  });

  final AnswerVerdict verdict;

  /// Similarité entre 0 et 1 (1 = identique après normalisation).
  final double similarity;
  final String normalizedExpected;

  bool get isSuccess => verdict != AnswerVerdict.wrong;
}

/// Compare la saisie à la réponse attendue.
///
/// - identique après normalisation → [AnswerVerdict.correct] ;
/// - très proche (faute de frappe, élision, mot manquant) → [AnswerVerdict.almost] ;
/// - sinon → [AnswerVerdict.wrong].
AnswerCheck checkAnswer(String given, String expected) {
  final normalizedGiven = normalizeText(given);
  final normalizedExpected = normalizeText(expected);

  if (normalizedGiven == normalizedExpected) {
    return AnswerCheck(
      verdict: AnswerVerdict.correct,
      similarity: 1,
      normalizedExpected: normalizedExpected,
    );
  }

  if (normalizedGiven.isEmpty || normalizedExpected.isEmpty) {
    return AnswerCheck(
      verdict: AnswerVerdict.wrong,
      similarity: 0,
      normalizedExpected: normalizedExpected,
    );
  }

  final givenWords = _words(normalizedGiven);
  final expectedWords = _words(normalizedExpected);

  // Réponse partielle : la bonne réponse est incluse dans la saisie.
  if (expectedWords.length >= 2 && _containsWords(givenWords, expectedWords)) {
    return AnswerCheck(
      verdict: AnswerVerdict.almost,
      similarity: 0.95,
      normalizedExpected: normalizedExpected,
    );
  }

  // Faute de frappe isolée sur un mot long (« croires » pour « croire »).
  if (givenWords.length == expectedWords.length &&
      _onlySmallTypos(givenWords, expectedWords)) {
    return AnswerCheck(
      verdict: AnswerVerdict.almost,
      similarity: 0.92,
      normalizedExpected: normalizedExpected,
    );
  }

  final similarity = combinedSimilarity(normalizedGiven, normalizedExpected);

  return AnswerCheck(
    verdict: similarity >= 0.85
        ? AnswerVerdict.almost
        : AnswerVerdict.wrong,
    similarity: similarity,
    normalizedExpected: normalizedExpected,
  );
}

List<String> _words(String text) =>
    text.split(' ').where((word) => word.isNotEmpty).toList();

bool _containsWords(List<String> haystack, List<String> needle) {
  for (var start = 0; start + needle.length <= haystack.length; start++) {
    var matches = true;
    for (var offset = 0; offset < needle.length; offset++) {
      if (haystack[start + offset] != needle[offset]) {
        matches = false;
        break;
      }
    }
    if (matches) {
      return true;
    }
  }
  return false;
}

bool _onlySmallTypos(List<String> given, List<String> expected) {
  var typos = 0;
  for (var index = 0; index < given.length; index++) {
    final left = given[index];
    final right = expected[index];
    if (left == right) {
      continue;
    }
    if (left.length >= 6 &&
        right.length >= 6 &&
        _distance(left.split(''), right.split('')) <= 1) {
      typos++;
      if (typos > 1) {
        return false;
      }
      continue;
    }
    return false;
  }
  return true;
}

/// Similarité mixte caractères + mots, robuste aux petites variations.
double combinedSimilarity(String a, String b) {
  final characterScore = _ratio(a.split(''), b.split(''));
  final wordScore = _ratio(
    a.split(' ').where((word) => word.isNotEmpty).toList(),
    b.split(' ').where((word) => word.isNotEmpty).toList(),
  );
  return 0.6 * characterScore + 0.4 * wordScore;
}

double _ratio(List<String> a, List<String> b) {
  if (a.isEmpty && b.isEmpty) {
    return 1;
  }
  final longest = a.length > b.length ? a.length : b.length;
  return 1 - _distance(a, b) / longest;
}

int _distance(List<String> a, List<String> b) {
  if (a.isEmpty) {
    return b.length;
  }
  if (b.isEmpty) {
    return a.length;
  }

  var previous = List<int>.generate(b.length + 1, (index) => index);
  var current = List<int>.filled(b.length + 1, 0);

  for (var i = 1; i <= a.length; i++) {
    current[0] = i;
    for (var j = 1; j <= b.length; j++) {
      final substitution = previous[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1);
      final deletion = previous[j] + 1;
      final insertion = current[j - 1] + 1;
      current[j] = _min(substitution, deletion, insertion);
    }
    final swap = previous;
    previous = current;
    current = swap;
  }

  return previous[b.length];
}

int _min(int a, int b, int c) {
  final smallest = a < b ? a : b;
  return smallest < c ? smallest : c;
}
