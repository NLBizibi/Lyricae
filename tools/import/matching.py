"""Normalisation et rattachement des trous aux lignes de paroles.

Un trou du wiki n'est pas toujours une sous-chaîne exacte de la ligne :
« Sais compter » correspond à « Je sais compter ». On combine donc :

1. recherche exacte sur texte normalisé ;
2. containment par jetons (tous les mots du trou, dans l'ordre) ;
3. similarité floue sur une fenêtre de 1 à 3 lignes, pré-filtrée par
   recouvrement de mots pour rester rapide sur ~7 000 chansons.

Le statut final est `matched`, `partial` ou `orphan`. Un orphelin n'est jamais
supprimé : il est signalé dans le rapport de qualité pour revue humaine.
"""

from __future__ import annotations

import re
import unicodedata
from dataclasses import dataclass
from difflib import SequenceMatcher

_SPECIAL = {
    "œ": "oe",
    "Œ": "oe",
    "æ": "ae",
    "Æ": "ae",
    "ß": "ss",
    "ø": "o",
    "Ø": "o",
    "’": "'",
    "‘": "'",
    "–": "-",
    "—": "-",
    "…": " ",
    "«": " ",
    "»": " ",
}

MATCHED_THRESHOLD = 0.95
PARTIAL_THRESHOLD = 0.80


def normalize_with_map(text: str) -> tuple[str, list[int]]:
    """Normalise et conserve la correspondance vers les index d'origine."""
    raw: list[str] = []
    raw_map: list[int] = []

    for index, char in enumerate(text):
        char = _SPECIAL.get(char, char)
        for decomposed in unicodedata.normalize("NFD", char):
            if unicodedata.combining(decomposed):
                continue
            low = decomposed.lower()
            if low.isalnum():
                raw.append(low)
                raw_map.append(index)
            else:
                raw.append(" ")
                raw_map.append(index)

    normalised: list[str] = []
    normalised_map: list[int] = []
    previous_space = True
    for char, origin in zip(raw, raw_map):
        if char == " ":
            if previous_space:
                continue
            previous_space = True
        else:
            previous_space = False
        normalised.append(char)
        normalised_map.append(origin)

    while normalised and normalised[-1] == " ":
        normalised.pop()
        normalised_map.pop()

    return "".join(normalised), normalised_map


def normalize(text: str) -> str:
    return normalize_with_map(text)[0]


@dataclass(frozen=True)
class PreparedLine:
    text: str
    norm: str
    norm_map: tuple[int, ...]
    tokens: tuple[str, ...]


@dataclass
class LineMatch:
    line_index: int
    span: int
    start: int
    ratio: float
    status: str
    method: str


def prepare_lines(lines: list[str]) -> list[PreparedLine]:
    prepared: list[PreparedLine] = []
    for text in lines:
        norm, mapping = normalize_with_map(text)
        prepared.append(
            PreparedLine(
                text=text,
                norm=norm,
                norm_map=tuple(mapping),
                tokens=tuple(norm.split()),
            )
        )
    return prepared


def _token_subsequence_start(answer_tokens: tuple[str, ...], line_tokens: tuple[str, ...]) -> int | None:
    if not answer_tokens:
        return None
    position = 0
    start = None
    for index, token in enumerate(line_tokens):
        if token == answer_tokens[position]:
            if position == 0:
                start = index
            position += 1
            if position == len(answer_tokens):
                return start
    return None


def _origin_offset(line: PreparedLine, normalized_start: int) -> int:
    if not line.norm_map:
        return 0
    index = min(max(normalized_start, 0), len(line.norm_map) - 1)
    return line.norm_map[index]


def _significant_tokens(tokens: tuple[str, ...]) -> tuple[str, ...]:
    """Ignore les mots très courts (articles, élisions) pour le matching tolérant."""
    long_tokens = tuple(token for token in tokens if len(token) >= 3)
    return long_tokens if len(long_tokens) >= 2 else tokens


def _walk_window(
    targets: tuple[str, ...],
    prepared: list[PreparedLine],
    start: int,
    span: int,
) -> tuple[int, int, int | None, int | None, int | None]:
    """Cherche les `targets` dans l'ordre, en tolérant quelques mots intercalés."""
    position = 0
    skips = 0
    started = False
    first_line = first_token_index = None
    last_line = None

    for line_index in range(start, start + span):
        for token_index, token in enumerate(prepared[line_index].tokens):
            if position < len(targets) and token == targets[position]:
                if not started:
                    started = True
                    first_line, first_token_index = line_index, token_index
                last_line = line_index
                position += 1
                if position == len(targets):
                    return position, skips, first_line, first_token_index, last_line
            elif started:
                skips += 1

    return position, skips, first_line, first_token_index, last_line


def _token_norm_position(line: PreparedLine, token_index: int) -> int:
    """Position du token dans `line.norm` (les tokens sont séparés par une espace)."""
    return sum(len(token) + 1 for token in line.tokens[:token_index])


def _token_gap_match(
    answer_tokens: tuple[str, ...],
    prepared: list[PreparedLine],
) -> LineMatch | None:
    """Rattachement tolérant : mots du trou dans l'ordre, avec quelques sauts.

    Couvre les cas où le wiki écrit la réponse sans élision (« le revolver »
    pour « l'revolver ») ou recolle plusieurs lignes de paroles.
    """
    targets = _significant_tokens(answer_tokens)
    if (
        len(targets) < 2
        or len("".join(answer_tokens)) < 8
        or not prepared
    ):
        return None

    max_skips = max(2, int(0.34 * len(answer_tokens)))

    for span in range(1, min(5, len(prepared)) + 1):
        best: LineMatch | None = None
        best_skips = max_skips + 1
        for start in range(0, len(prepared) - span + 1):
            matched, skips, first_line, first_index, last_line = _walk_window(
                targets, prepared, start, span
            )
            if matched != len(targets) or skips > max_skips or first_line is None:
                continue
            if best is not None and skips >= best_skips:
                continue

            trimmed_span = (last_line or first_line) - first_line + 1
            best_skips = skips
            best = LineMatch(
                line_index=first_line,
                span=trimmed_span,
                start=_origin_offset(
                    prepared[first_line],
                    _token_norm_position(prepared[first_line], first_index or 0),
                ),
                ratio=max(0.80, 0.96 - 0.02 * skips),
                # Un mot intercalé signifie que le texte du wiki diffère de la
                # ligne : on préfère signaler « partiel » pour revue.
                status="matched" if skips == 0 else "partial",
                method="tokens-gap",
            )
        if best is not None:
            return best

    return None


def _trim_span(
    prepared: list[PreparedLine],
    start: int,
    span: int,
    answer_tokens: tuple[str, ...],
) -> tuple[int, int, int]:
    """Réduit la fenêtre aux lignes qui contiennent réellement la réponse.

    Une fenêtre de 3 lignes peut inclure une ligne de contexte avant/après.
    On retire ces lignes et on calcule l'offset du premier mot significatif.
    """
    first, last = start, start + span - 1
    while first <= last and not any(
        token in prepared[first].tokens for token in answer_tokens
    ):
        first += 1
    while last >= first and not any(
        token in prepared[last].tokens for token in answer_tokens
    ):
        last -= 1

    if first > last:
        return start, span, 0

    present = [token for token in answer_tokens if token in prepared[first].tokens]
    if present:
        # On s'ancre sur le premier mot de la réponse présent dans la ligne.
        anchor = present[0]
        position = prepared[first].norm.find(anchor)
        offset = _origin_offset(prepared[first], max(position, 0))
    else:
        offset = 0

    return first, last - first + 1, offset


def _fuzzy_candidates(
    answer_norm: str,
    answer_tokens: tuple[str, ...],
    prepared: list[PreparedLine],
) -> list[tuple[float, int, int, str]]:
    """Retourne les meilleurs candidats (score de tokens, index, span, texte)."""
    answer_length = len(answer_norm.replace(" ", ""))
    if answer_length == 0:
        return []

    candidates: list[tuple[float, int, int, str]] = []
    for span in (1, 2, 3, 4, 5):
        for start in range(0, len(prepared) - span + 1):
            joined = " ".join(line.norm for line in prepared[start : start + span])
            tokens = joined.split()
            if not tokens:
                continue
            token_set = set(tokens)
            covered = sum(len(token) for token in answer_tokens if token in token_set)
            coverage = min(1.0, covered / answer_length)
            if coverage >= 0.60:
                candidates.append((coverage, start, span, joined))

    # À couverture égale, on préfère la fenêtre la plus courte.
    candidates.sort(key=lambda item: (-item[0], item[2]))
    return candidates[:8]


def match_prepared(answer: str, prepared: list[PreparedLine]) -> LineMatch | None:
    answer_norm = normalize(answer)
    if len(answer_norm.replace(" ", "")) < 2:
        return None

    answer_tokens = tuple(answer_norm.split())

    # 1. Recherche exacte.
    for index, line in enumerate(prepared):
        start = line.norm.find(answer_norm)
        if start >= 0:
            return LineMatch(
                line_index=index,
                span=1,
                start=_origin_offset(line, start),
                ratio=1.0,
                status="matched",
                method="exact",
            )

    # 2. Tous les mots du trou, dans l'ordre.
    for index, line in enumerate(prepared):
        start_token = _token_subsequence_start(answer_tokens, line.tokens)
        if start_token is not None:
            start = line.norm.find(" ".join(answer_tokens))
            return LineMatch(
                line_index=index,
                span=1,
                start=_origin_offset(line, max(start, 0)),
                ratio=0.98,
                status="matched",
                method="tokens",
            )

    # 3. Similarité floue, pré-filtrée par recouvrement de mots.
    best: LineMatch | None = None
    for coverage, start, span, joined in _fuzzy_candidates(
        answer_norm, answer_tokens, prepared
    ):
        matcher = SequenceMatcher(None, answer_norm, joined)
        ratio = matcher.ratio()
        longest = matcher.find_longest_match(0, len(answer_norm), 0, len(joined)).size
        containment = longest / max(len(answer_norm), 1)
        score = max(ratio, containment)

        if best is None or score > best.ratio:
            if score >= MATCHED_THRESHOLD:
                status = "matched"
            elif score >= PARTIAL_THRESHOLD:
                status = "partial"
            else:
                continue
            trimmed_start, trimmed_span, trimmed_offset = _trim_span(
                prepared, start, span, answer_tokens
            )
            best = LineMatch(
                line_index=trimmed_start,
                span=trimmed_span,
                start=trimmed_offset,
                ratio=score,
                status=status,
                method="fuzzy",
            )

    if best is not None:
        return best

    # 4. Dernier recours : mots du trou dans l'ordre, avec quelques sauts.
    return _token_gap_match(answer_tokens, prepared)


def match_answer(answer: str, lines: list[str]) -> LineMatch | None:
    """Compatibilité : prépare les lignes puis rattache la réponse."""
    return match_prepared(answer, prepare_lines(lines))
