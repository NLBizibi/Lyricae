"""Tests de non-régression du parseur et du rattachement des trous."""

from __future__ import annotations

import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from matching import match_answer, normalize  # noqa: E402
from wikitext import (  # noqa: E402
    extract_section,
    is_song_page,
    parse_blanks,
    parse_dates_section,
    parse_lyrics,
    parse_song,
)

WIKITEXT = """[[Liste des chansons existantes|Retour à la liste]]
<u>Interprète</u> : Patrick Fiori, Jean-Jacques Goldman et Christine Ricol
{{Année|2007}}

== Paroles ==
{{Légende paroles}}

'''Quatre mots sur un piano'''
'''Ceux qu'elle a laissés'''


'''Quatre c'est autant de trop'''
'''Je sais compter'''


''[Instrumental]''

== Dates de sortie ==
# 40 points : prise ([[Juillet 2014#Mercredi 2 juillet|Mercredi 2 juillet 2014 ; 2ème émission]])
# 30 points : non prise ([[Avril 2016#Mardi 5 avril|Mardi 5 avril 2016 ; 2ème émission]])
{{Date de sortie|9|novembre|2026|phase=50|prise=non|émission=2ème émission - Masters}}

== Trous ==
=== Dernières paroles données lors de la même chanson ===
* '''Ici donner les 2-3 dernières lignes données au candidat''' [coupure] ici mettre les 2-3 lignes

=== 50 points ===
* Je sais compter (19/01/2015)

=== 40 points ===
* À renseigner
* Lucifer depuis je rêve d'enfer (08/06/2019)

=== 30 points ===
* Pour un simple mot (24/07/2014) (17/03/2017) (21/01/2021)

=== Maestro ===
==== 1000 € ====
* Sais compter (03/11/2014) (25/01/2019)

== Vidéos ==
=== Chanson ===
https://youtu.be/example
=== Karaoké ===
https://www.youtube.com/watch?v=karaoke

[[Catégorie:Maestro]]
[[Catégorie:Entre 200 et 299 mots]]
[[Catégorie:Patrick Fiori]]
"""

LEGACY_TROUS = """
=== 10 points ===
* Chemins isolés (06/10/2014)

=== Ancienne formule ===
* 250 € :
* 500 € :
** Toujours réunis (07/05/2010)
* 1000 € :
* 2500 € :
* 5000 € :
** Et notre histoire a commencé (22/06/2009)
* 10000 € :
* 20000 € :
* 35000 € :
* 50000 € :
"""


class SectionTests(unittest.TestCase):
    def test_extract_section_stops_at_next_level_two(self) -> None:
        section = extract_section(WIKITEXT, "Paroles")
        self.assertIn("Quatre mots sur un piano", section)
        self.assertNotIn("Dates de sortie", section)

    def test_is_song_page(self) -> None:
        self.assertTrue(is_song_page(WIKITEXT))
        self.assertFalse(is_song_page("== Calendrier ==\n* rien"))


class LyricsTests(unittest.TestCase):
    def test_lines_markup_and_stanzas(self) -> None:
        stanzas = parse_lyrics(extract_section(WIKITEXT, "Paroles"))
        texts = [line.text for stanza in stanzas for line in stanza]
        self.assertEqual(
            texts,
            [
                "Quatre mots sur un piano",
                "Ceux qu'elle a laissés",
                "Quatre c'est autant de trop",
                "Je sais compter",
            ],
        )
        self.assertTrue(all(line.is_shown for stanza in stanzas for line in stanza))
        self.assertFalse(any("[Instrumental]" in text for text in texts))

    def test_repeat_markers(self) -> None:
        stanzas = parse_lyrics("'''Ligne (x 2)'''\n\n(x 3)\n''Deuxième''")
        self.assertEqual(stanzas[0][0].repeat_count, 2)
        self.assertEqual(stanzas[0][1].repeat_count, 3)
        self.assertTrue(stanzas[0][1].is_uncertain)

    def test_bold_repeat_marker_applies_to_next_stanza(self) -> None:
        stanzas = parse_lyrics("'''(x 2)'''\n\n\n\n'''Une ligne'''")
        self.assertEqual(stanzas[0][0].text, "Une ligne")
        self.assertEqual(stanzas[0][0].repeat_count, 2)


class BlankTests(unittest.TestCase):
    def test_standard_sections(self) -> None:
        blanks = {blank.answer: blank for blank in parse_blanks(extract_section(WIKITEXT, "Trous"))}
        self.assertNotIn("À renseigner", blanks)
        self.assertEqual(blanks["Je sais compter"].points, 50)
        self.assertEqual(blanks["Lucifer depuis je rêve d'enfer"].points, 40)
        self.assertEqual(blanks["Sais compter"].amount, 1000)
        self.assertEqual(
            blanks["Pour un simple mot"].dates, ["2014-07-24", "2017-03-17", "2021-01-21"]
        )

    def test_legacy_format(self) -> None:
        blanks = {blank.answer: blank for blank in parse_blanks(LEGACY_TROUS)}
        self.assertEqual(blanks["Toujours réunis"].legacy_amount, 500)
        self.assertEqual(blanks["Et notre histoire a commencé"].legacy_amount, 5000)

    def test_editorial_notes_are_stripped(self) -> None:
        section = """
=== 40 points ===
* Je te vois sur les<ref>La bonne réponse était « des photos ».</ref> photos (07/08/2008)
"""
        blanks = parse_blanks(section)
        self.assertEqual([blank.answer for blank in blanks], ["Je te vois sur les photos"])
        self.assertEqual(blanks[0].dates, ["2008-08-07"])

    def test_placeholders_and_ocr_dates(self) -> None:
        section = """
=== 20 points ===
* Tous ces vers tous ces airs (O6/O6/2016)
=== Maestro ===
* (date)
=== Ancienne formule ===
* 500 € :
** Toujours réunis (07/05/2010)
* Masters 2012 :
** Moi j'ai envie de rien (08/05/2012)
*'''Chanson à 100 000 €'''
** N'ai gardé que ce doux visage (27/06/2011)
"""
        blanks = {blank.answer: blank for blank in parse_blanks(section)}
        self.assertEqual(
            sorted(blanks),
            [
                "Moi j'ai envie de rien",
                "N'ai gardé que ce doux visage",
                "Toujours réunis",
                "Tous ces vers tous ces airs",
            ],
        )
        self.assertEqual(blanks["Tous ces vers tous ces airs"].dates, ["2016-06-06"])
        self.assertEqual(blanks["Toujours réunis"].legacy_amount, 500)
        self.assertIsNone(blanks["Moi j'ai envie de rien"].legacy_amount)
        self.assertEqual(blanks["Moi j'ai envie de rien"].format, "legacy")
        self.assertEqual(blanks["N'ai gardé que ce doux visage"].legacy_amount, 100000)

    def test_dates_section(self) -> None:
        index = parse_dates_section(extract_section(WIKITEXT, "Dates de sortie"))
        self.assertEqual(index["2014-07-02"], {"points": 40, "taken": True})
        self.assertEqual(index["2016-04-05"], {"points": 30, "taken": False})
        self.assertEqual(index["2026-11-09"], {"points": 50, "taken": False})


class MatchingTests(unittest.TestCase):
    def setUp(self) -> None:
        self.lines = [
            "Quatre mots sur un piano",
            "Je sais bien compter",
            "Moi j'aurais tout fait pour elle pour un simple mot",
            "Ma vie en plus beau",
        ]

    def test_normalisation(self) -> None:
        self.assertEqual(normalize("Quatre  mots, sur un PIANO !"), "quatre mots sur un piano")
        self.assertEqual(normalize("Cœur à l'œuvre"), "coeur a l oeuvre")
        self.assertEqual(normalize("Été — déjà"), "ete deja")

    def test_exact_substring(self) -> None:
        match = match_answer("un piano", self.lines)
        self.assertIsNotNone(match)
        self.assertEqual(match.line_index, 0)
        self.assertEqual(match.status, "matched")

    def test_token_containment(self) -> None:
        match = match_answer("Sais compter", self.lines)
        self.assertIsNotNone(match)
        self.assertEqual(match.line_index, 1)
        self.assertEqual(match.method, "tokens")

        match = match_answer("Tout fait pour elle pour un simple mot", self.lines)
        self.assertIsNotNone(match)
        self.assertEqual(match.line_index, 2)

    def test_token_gap_tolerates_elisions(self) -> None:
        match = match_answer(
            "Le revolver et le chapeau clown",
            ["Moi les ch'vaux l'revolver et l'chapeau clown"],
        )
        self.assertIsNotNone(match)
        self.assertEqual(match.method, "tokens-gap")
        self.assertEqual((match.line_index, match.span), (0, 1))

    def test_token_gap_across_lines(self) -> None:
        match = match_answer(
            "Chacun sa liberté chacun son tempo chacun sa solitude chacun sa lassitude",
            [
                "Chacun sa liberté",
                "Chacun son tempo",
                "Chacun sa solitude",
                "Chacun sa lassitude",
            ],
        )
        self.assertIsNotNone(match)
        self.assertEqual((match.line_index, match.span), (0, 4))

    def test_multiline_span_is_trimmed(self) -> None:
        match = match_answer(
            "premiere ligne du trou deuxieme ligne du trou",
            ["contexte inutile", "premiere ligne du trou", "deuxieme ligne du trou"],
        )
        self.assertIsNotNone(match)
        self.assertEqual(match.line_index, 1)
        self.assertEqual(match.span, 2)

    def test_multiline_offset_starts_at_first_answer_word(self) -> None:
        match = match_answer(
            "Les survêts et les houppettes Sabrina et Sept sur Sept",
            ["contexte", "Les survêts et les houppettes", "Sabrina et Sept sur Sept"],
        )
        self.assertIsNotNone(match)
        self.assertEqual((match.line_index, match.span, match.start), (1, 2, 0))

    def test_orphan_is_flagged(self) -> None:
        # Aucun candidat crédible : le trou sera marqué orphelin par le pipeline.
        self.assertIsNone(match_answer("Complètement autre chose", self.lines))

        match = match_answer("Ma vie en plus belle", self.lines)
        self.assertIsNotNone(match)
        self.assertEqual(match.status, "partial")


class EndToEndTests(unittest.TestCase):
    def test_parse_song(self) -> None:
        song = parse_song(
            {
                "pageid": 789,
                "title": "4 mots sur un piano",
                "revid": 1,
                "timestamp": "2026-01-01T00:00:00Z",
                "content": WIKITEXT,
            }
        )
        self.assertEqual(song.year, 2007)
        self.assertEqual(song.artists, ["Patrick Fiori", "Jean-Jacques Goldman", "Christine Ricol"])
        self.assertTrue(any(category == "Maestro" for category in song.categories))
        self.assertEqual(len(song.stanzas), 2)
        self.assertEqual(len(song.blanks), 4)
        self.assertEqual(song.medias, [
            ("clip", "https://youtu.be/example"),
            ("karaoke", "https://www.youtube.com/watch?v=karaoke"),
        ])


if __name__ == "__main__":
    unittest.main()
