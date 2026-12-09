#!/usr/bin/env python3
"""Pipeline d'import du wiki NOPLP vers une base SQLite `catalog.db`.

Exemples :
    python3 tools/import/import_wiki.py --sample 300
    python3 tools/import/import_wiki.py                 # tout le wiki
    python3 tools/import/import_wiki.py --titles "1er gaou|4 mots sur un piano"

Sorties (par défaut dans ./build) :
    catalog.db     base SQLite prête à être embarquée dans l'app
    manifest.json  métadonnées + checksum, lu par l'app pour les mises à jour
    report.md      rapport de qualité du parsing
"""

from __future__ import annotations

import argparse
import hashlib
import json
import random
import sys
import time
from datetime import date, datetime, timezone
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

from catalog_db import SCHEMA_VERSION, build_catalog  # noqa: E402
from matching import LineMatch, match_prepared, prepare_lines  # noqa: E402
from wiki_api import WikiClient  # noqa: E402
from wikitext import ParsedSong, is_song_page, parse_song  # noqa: E402


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--out", default="build", help="Dossier de sortie (défaut: build)")
    parser.add_argument("--cache", default=None, help="Dossier de cache (défaut: <out>/cache)")
    parser.add_argument("--limit", type=int, default=0, help="Limiter aux N premières pages")
    parser.add_argument("--sample", type=int, default=0, help="Échantillon aléatoire de N pages")
    parser.add_argument("--seed", type=int, default=42, help="Graine de l'échantillon")
    parser.add_argument("--titles", default="", help="Titres séparés par | (debug)")
    parser.add_argument("--delay", type=float, default=0.5, help="Délai mini entre requêtes")
    parser.add_argument("--refresh", action="store_true", help="Ignorer le cache disque")
    parser.add_argument("--version", default=None, help="Version du catalogue (défaut: date)")
    return parser.parse_args()


def flatten_lines(song: ParsedSong) -> list[str]:
    return [line.text for stanza in song.stanzas for line in stanza]


def sha256_file(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def write_report(
    path: Path,
    *,
    stats: dict,
    orphans: list[dict],
    empty_lyrics: list[str],
    no_blanks: list[str],
    errors: list[tuple[str, str]],
    sample_songs: list[dict],
) -> None:
    lines: list[str] = []
    lines.append("# Rapport d'import — Lyricae\n")
    lines.append(f"Généré le {datetime.now(timezone.utc):%Y-%m-%d %H:%M UTC}\n")

    lines.append("## Chiffres clés\n")
    lines.append("| Indicateur | Valeur |")
    lines.append("|---|---:|")
    for key, label in (
        ("pages_listed", "Pages listées au total"),
        ("pages_selected", "Pages sélectionnées"),
        ("pages_fetched", "Pages récupérées"),
        ("pages_missing", "Pages introuvables"),
        ("stubs", "Ébauches (Chanson non proposée)"),
        ("song_candidates", "Pages « chanson » détectées"),
        ("songs_parsed", "Chansons parsées"),
        ("songs_with_lyrics", "Chansons avec paroles"),
        ("stanzas", "Strophes"),
        ("lines", "Lignes de paroles"),
        ("blanks", "Trous extraits"),
        ("matched", "Trous rattachés"),
        ("partial", "Trous partiels"),
        ("orphan", "Trous orphelins"),
    ):
        lines.append(f"| {label} | {stats.get(key, 0)} |")

    total = stats.get("blanks", 0) or 1
    lines.append(
        f"\nTaux de rattachement : **{100 * stats.get('matched', 0) / total:.1f} %** "
        f"(partiels : {100 * stats.get('partial', 0) / total:.1f} %, "
        f"orphelins : {100 * stats.get('orphan', 0) / total:.1f} %).\n"
    )

    if errors:
        lines.append("## Erreurs de parsing\n")
        for title, error in errors[:50]:
            lines.append(f"- **{title}** : `{error}`")
        lines.append("")

    if empty_lyrics:
        lines.append("## Pages chanson avec section « Paroles » vide\n")
        for title in empty_lyrics[:100]:
            lines.append(f"- {title}")
        lines.append("")

    if no_blanks:
        lines.append("## Chansons sans trou renseigné\n")
        for title in no_blanks[:100]:
            lines.append(f"- {title}")
        lines.append("")

    if orphans:
        lines.append("## Trous orphelins (à revoir)\n")
        lines.append("| Chanson | Réponse | Format | Valeur | Similarité |")
        lines.append("|---|---|---|---:|---:|")
        for item in orphans[:200]:
            value = item.get("points") or item.get("amount") or "?"
            lines.append(
                f"| {item['song']} | {item['answer']} | {item['format']} | "
                f"{value} | {item['ratio']:.2f} |"
            )
        lines.append("")

    if sample_songs:
        lines.append("## Échantillon de chansons parsées\n")
        lines.append("| Chanson | Lignes | Trous | Interprète |")
        lines.append("|---|---:|---:|---|")
        for item in sample_songs:
            lines.append(
                f"| {item['title']} | {item['lines']} | {item['blanks']} | "
                f"{item['interpreter']} |"
            )
        lines.append("")

    path.write_text("\n".join(lines), encoding="utf-8")


def main() -> int:
    args = parse_args()
    out_dir = Path(args.out).resolve()
    cache_dir = Path(args.cache).resolve() if args.cache else out_dir / "cache"
    out_dir.mkdir(parents=True, exist_ok=True)

    catalog_version = args.version or date.today().isoformat().replace("-", ".")
    started = time.monotonic()
    client = WikiClient(cache_dir=cache_dir, delay=args.delay, refresh=args.refresh)

    # ---------------------------------------------------------- Découverte
    if args.titles:
        titles = [title.strip() for title in args.titles.split("|") if title.strip()]
        page_by_title = client.fetch_titles(titles)
        pages = list({page["pageid"]: page for page in page_by_title.values()}.values())
        stats = {"pages_listed": len(titles), "pages_selected": len(titles)}
    else:
        listed = client.all_pages()
        stats = {"pages_listed": len(listed)}
        if args.sample and args.sample < len(listed):
            rng = random.Random(args.seed)
            listed = rng.sample(listed, args.sample)
        elif args.limit:
            listed = listed[: args.limit]
        stats["pages_selected"] = len(listed)
        fetched = client.fetch_titles(page["title"] for page in listed)
        # Plusieurs titres (redirections) peuvent résoudre vers la même page.
        pages = list({page["pageid"]: page for page in fetched.values()}.values())

    stats["pages_fetched"] = len(pages)
    stats["pages_missing"] = stats["pages_selected"] - len(pages)

    # ------------------------------------------------------------- Parsing
    parsed: list[tuple[ParsedSong, list[LineMatch | None]]] = []
    errors: list[tuple[str, str]] = []
    empty_lyrics: list[str] = []
    no_blanks: list[str] = []
    orphans: list[dict] = []
    sample_songs: list[dict] = []
    stats.update(
        {
            "stubs": 0,
            "song_candidates": 0,
            "songs_parsed": 0,
            "songs_with_lyrics": 0,
            "stanzas": 0,
            "lines": 0,
            "blanks": 0,
            "matched": 0,
            "partial": 0,
            "orphan": 0,
        }
    )

    for page in pages:
        if not is_song_page(page["content"]):
            continue
        stats["song_candidates"] += 1
        if "{{Chanson non proposée}}" in page["content"]:
            stats["stubs"] += 1
            continue
        try:
            song = parse_song(page)
        except Exception as exc:  # noqa: BLE001 - on veut continuer le lot
            errors.append((page["title"], f"{type(exc).__name__}: {exc}"))
            continue

        if not song.stanzas:
            empty_lyrics.append(song.title)
            continue

        stats["songs_parsed"] += 1
        stats["songs_with_lyrics"] += 1
        stats["stanzas"] += len(song.stanzas)
        stats["lines"] += sum(len(stanza) for stanza in song.stanzas)

        line_texts = flatten_lines(song)
        prepared = prepare_lines(line_texts)
        matches: list[LineMatch | None] = []
        for draft in song.blanks:
            match = match_prepared(draft.answer, prepared)
            matches.append(match)
            if match is None or match.status == "orphan":
                orphans.append(
                    {
                        "song": song.title,
                        "answer": draft.answer,
                        "format": "points" if draft.points else (
                            "maestro" if draft.amount else "legacy"
                        ),
                        "points": draft.points,
                        "amount": draft.amount or draft.legacy_amount,
                        "ratio": match.ratio if match else 0.0,
                    }
                )
            stats[match.status if match else "orphan"] = (
                stats.get(match.status if match else "orphan", 0) + 1
            )

        stats["blanks"] += len(song.blanks)
        if not song.blanks:
            no_blanks.append(song.title)
        parsed.append((song, matches))

        if len(sample_songs) < 20 and len(song.blanks) > 0:
            sample_songs.append(
                {
                    "title": song.title,
                    "lines": len(line_texts),
                    "blanks": len(song.blanks),
                    "interpreter": song.interpreter_raw,
                }
            )

    # --------------------------------------------------------------- Sortie
    catalog_path = out_dir / "catalog.db"
    build_catalog(parsed, catalog_path, catalog_version)

    generated_at = datetime.now(timezone.utc).replace(microsecond=0).isoformat()
    stats["duration_seconds"] = round(time.monotonic() - started, 1)
    stats["api_requests"] = client.request_count

    manifest = {
        "schema_version": SCHEMA_VERSION,
        "catalog_version": catalog_version,
        "generated_at": generated_at,
        "source": {
            "wiki": "https://n-oubliez-pas-les-paroles.fandom.com/fr",
            "api": "https://n-oubliez-pas-les-paroles.fandom.com/fr/api.php",
            "license": "CC-BY-SA",
        },
        "stats": stats,
        "assets": [
            {
                "name": "catalog.db",
                "size": catalog_path.stat().st_size,
                "sha256": sha256_file(catalog_path),
            }
        ],
    }
    (out_dir / "manifest.json").write_text(
        json.dumps(manifest, ensure_ascii=False, indent=2), encoding="utf-8"
    )
    write_report(
        out_dir / "report.md",
        stats=stats,
        orphans=orphans,
        empty_lyrics=empty_lyrics,
        no_blanks=no_blanks,
        errors=errors,
        sample_songs=sample_songs,
    )

    print("=" * 60)
    print(f"Catalogue : {catalog_path} ({catalog_path.stat().st_size / 1e6:.1f} Mo)")
    print(f"Requêtes API : {stats['api_requests']} | durée : {stats['duration_seconds']} s")
    print(
        "Chansons : {songs_parsed} | lignes : {lines} | trous : {blanks} "
        "(rattachés {matched}, partiels {partial}, orphelins {orphan})".format(**stats)
    )
    print(f"Rapport : {out_dir / 'report.md'}")
    print("=" * 60)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
