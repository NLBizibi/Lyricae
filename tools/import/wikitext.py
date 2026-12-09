"""Analyse du wikitext des pages de chansons du wiki NOPLP.

Le balisage du wiki est simple mais irrégulier. Ce module isole les règles de
parsing pour qu'elles soient testables et corrigeables sans toucher au reste du
pipeline.
"""

from __future__ import annotations

import html
import re
from dataclasses import dataclass, field

# ---------------------------------------------------------------------------
# Structures
# ---------------------------------------------------------------------------


@dataclass
class LyricLine:
    text: str
    is_shown: bool = False
    is_uncertain: bool = False
    repeat_count: int = 1


@dataclass
class BlankDraft:
    answer: str
    points: int | None = None
    amount: int | None = None
    legacy_amount: int | None = None
    dates: list[str] = field(default_factory=list)
    raw: str = ""
    format: str = "unknown"


@dataclass
class ParsedSong:
    pageid: int
    title: str
    revid: int | None
    timestamp: str | None
    source_url: str
    interpreter_raw: str
    artists: list[str]
    year: int | None
    categories: list[str]
    medias: list[tuple[str, str]]
    stanzas: list[list[LyricLine]]
    blanks: list[BlankDraft]
    dates_index: dict[str, dict]
    lyrics_raw: str


# ---------------------------------------------------------------------------
# Utilitaires généraux
# ---------------------------------------------------------------------------

_HEADING_RE = re.compile(r"^(={2,6})\s*(.+?)\s*\1\s*$")
_TEMPLATE_RE = re.compile(r"\{\{[^{}]*\}\}")
_FILE_LINK_RE = re.compile(r"\[\[(?:Fichier|Image|File):[^\]]*\]\]", re.I)
_CATEGORY_RE = re.compile(r"\[\[Catégorie:([^\]|]+)(?:\|[^\]]*)?\]\]", re.I)
_COMMENT_RE = re.compile(r"<!--.*?-->", re.S)
_REF_RE = re.compile(r"<ref[^>]*>.*?</ref>|<ref[^>]*/\s*>", re.S | re.I)
_BR_RE = re.compile(r"<br\s*/?>", re.I)
_TAG_RE = re.compile(r"</?[a-zA-Z][^>]*>")
_DATE_TROU_RE = re.compile(r"\(\s*([0-9Oo]{1,2})/([0-9Oo]{1,2})/(\d{4})\s*\)")
_X_ONLY_RE = re.compile(r"^\(\s*x\s*(\d+)\s*\)$", re.I)
_X_END_RE = re.compile(r"\(\s*x\s*(\d+)\s*\)\s*$", re.I)
_URL_RE = re.compile(r"https?://[^\s\]\|<>\"']+")

_MONTHS = {
    "janvier": 1,
    "fevrier": 2,
    "février": 2,
    "mars": 3,
    "avril": 4,
    "mai": 5,
    "juin": 6,
    "juillet": 7,
    "aout": 8,
    "août": 8,
    "septembre": 9,
    "octobre": 10,
    "novembre": 11,
    "decembre": 12,
    "décembre": 12,
}


def _strip_links(text: str) -> str:
    text = re.sub(r"\[\[([^\]|]+)\|([^\]]+)\]\]", r"\2", text)
    text = re.sub(r"\[\[([^\]]+)\]\]", r"\1", text)
    text = re.sub(r"\[https?://[^\s\]]+\s+([^\]]+)\]", r"\1", text)
    text = re.sub(r"\[https?://[^\]]*\]", "", text)
    return text


def _clean_inline(text: str) -> str:
    """Nettoie une ligne de texte wiki sans toucher au contenu utile."""
    text = _COMMENT_RE.sub(" ", text)
    text = _REF_RE.sub(" ", text)
    text = _strip_links(text)
    text = text.replace("'''", "").replace("''", "")
    text = _BR_RE.sub(" ", text)
    text = _TAG_RE.sub("", text)
    text = text.replace("[coupure]", " ").replace("[Coupure]", " ")
    text = html.unescape(text)
    text = re.sub(r"\s+", " ", text)
    return text.strip(" \t:;,-–—•*#")


def extract_section(wikitext: str, name: str) -> str:
    """Extrait une section de niveau 2 (== Nom ==)."""
    lines = wikitext.replace("\r\n", "\n").split("\n")
    start: int | None = None
    wanted = name.strip().lower()

    for index, line in enumerate(lines):
        match = re.match(r"^==\s*([^=]+?)\s*==\s*$", line)
        if match and match.group(1).strip().lower() == wanted:
            start = index + 1
            continue
        if start is not None and re.match(r"^==\s*[^=].*==\s*$", line):
            return "\n".join(lines[start:index])

    return "\n".join(lines[start:]) if start is not None else ""


# ---------------------------------------------------------------------------
# Métadonnées
# ---------------------------------------------------------------------------


def parse_interpreters(wikitext: str) -> tuple[str, list[str]]:
    match = re.search(
        r"(?:<u>\s*)?Interpr[èe]te(?:s)?\s*(?:</u>)?\s*:\s*(.+)", wikitext, re.I
    )
    if not match:
        return "", []

    raw = _REF_RE.sub("", match.group(1))
    raw = _clean_inline(raw)
    if not raw:
        return "", []

    parts = re.split(r"\s*(?:,|;|\s+et\s+|\s*&\s*|\s+/\s+)\s*", raw)
    artists = [part for part in (_clean_inline(p) for p in parts) if part]
    if len(artists) < 2 or any(len(a) <= 1 for a in artists):
        artists = [raw]
    return raw, artists


def parse_year(wikitext: str) -> int | None:
    match = re.search(r"\{\{\s*Ann[ée]e\s*\|\s*(\d{4})", wikitext, re.I)
    if match:
        return int(match.group(1))
    match = re.search(r"\|\s*ann[ée]e\s*=\s*(\d{4})", wikitext, re.I)
    return int(match.group(1)) if match else None


def parse_categories(wikitext: str) -> list[str]:
    seen: list[str] = []
    for name in _CATEGORY_RE.findall(wikitext):
        name = name.strip()
        if name and name not in seen:
            seen.append(name)
    return seen


def parse_medias(wikitext: str) -> list[tuple[str, str]]:
    section = extract_section(wikitext, "Vidéos")
    if not section:
        return []

    medias: list[tuple[str, str]] = []
    current = "clip"
    for line in section.splitlines():
        heading = re.match(r"^===\s*(.+?)\s*===\s*$", line)
        if heading:
            label = heading.group(1).lower()
            current = "karaoke" if "karaok" in label else "clip"
            continue
        for url in _URL_RE.findall(line):
            url = url.rstrip(").,;")
            if url and all(url != existing for _, existing in medias):
                medias.append((current, url))
    return medias


# ---------------------------------------------------------------------------
# Paroles
# ---------------------------------------------------------------------------


def _clean_lyrics_block(block: str) -> str:
    block = _COMMENT_RE.sub("", block)
    block = _REF_RE.sub("", block)
    block = _FILE_LINK_RE.sub("", block)
    for _ in range(3):  # modèles imbriqués simples
        block = _TEMPLATE_RE.sub("", block)
    block = _BR_RE.sub("\n", block)
    block = _strip_links(block)
    block = html.unescape(block)
    block = "\n".join(
        line
        for line in block.split("\n")
        if not re.match(r"^\s*\[\[(?:Catégorie|Fichier|Image):", line, re.I)
    )
    return block


def _is_stage_direction(text: str) -> bool:
    low = text.lower().strip()
    return bool(
        re.fullmatch(r"[\[(].*[\])]", low)
        or low in {"refrain", "couplet", "pont", "instrumental", "intro", "outro"}
        or re.fullmatch(r"(refrain|couplet|pont)\s*\d+", low)
    )


def parse_lyrics(section: str) -> list[list[LyricLine]]:
    """Découpe les paroles en strophes puis en lignes."""
    text = _clean_lyrics_block(section)
    text = text.replace("\r\n", "\n")

    stanzas: list[list[LyricLine]] = []
    pending_repeat = 1  # peut s'appliquer au bloc suivant

    for block in re.split(r"\n{3,}", text):
        lines: list[LyricLine] = []

        for raw in block.split("\n"):
            raw = raw.strip()
            if not raw or raw.startswith("|") or raw in {"__TOC__", "}}"}:
                continue

            without_markup = raw.replace("'''", "").replace("''", "").strip()

            # « (x 2) » seul (parfois en gras) s'applique à la suite.
            if _X_ONLY_RE.match(without_markup):
                pending_repeat = int(_X_ONLY_RE.match(without_markup).group(1))
                continue

            repeat = pending_repeat
            pending_repeat = 1

            is_shown = "'''" in raw
            is_uncertain = bool(re.search(r"(?<!')''(?!')", raw))

            # Le marqueur de répétition peut être à l'intérieur du gras/italique.
            tail = _X_END_RE.search(without_markup)
            if tail:
                repeat = int(tail.group(1))
                without_markup = _X_END_RE.sub("", without_markup).strip()

            cleaned = _clean_inline(without_markup)
            if not cleaned or _is_stage_direction(cleaned):
                continue

            lines.append(
                LyricLine(
                    text=cleaned,
                    is_shown=is_shown,
                    is_uncertain=is_uncertain,
                    repeat_count=repeat,
                )
            )

        if lines:
            stanzas.append(lines)

    return stanzas


# ---------------------------------------------------------------------------
# Trous
# ---------------------------------------------------------------------------


def _parse_french_date(text: str) -> str | None:
    match = re.search(
        r"(\d{1,2})(?:er)?\s+(janvier|f[ée]vrier|mars|avril|mai|juin|juillet|"
        r"ao[uû]t|septembre|octobre|novembre|d[ée]cembre)\s+(\d{4})",
        text,
        re.I,
    )
    if not match:
        return None
    day, month, year = match.groups()
    month_number = _MONTHS.get(month.lower().replace("û", "u"))
    if not month_number:
        return None
    return f"{int(year):04d}-{month_number:02d}-{int(day):02d}"


def parse_dates_section(section: str) -> dict[str, dict]:
    """Retourne {date ISO: {points, taken}} depuis « Dates de sortie »."""
    index: dict[str, dict] = {}

    for line in section.splitlines():
        line = line.strip()

        match = re.match(
            r"^#\s*(\d+)\s*points?\s*:\s*(non prise|prise)\b(.*)$", line, re.I
        )
        if match:
            iso = _parse_french_date(match.group(3))
            if iso:
                index[iso] = {
                    "points": int(match.group(1)),
                    "taken": match.group(2).lower() == "prise",
                }
            continue

        for template in re.findall(r"\{\{\s*Date de sortie\s*\|([^}]*)\}\}", line, re.I):
            parts = [p.strip() for p in template.split("|")]
            if len(parts) < 3:
                continue
            day, month, year = parts[0], parts[1], parts[2]
            month_number = _MONTHS.get(month.lower().replace("û", "u"))
            if not month_number or not year.isdigit():
                continue
            options = {}
            for part in parts[3:]:
                if "=" in part:
                    key, value = part.split("=", 1)
                    options[key.strip().lower()] = value.strip()
            points = options.get("phase")
            iso = f"{int(year):04d}-{month_number:02d}-{int(day):02d}"
            index[iso] = {
                "points": int(points) if points and points.isdigit() else None,
                "taken": options.get("prise", "").lower() in {"oui", "prise"},
            }

    return index


_PLACEHOLDER_ANSWER_RE = re.compile(
    r"^(?:\(?\s*date\s*\)?|à compléter|a completer|masters?\s*\d{0,4}|"
    r"tournoi.*|nombre d.apparition.*)$",
    re.I,
)


def _clean_blank_text(text: str) -> str:
    text = _TEMPLATE_RE.sub(" ", text)
    text = _clean_inline(text)
    text = re.sub(r"^[:\-–—\s]+", "", text)
    return text.strip()


def _extract_trou_dates(text: str) -> tuple[list[str], str]:
    """Extrait les dates (tolérance O/0) et le texte nettoyé des dates."""
    dates: list[str] = []
    for match in _DATE_TROU_RE.finditer(text):
        day, month, year = (
            part.replace("O", "0").replace("o", "0") for part in match.groups()
        )
        dates.append(f"{int(year):04d}-{int(month):02d}-{int(day):02d}")
    return dates, _DATE_TROU_RE.sub("", text)


def parse_blanks(section: str) -> list[BlankDraft]:
    blanks: list[BlankDraft] = []

    kind: str | None = None
    points: int | None = None
    amount: int | None = None
    legacy_amount: int | None = None
    skip_level: int | None = None

    for line in section.splitlines():
        stripped = line.strip()

        heading = _HEADING_RE.match(stripped)
        if heading:
            level = len(heading.group(1))
            title = heading.group(2).strip()
            low = title.lower()

            if skip_level is not None:
                if level <= skip_level:
                    skip_level = None
                else:
                    continue

            if "dernières paroles" in low:
                skip_level = level
                kind, points, amount, legacy_amount = None, None, None, None
                continue

            points = amount = legacy_amount = None
            if re.fullmatch(r"\d+\s*points?", low):
                kind = "points"
                points = int(re.match(r"(\d+)", low).group(1))
            elif "maestro" in low:
                kind = "maestro"
            elif "ancienne formule" in low:
                kind = "legacy"
            elif "€" in title:
                kind = "maestro"
                digits = re.sub(r"[^\d]", "", title)
                amount = int(digits) if digits else None
            else:
                kind = "other"
            continue

        if skip_level is not None:
            continue

        bullet = re.match(r"^(\*+)\s*(.*)$", stripped)
        if not bullet:
            continue
        text = bullet.group(2).strip()
        if not text:
            continue

        low = text.lower()
        if "renseigner" in low or low.startswith("ici donner") or "ici mettre" in low:
            continue

        if kind == "legacy":
            # Libellé de palier : « 500 € : », « Masters 2012 : » ou
            # « Chanson à 100 000 € » (parfois sans deux-points).
            label = re.fullmatch(r"(.+?)\s*:\s*", text)
            label_like = bool(label) or ("€" in text and not _DATE_TROU_RE.search(text))
            if label_like and not _DATE_TROU_RE.search(text):
                digits = re.search(r"(\d[\d\s]*)\s*€", text)
                legacy_amount = (
                    int(re.sub(r"\D", "", digits.group(1))) if digits else None
                )
                continue
        else:
            amount_label = re.fullmatch(r"([\d\s]+)\s*€\s*:?", text)
            if amount_label:
                amount = int(re.sub(r"\s", "", amount_label.group(1)))
                continue

        dates, text_without_dates = _extract_trou_dates(text)
        answer = _clean_blank_text(text_without_dates)
        if (
            not answer
            or not re.search(r"[a-zA-ZÀ-ÿ]", answer)
            or _PLACEHOLDER_ANSWER_RE.match(answer)
        ):
            continue

        blanks.append(
            BlankDraft(
                answer=answer,
                points=points if kind == "points" else None,
                amount=amount if kind == "maestro" else None,
                legacy_amount=legacy_amount if kind == "legacy" else None,
                dates=dates,
                raw=text,
                format=kind or "unknown",
            )
        )

    return blanks


# ---------------------------------------------------------------------------
# Entrée principale
# ---------------------------------------------------------------------------


def is_song_page(wikitext: str) -> bool:
    return bool(
        re.search(r"^==\s*Paroles\s*==\s*$", wikitext, re.M | re.I)
        and re.search(r"Interpr[èe]te(?:\s*</u>)?\s*:", wikitext, re.I)
    )


def parse_song(page: dict) -> ParsedSong:
    wikitext = page["content"]
    lyrics_raw = extract_section(wikitext, "Paroles")
    interpreter_raw, artists = parse_interpreters(wikitext)
    title = page["title"].replace("_", " ")

    return ParsedSong(
        pageid=page["pageid"],
        title=title,
        revid=page.get("revid"),
        timestamp=page.get("timestamp"),
        source_url=(
            "https://n-oubliez-pas-les-paroles.fandom.com/fr/wiki/"
            + title.replace(" ", "_")
        ),
        interpreter_raw=interpreter_raw,
        artists=artists,
        year=parse_year(wikitext),
        categories=parse_categories(wikitext),
        medias=parse_medias(wikitext),
        stanzas=parse_lyrics(lyrics_raw),
        blanks=parse_blanks(extract_section(wikitext, "Trous")),
        dates_index=parse_dates_section(extract_section(wikitext, "Dates de sortie")),
        lyrics_raw=lyrics_raw,
    )
