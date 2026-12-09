# Pipeline d'import du catalogue

Convertit le [wiki NOPLP](https://n-oubliez-pas-les-paroles.fandom.com/fr) en une base
SQLite `catalog.db` embarquable dans l'application Flutter.

## Prérequis

Python 3.11+ (aucune dépendance externe).

## Utilisation

```bash
# Échantillon de 300 pages (validation rapide du parseur)
python3 tools/import/import_wiki.py --sample 300

# Wiki complet
python3 tools/import/import_wiki.py

# Deux titres précis (debug)
python3 tools/import/import_wiki.py --titles "1er gaou|4 mots sur un piano"
```

Options utiles :

| Option | Effet |
|---|---|
| `--out build` | Dossier de sortie (défaut `build/`) |
| `--cache build/cache` | Cache du wikitext (reprise sans réseau) |
| `--limit N` | N premières pages |
| `--sample N` | N pages tirées au hasard (graine fixe) |
| `--refresh` | Ignore le cache |
| `--delay 0.5` | Délai minimum entre requêtes API |
| `--version 2026.12.09` | Version du catalogue |

## Sorties

- `catalog.db` — base SQLite en lecture seule (catalogue : chansons, lignes, trous)
- `manifest.json` — version, statistiques, taille et SHA-256 du catalogue
- `report.md` — rapport de qualité : trous orphelins, chansons sans paroles, erreurs

## Tests

```bash
python3 -m unittest discover -s tools/import/tests -v
```

## Règles de parsing

- Une page est une chanson si elle contient `== Paroles ==` **et** un champ `Interprète`.
- `'''gras'''` = texte montré à l'émission, `''italique''` = texte incertain.
- `(x N)` en fin de ligne ou seul avant un paragraphe = répétition.
- Les trous proviennent de la section `Trous` :
  - sections `N points` (10 à 50) ;
  - sections `Maestro` avec paliers variables selon les époques (1 000 → 20 000 €,
    et 250 → 50 000 € pour l'ancienne formule) ;
  - entrées « À renseigner » ignorées.
- Chaque trou est rattaché à une ligne par correspondance exacte, containment par mots,
  puis similarité floue. Les orphelins sont conservés et signalés, jamais supprimés.

## Bonnes pratiques réseau

- API MediaWiki uniquement, jamais de scraping HTML.
- User-Agent explicite, `maxlag`, lots de 50, ≤ 1 requête/0,5 s par défaut.
- Cache disque par page : un second passage ne refait aucune requête.
