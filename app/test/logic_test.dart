import 'package:flutter_test/flutter_test.dart';
import 'package:lyricae/src/logic/answer_check.dart';
import 'package:lyricae/src/logic/masking.dart';
import 'package:lyricae/src/logic/srs.dart';
import 'package:lyricae/src/logic/text_normalizer.dart';

void main() {
  group('normalizeText', () {
    test('minuscules, accents et ponctuation', () {
      expect(normalizeText("Cœur à l'œuvre !"), 'coeur a l oeuvre');
      expect(normalizeText('ÉTÉ 2026'), 'ete 2026');
      expect(normalizeText('  déjà   vu  '), 'deja vu');
    });

    test('conserve les chiffres', () {
      expect(normalizeText('1er Gaou'), '1er gaou');
    });
  });

  group('checkAnswer', () {
    test('exact après normalisation', () {
      final result = checkAnswer('Sans plus y croire', 'sans plus y croire');
      expect(result.verdict, AnswerVerdict.correct);
      expect(result.similarity, 1);
    });

    test('faute légère acceptée comme presque', () {
      final result = checkAnswer('sans plus y croire', 'sans plus y croires');
      expect(result.verdict, AnswerVerdict.almost);
      expect(result.isSuccess, isTrue);
    });

    test('réponse contenant la bonne réponse acceptée', () {
      final result = checkAnswer(
        'sans plus y croire vraiment',
        'sans plus y croire',
      );
      expect(result.verdict, AnswerVerdict.almost);
    });

    test('un mot isolé inclus ne suffit pas', () {
      expect(
        checkAnswer('one plus one', 'one').verdict,
        AnswerVerdict.wrong,
      );
    });

    test('réponse vide refusée', () {
      expect(checkAnswer('', 'One plus one').verdict, AnswerVerdict.wrong);
    });

    test('réponse très différente refusée', () {
      expect(
        checkAnswer('one plus two', 'One plus one').verdict,
        AnswerVerdict.wrong,
      );
    });
  });

  group('maskAnswer', () {
    const lines = ['Sans plus y croire', 'Que ce doux visage'];

    test('masque la réponse avec les petits mots', () {
      final masked = maskAnswer(
        lines: lines,
        targetLine: 0,
        offsetStart: 0,
        span: 1,
        answer: 'y croire',
      );
      expect(masked.before, 'Sans plus ');
      expect(masked.revealed, 'y croire');
      expect(masked.after, '\nQue ce doux visage');
      expect(masked.answerFound, isTrue);
      expect(masked.masked, isNot(contains('croire')));
    });

    test('masque sur plusieurs lignes', () {
      final masked = maskAnswer(
        lines: lines,
        targetLine: 0,
        offsetStart: 10,
        span: 2,
        answer: 'y croire Que ce doux visage',
      );
      expect(masked.answerFound, isTrue);
      expect(masked.revealed, 'y croire\nQue ce doux visage');
    });

    test('ignore les petits mots entre les mots significatifs', () {
      const longLine = [
        'Je vais finir par me poser les mauvaises questions',
      ];
      final masked = maskAnswer(
        lines: longLine,
        targetLine: 0,
        offsetStart: 0,
        span: 1,
        answer: 'Je vais finir par me poser les mauvaises questions',
      );
      expect(masked.answerFound, isTrue);
      expect(masked.revealed, longLine.first);
      expect(masked.before, isEmpty);
    });

    test('repli quand la réponse est introuvable', () {
      final masked = maskAnswer(
        lines: lines,
        targetLine: 0,
        offsetStart: 0,
        span: 1,
        answer: 'une phrase totalement absente',
      );
      expect(masked.answerFound, isFalse);
      expect(masked.masked, isNotEmpty);
    });
  });

  group('SrsState', () {
    test('une réussite augmente l’intervalle', () {
      final now = DateTime(2026, 1, 1);
      final first = const SrsState().review(success: true, now: now);
      expect(first.streak, 1);
      expect(first.intervalDays, 1);
      expect(first.dueAt, now.add(const Duration(days: 1)));

      final second = first.review(success: true, now: now);
      expect(second.streak, 2);
      expect(second.intervalDays, 3);
    });

    test('un échec remet la série à zéro', () {
      final now = DateTime(2026, 1, 1);
      final failed = const SrsState(streak: 4, ease: 2.3)
          .review(success: false, now: now);
      expect(failed.streak, 0);
      expect(failed.lapses, 1);
      expect(failed.ease, lessThan(2.3));
      expect(failed.dueAt, now.add(const Duration(minutes: 10)));
    });
  });
}
