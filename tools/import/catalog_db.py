"""Construction de la base SQLite `catalog.db` à partir des chansons parsées."""

from __future__ import annotations

import hashlib
import sqlite3
from datetime import datetime, timezone
from pathlib import Path

from matching import LineMatch, normalize
from wikitext import ParsedSong

SCHEMA_VERSION = 1

SCHEMA = """
CREATE TABLE meta (
  key    TEXT PRIMARY KEY,
  value  TEXT NOT NULL
);

CREATE TABLE artist (
  id    INTEGER PRIMARY KEY,
  name  TEXT NOT NULL UNIQUE,
  slug  TEXT NOT NULL UNIQUE
);

CREATE TABLE song (
  id                INTEGER PRIMARY KEY,
  wiki_page_id      INTEGER NOT NULL UNIQUE,
  title             TEXT NOT NULL,
  slug              TEXT NOT NULL,
  year              INTEGER,
  interpreter_raw   TEXT,
  lyrics_raw        TEXT NOT NULL,
  word_count_bucket TEXT,
  is_maestro        INTEGER NOT NULL DEFAULT 0,
  source_url        TEXT NOT NULL,
  source_revid      INTEGER,
  source_timestamp  TEXT,
  updated_at        TEXT NOT NULL
);
CREATE INDEX idx_song_title ON song(title);

CREATE TABLE song_artist (
  song_id    INTEGER NOT NULL REFERENCES song(id) ON DELETE CASCADE,
  artist_id  INTEGER NOT NULL REFERENCES artist(id),
  role       TEXT NOT NULL DEFAULT 'principal',
  PRIMARY KEY (song_id, artist_id)
);

CREATE TABLE section (
  id        INTEGER PRIMARY KEY,
  song_id   INTEGER NOT NULL REFERENCES song(id) ON DELETE CASCADE,
  position  INTEGER NOT NULL,
  kind      TEXT NOT NULL DEFAULT 'strophe'
);

CREATE TABLE line (
  id            INTEGER PRIMARY KEY,
  section_id    INTEGER NOT NULL REFERENCES section(id) ON DELETE CASCADE,
  position      INTEGER NOT NULL,
  text          TEXT NOT NULL,
  is_shown      INTEGER NOT NULL DEFAULT 0,
  is_uncertain  INTEGER NOT NULL DEFAULT 0,
  repeat_count  INTEGER NOT NULL DEFAULT 1
);
CREATE INDEX idx_line_section ON line(section_id, position);

CREATE TABLE blank (
  id             INTEGER PRIMARY KEY,
  external_key   TEXT NOT NULL UNIQUE,
  song_id        INTEGER NOT NULL REFERENCES song(id) ON DELETE CASCADE,
  line_id        INTEGER REFERENCES line(id),
  line_span      INTEGER NOT NULL DEFAULT 1,
  offset_start   INTEGER,
  answer_text    TEXT NOT NULL,
  answer_norm    TEXT NOT NULL,
  format         TEXT NOT NULL,
  points         INTEGER,
  amount         INTEGER,               -- montant € (Maestro ou ancienne formule)
  weight         INTEGER NOT NULL DEFAULT 10,
  match_status   TEXT NOT NULL,
  match_method   TEXT,
  match_ratio    REAL,
  created_at     TEXT NOT NULL
);
CREATE INDEX idx_blank_song ON blank(song_id);

CREATE TABLE blank_occurrence (
  id        INTEGER PRIMARY KEY,
  blank_id  INTEGER NOT NULL REFERENCES blank(id) ON DELETE CASCADE,
  aired_on  TEXT,
  taken     INTEGER,
  raw       TEXT
);

CREATE TABLE media (
  id       INTEGER PRIMARY KEY,
  song_id  INTEGER NOT NULL REFERENCES song(id) ON DELETE CASCADE,
  kind     TEXT NOT NULL,
  url      TEXT NOT NULL
);

CREATE TABLE category (
  id    INTEGER PRIMARY KEY,
  name  TEXT NOT NULL UNIQUE,
  kind  TEXT NOT NULL
);

CREATE TABLE song_category (
  song_id      INTEGER NOT NULL REFERENCES song(id) ON DELETE CASCADE,
  category_id  INTEGER NOT NULL REFERENCES category(id),
  PRIMARY KEY (song_id, category_id)
);
"""

WEIGHTS = {
    "maestro": {1000: 60, 2000: 80, 5000: 100, 10000: 120, 20000: 150},
    "legacy": {250: 20, 500: 30, 1000: 40, 2500: 50, 5000: 60, 10000: 80,
               20000: 100, 35000: 120, 50000: 150},
}


def slugify(text: str) -> str:
    normalised = normalize(text)
    return "-".join(part for part in normalised.split() if part)[:120] or "sans-titre"


def unique_slug(base: str, used: set[str]) -> str:
    """Évite les collisions de slug entre deux noms distincts."""
    candidate = base
    suffix = 2
    while candidate in used:
        candidate = f"{base[:116]}-{suffix}"
        suffix += 1
    used.add(candidate)
    return candidate


def _category_kind(name: str, artists: set[str]) -> str:
    if name in artists:
        return "artiste"
    if "mots" in name.lower():
        return "mots"
    if name.startswith(("Maestro", "Même chanson")):
        return "emission"
    return "autre"


def _weight(draft) -> int:
    if draft.points:
        return draft.points
    if draft.amount:
        return WEIGHTS["maestro"].get(draft.amount, min(150, 50 + draft.amount // 200))
    if draft.legacy_amount:
        return WEIGHTS["legacy"].get(
            draft.legacy_amount, min(150, 20 + draft.legacy_amount // 400)
        )
    return 10


def _external_key(song: ParsedSong, draft, position: int) -> str:
    value = draft.points or draft.amount or draft.legacy_amount or 0
    payload = f"{song.pageid}|{normalize(draft.answer)}|{draft.points}|{value}|{position}"
    return hashlib.sha1(payload.encode("utf-8")).hexdigest()[:20]


def _format(draft) -> str:
    if draft.format in {"points", "maestro", "legacy"}:
        return draft.format
    if draft.points:
        return "points"
    if draft.amount:
        return "maestro"
    if draft.legacy_amount:
        return "legacy"
    return "unknown"


def build_catalog(
    songs: list[tuple[ParsedSong, list[LineMatch | None]]],
    output: Path,
    catalog_version: str,
) -> dict:
    output = Path(output)
    output.parent.mkdir(parents=True, exist_ok=True)
    if output.exists():
        output.unlink()

    now = datetime.now(timezone.utc).replace(microsecond=0).isoformat()
    connection = sqlite3.connect(output)
    connection.executescript(SCHEMA)
    connection.execute("PRAGMA foreign_keys = ON")

    artist_ids: dict[str, int] = {}
    artist_slugs: set[str] = set()
    category_ids: dict[str, int] = {}
    counters = {"songs": 0, "sections": 0, "lines": 0, "blanks": 0,
                "matched": 0, "partial": 0, "orphan": 0}

    for song, matches in sorted(songs, key=lambda item: item[0].title.lower()):
        if not song.stanzas:
            continue

        cursor = connection.execute(
            """INSERT INTO song (wiki_page_id, title, slug, year, interpreter_raw,
                                lyrics_raw, word_count_bucket, is_maestro,
                                source_url, source_revid, source_timestamp, updated_at)
               VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)""",
            (
                song.pageid,
                song.title,
                slugify(song.title),
                song.year,
                song.interpreter_raw,
                song.lyrics_raw,
                next((c for c in song.categories if "mots" in c.lower()), None),
                int(any(c.startswith("Maestro") for c in song.categories)),
                song.source_url,
                song.revid,
                song.timestamp,
                now,
            ),
        )
        song_id = cursor.lastrowid
        counters["songs"] += 1

        for artist in song.artists:
            if artist not in artist_ids:
                artist_ids[artist] = connection.execute(
                    "INSERT INTO artist (name, slug) VALUES (?, ?)",
                    (artist, unique_slug(slugify(artist), artist_slugs)),
                ).lastrowid
            connection.execute(
                "INSERT OR IGNORE INTO song_artist (song_id, artist_id) VALUES (?, ?)",
                (song_id, artist_ids[artist]),
            )

        for category in song.categories:
            if category not in category_ids:
                category_ids[category] = connection.execute(
                    "INSERT INTO category (name, kind) VALUES (?, ?)",
                    (category, _category_kind(category, set(song.artists))),
                ).lastrowid
            connection.execute(
                "INSERT OR IGNORE INTO song_category (song_id, category_id) VALUES (?, ?)",
                (song_id, category_ids[category]),
            )

        for kind, url in song.medias:
            connection.execute(
                "INSERT INTO media (song_id, kind, url) VALUES (?, ?, ?)",
                (song_id, kind, url),
            )

        line_ids: list[int] = []
        for section_index, stanza in enumerate(song.stanzas):
            cursor = connection.execute(
                "INSERT INTO section (song_id, position, kind) VALUES (?, ?, 'strophe')",
                (song_id, section_index),
            )
            section_id = cursor.lastrowid
            counters["sections"] += 1
            for position, line in enumerate(stanza):
                line_cursor = connection.execute(
                    """INSERT INTO line (section_id, position, text, is_shown,
                                        is_uncertain, repeat_count)
                       VALUES (?, ?, ?, ?, ?, ?)""",
                    (
                        section_id,
                        position,
                        line.text,
                        int(line.is_shown),
                        int(line.is_uncertain),
                        line.repeat_count,
                    ),
                )
                line_ids.append(line_cursor.lastrowid)
                counters["lines"] += 1

        used_keys: dict[str, int] = {}
        for position, draft in enumerate(song.blanks):
            key = _external_key(song, draft, position)
            used_keys[key] = used_keys.get(key, 0) + 1
            if used_keys[key] > 1:
                key = f"{key}-{used_keys[key]}"

            match = matches[position] if position < len(matches) else None
            in_bounds = match is not None and match.line_index < len(line_ids)
            line_id = line_ids[match.line_index] if in_bounds else None
            status = match.status if match else "orphan"

            connection.execute(
                """INSERT INTO blank (external_key, song_id, line_id, line_span,
                                      offset_start, answer_text, answer_norm, format,
                                      points, amount, weight, match_status,
                                      match_method, match_ratio, created_at)
                   VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)""",
                (
                    key,
                    song_id,
                    line_id,
                    match.span if match else 1,
                    match.start if match else None,
                    draft.answer,
                    normalize(draft.answer),
                    _format(draft),
                    draft.points,
                    draft.amount or draft.legacy_amount,
                    _weight(draft),
                    status,
                    match.method if match else None,
                    round(match.ratio, 4) if match else None,
                    now,
                ),
            )
            blank_id = connection.execute("SELECT last_insert_rowid()").fetchone()[0]
            counters["blanks"] += 1
            counters[status] = counters.get(status, 0) + 1

            for aired_on in draft.dates:
                info = song.dates_index.get(aired_on, {})
                taken = info.get("taken")
                connection.execute(
                    """INSERT INTO blank_occurrence (blank_id, aired_on, taken, raw)
                       VALUES (?, ?, ?, ?)""",
                    (blank_id, aired_on, None if taken is None else int(taken), draft.raw),
                )

    connection.executemany(
        "INSERT INTO meta (key, value) VALUES (?, ?)",
        [
            ("schema_version", str(SCHEMA_VERSION)),
            ("catalog_version", catalog_version),
            ("generated_at", now),
            ("source_wiki", "https://n-oubliez-pas-les-paroles.fandom.com/fr"),
            ("source_license", "CC-BY-SA"),
        ],
    )
    connection.commit()
    connection.execute("VACUUM")
    connection.close()

    return counters
