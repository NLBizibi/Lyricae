/// Normalisation du texte français pour la correction et la recherche.
///
/// Les mêmes règles qu'à l'import : minuscules, accents retirés, ligatures
/// développées, ponctuation transformée en espaces. « L'amour » et « lamour »
/// deviennent donc tous deux « l amour ».
library;

const Map<String, String> _foldings = {
  'à': 'a',
  'á': 'a',
  'â': 'a',
  'ã': 'a',
  'ä': 'a',
  'å': 'a',
  'ç': 'c',
  'è': 'e',
  'é': 'e',
  'ê': 'e',
  'ë': 'e',
  'ì': 'i',
  'í': 'i',
  'î': 'i',
  'ï': 'i',
  'ñ': 'n',
  'ò': 'o',
  'ó': 'o',
  'ô': 'o',
  'õ': 'o',
  'ö': 'o',
  'ù': 'u',
  'ú': 'u',
  'û': 'u',
  'ü': 'u',
  'ý': 'y',
  'ÿ': 'y',
  'œ': 'oe',
  'æ': 'ae',
  'ß': 'ss',
  'ø': 'o',
};

final RegExp _alphanumeric = RegExp(r'^[a-z0-9]+$');

String _fold(String character) => _foldings[character] ?? character;

/// Normalise un texte : « Cœur à l'œuvre ! » → « coeur a l oeuvre ».
String normalizeText(String input) {
  final buffer = StringBuffer();
  var pendingSpace = true;

  for (final rune in input.toLowerCase().runes) {
    final character = String.fromCharCode(rune);

    if (character == "'" || character == '’' || character == '‘') {
      if (!pendingSpace) {
        buffer.write(' ');
        pendingSpace = true;
      }
      continue;
    }

    final folded = _fold(character);
    if (_alphanumeric.hasMatch(folded)) {
      buffer.write(folded);
      pendingSpace = false;
    } else if (!pendingSpace) {
      buffer.write(' ');
      pendingSpace = true;
    }
  }

  return buffer.toString().trim();
}

/// Les mots significatifs d'une réponse (utilisés par le masquage).
List<String> significantWords(String text) {
  final words = normalizeText(text).split(' ').where((word) => word.isNotEmpty);
  final long = words.where((word) => word.length >= 3).toList();
  return long.length >= 2 ? long : words.toList();
}
