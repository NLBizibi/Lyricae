# Cahier des charges — Lyricae

**Application mobile de révision des paroles pour « N'oubliez pas les paroles »**

| | |
|---|---|
| Version du document | 0.2 (MVP) |
| Date | 9 décembre 2026 |
| Auteur | Bizibi |
| Dépôt | https://github.com/NLBizibi/Lyricae |
| Statut | MVP implémenté, à valider sur appareil |

---

## 1. Résumé

Lyricae est une application **Flutter** (Android + iOS) qui aide à mémoriser les paroles des chansons
jouées dans l'émission *N'oubliez pas les paroles* (NOPLP).

La v1 se concentre sur **un seul mode de jeu, très soigné : « Le Trou »** (texte à trous inspiré
de la mécanique réelle de l'émission). Les paroles et les mots déjà demandés à l'antenne sont
importés depuis le **wiki Fandom francophone NOPLP**, puis stockés dans une **base SQLite locale**
embarquée dans l'application. L'app fonctionne **100 % hors-ligne**, sans compte. Une
synchronisation du catalogue via les releases GitHub est prévue dans un second temps.

Usage visé : **personnel / privé** (pas de publication sur les stores à ce stade).

---

## 2. Contexte et objectif

### 2.1 Le problème

Les candidats de NOPLP doivent restituer des paroles de chansons après une coupure. La difficulté
n'est pas de connaître la chanson, mais de :

- retrouver **le mot ou le groupe de mots exact** qui suit la coupure ;
- résister à la pression du chrono et du plateau ;
- réviser **les passages déjà tombés** lors des émissions précédentes.

Les outils existants (YouTube, paroles en ligne) ne permettent ni de s'entraîner activement, ni de
cibler les passages réellement piégeux.

### 2.2 La solution

Une app qui :

1. propose des **manches de quiz** sur les paroles, avec un trou à combler ;
2. réutilise les **« trous » réellement posés à l'émission** (avec leur valeur en points) ;
3. suit la progression et refait travailler en priorité ce qui est raté ;
4. fonctionne **hors-ligne**, en transports ou en loge, sans dépendre du réseau.

### 2.3 Objectifs mesurables de la v1

| Objectif | Cible |
|---|---|
| Catalogue importé | ≥ 90 % des pages « chanson » du wiki parsées |
| Trous exploitables | ≥ 95 % des entrées « Trous » rattachées à une ligne de paroles |
| Démarrage à froid | < 2 s sur un téléphone de milieu de gamme |
| Fonctionnement hors-ligne | 100 % des fonctions v1 |
| Temps de réponse d'une manche | < 100 ms entre deux actions |

---

## 3. Public et cas d'usage

**Persona principal :** candidat ou passionné de NOPLP, à l'aise avec un smartphone, qui révise
seul, souvent par sessions courtes (5–15 min).

| Cas d'usage | Description |
|---|---|
| CU-1 Réviser une chanson | Je cherche une chanson, je lance une manche, je tape le mot manquant. |
| CU-2 Réviser « ce qui est tombé » | Je lance une session composée uniquement de trous déjà posés à l'émission. |
| CU-3 Réviser en aléatoire | Je lance une session aléatoire parmi mes chansons favorites. |
| CU-4 Reprendre une session | Je quitte l'app, je la rouvre, je reprends là où j'en étais. |
| CU-5 Consulter les paroles | Je lis une fiche chanson complète, avec les passages mis en évidence. |

---

## 4. Périmètre

### 4.1 Inclus dans la v1

- Import du catalogue depuis le wiki (pipeline hors application).
- Base SQLite locale embarquée + recherche.
- Fiche chanson : paroles, interprète, année, liens karaoké, liste des trous.
- **Mode « Le Trou »** : manche, saisie, correction, score, aides.
- Suivi de progression par trou (répétition espacée simplifiée).
- Favoris.
- Écran de réglages (thème, taille de police, réinitialisation des stats).
- Crédit de la source et de la licence.

### 4.2 Hors périmètre v1 (backlog)

- Mode « La suite » (chanter les lignes suivantes).
- Mode « Duo / duel ».
- Lecture audio synchronisée / karaoké intégré.
- Comptes utilisateurs, cloud, classements.
- Import manuel de paroles par l'utilisateur.
- Publication sur les stores.
- Localisation hors français.
- Reconnaissance vocale.

---

## 5. Mode de jeu v1 : « Le Trou »

### 5.1 Principe

L'app affiche un extrait de paroles avec un **passage masqué**. L'utilisateur tape ce qui manque
(ou le dit à voix haute puis vérifie lui-même, cf. §5.6). La correction est immédiate.

Le trou provient, quand c'est possible, d'un **trou réellement posé à l'émission** (section
« Trous » du wiki), avec sa valeur : 10, 20, 30, 40 ou 50 points, ou un palier Maestro
(1 000 € → 20 000 €). Sinon, un trou est **généré automatiquement** sur une ligne de la chanson.

### 5.2 Déroulé d'une manche

1. Choix de la chanson (ou session aléatoire / favoris / « à revoir »).
2. Affichage du contexte : couplet/refrain précédent, puis la ligne à compléter avec `……`.
3. Saisie libre de la réponse (clavier), avec boutons **Indice** et **Passer**.
4. Validation → correction animée :
   - ✅ correct : la ligne complète s'affiche, points gagnés ;
   - ❌ incorrect : affichage de la réponse, la ligne est rejouée plus tard.
5. Fin de manche : récapitulatif (score, temps, aides, erreurs) et proposition de rejouer
   uniquement les erreurs.

### 5.3 Barème

| Situation | Points |
|---|---|
| Bonne réponse du premier coup | Valeur pleine du trou (10/20/30/40/50) |
| Bonne réponse après 1 indice | 50 % de la valeur |
| Bonne réponse après 2 indices | 25 % de la valeur |
| Mauvaise réponse / réponse révélée | 0 point, comptée comme échec |
| Série de 5 bonnes réponses consécutives | bonus ×1,2 (plafonné) |

Les trous Maestro sont convertis en **points de révision** (1 000 € = 60 pts, 2 000 € = 80,
5 000 € = 100, 10 000 € = 120, 20 000 € = 150) pour rester homogènes.

> Règle de calibrage : le barème est **configurable** et sera ajusté après les premiers tests
> utilisateurs. Ce qui compte en v1, c'est de mesurer la progression, pas de simuler l'émission.

### 5.4 Tolérance de saisie

La correction est **indulgente mais pas laxiste** (implémentée dans
`app/lib/src/logic/answer_check.dart`) :

- insensible à la casse, aux accents, aux ligatures (`œ`/`oe`), aux apostrophes (`'`/`’`) et à la
  ponctuation ; espaces multiples normalisés ;
- identique après normalisation → **bonne réponse** ;
- si la saisie contient la réponse attendue (au moins deux mots) → **presque**, avec la réponse
  affichée ;
- une seule faute de frappe sur un mot de 6 lettres ou plus → **presque** ;
- similarité mixte caractères + mots ≥ **0,85** → **presque** ;
- toute autre différence → **raté**, avec la réponse attendue affichée.

> Le seuil de 0,85 et la tolérance aux fautes sont volontairement simples en v1. Le diff mot à mot
> et le réglage de tolérance sont prévus au backlog (§9, F-13).

### 5.5 Aides

| Aide | Effet | Coût | État v1 |
|---|---|---|---|
| Indice 1 | Révèle la première lettre de chaque mot | 50 % des points | ⏳ backlog |
| Indice 2 | Révèle la longueur + la première et la dernière lettre | 25 % des points | ⏳ backlog |
| Passer | Révèle la réponse | 0 point, échec enregistré | ✅ |

### 5.6 Vérification orale (mode « je chante »)

Option de manche sans clavier : l'utilisateur chante à voix haute, puis appuie sur **« Je l'avais »**
ou **« Raté »**. Ce mode auto-évalué est important pour coller à la réalité du plateau.

> ⏳ Non implémenté dans le MVP actuel ; prévu pour la fin de la v1 (J4).

### 5.7 Répétition espacée (simplifiée)

Chaque trou possède un état de révision inspiré des boîtes de Leitner. L'implémentation actuelle
(`app/lib/src/logic/srs.dart`, table `progress.db` → `srs`) utilise :

| Réussites consécutives | Délai avant révision |
|---|---|
| 0 (échec) | 10 minutes |
| 1 | 1 jour |
| 2 | 3 jours |
| 3 | 7 jours |
| 4 | 14 jours |
| 5 | 30 jours |
| 6 | 60 jours |
| 7 et + | 120 jours |

- Un échec remet la série à zéro, incrémente les oublis et réduit la facilité (plancher 1,3).
- Une réussite augmente la facilité (plafond 3,0) et avance dans les paliers.
- La session « Réviser » pioche d'abord dans les trous dont la date de révision est dépassée, puis
  complète avec des trous jamais vus (pondération `blank.weight` ≥ 10).

---

## 6. Source de données : le wiki Fandom NOPLP

### 6.1 Ce que contient le wiki

- **≈ 6 970 articles** (statistiques du wiki au 9/12/2026), dont la grande majorité sont des
  chansons ; le reste : interprètes, années, émissions, primes.
- Chaque page de chanson contient :
  - l'**interprète** et l'**année** ;
  - les **paroles complètes**, avec un balisage signifiant :
    - `'''gras'''` = texte réellement affiché à l'émission ;
    - `''italique''` = texte non montré à l'écran (donc incertain) ;
    - `(x 2)` = répétition d'une ligne ou d'un paragraphe ;
  - la section **« Trous »** : les passages demandés à l'émission, classés par valeur
    (10/20/30/40/50 points) et par palier Maestro (1 000 → 20 000 €), avec les dates et si le
    candidat a « pris » ou non ;
  - les **dates de sortie** (quand la chanson a été jouée) ;
  - des **liens vidéo** (chanson + karaoké YouTube) ;
  - des **catégories** : interprète, nombre de mots (`Entre 200 et 299 mots`), `Maestro`,
    `Maestro récurrente`, `Les trios`, `Les groupes`, `1er tube`, `Les mal aimées`…

**C'est exactement la matière première du jeu** : les trous réels et leur valeur.

### 6.2 API disponible

MediaWiki 1.43, API ouverte, **sans authentification** :

```http
GET https://n-oubliez-pas-les-paroles.fandom.com/fr/api.php
```

Points vérifiés le 9/12/2026 :

| Test | Résultat |
|---|---|
| `meta=siteinfo` | ✅ 200, wiki `frnoubliezpaslesparoles`, 6 967 articles |
| `list=allpages` | ✅ liste des titres |
| `prop=revisions&rvprop=content` (par lots) | ✅ contenu wikitext de plusieurs pages en un appel |
| `list=categorymembers` | ✅ membres d'une catégorie (ex. `Patrick Fiori`) |
| `meta=siteinfo&siprop=rightsinfo` | ✅ licence **CC-BY-SA** |
| `robots.txt` | ⚠️ 403 derrière un challenge Cloudflare |

Recommandations d'appel :

- `format=json&formatversion=2` ;
- lots de **50 titres** maximum (`titles=A|B|…`) ;
- `maxlag=5` et gestion du paramètre `continue` ;
- **User-Agent explicite** : `Lyricae/0.1 (projet personnel ; https://github.com/NLBizibi/Lyricae)`;
- **≤ 1 requête/seconde**, cache local, pas de crawl des pages HTML ;
- utiliser `prop=revisions&rvprop=ids|timestamp|content&rvslots=main` pour ne retélécharger que ce
  qui a changé (comparaison de `revid`).

### 6.3 Structure d'une page (exemple réel, `4 mots sur un piano`)

```wikitext
<u>Interprète</u> : Patrick Fiori, Jean-Jacques Goldman et Christine Ricol
{{Année|2007}}

== Paroles ==

{{Légende paroles}}

'''Quatre mots sur un piano'''
'''Ceux qu'elle a laissés'''
…
== Dates de sortie ==
# 40 points : prise ([[Juillet 2014#…|Mercredi 2 juillet 2014 ; 2ème émission]])
…
== Trous ==
=== 50 points ===
* Mon vent mes ailes ma vie en plus beau (19/01/2015)
=== 40 points ===
* Trop belle ou suis-je trop sot (02/07/2014)
…
=== Maestro ===
==== 1000 € ====
* Sais compter (03/11/2014) (25/01/2019)
…
[[Catégorie:Maestro]]
[[Catégorie:Entre 200 et 299 mots]]
[[Catégorie:Patrick Fiori]]
```

### 6.4 Pièges de qualité de données (à traiter dans le pipeline)

1. **Variantes de titres de sections** : `== Paroles ==`, `==Paroles==`, `== Paroles ==`.
2. **Entrées vides** : `* À renseigner` à ignorer.
3. **Le trou n'est pas toujours une sous-chaîne exacte** de la ligne :
   `Sais compter` ↔ `Je sais compter` ; `Tout fait pour elle` ↔ `Moi j'aurais tout fait pour elle`.
   → matching normalisé + similarité (Levenshtein ≥ 0,85), sinon entrée **orpheline** marquée
   « à vérifier » (jamais supprimée silencieusement).
4. **Un même trou peut apparaître plusieurs fois** (refrain) → on stocke toutes les occurrences.
5. **Paroles partielles/incertaines** en italique → ne jamais proposer un trou dont la réponse est
   incertaine, sauf si l'utilisateur active « inclure les passages incertains ».
6. **Pages non-chansons** (interprètes, années, émissions) → filtrer sur la présence de
   `== Paroles ==` **et** d'un `Interprète`.
7. **Deux formats pour les dates de sortie** : liste `#` ou modèle `{{Date de sortie|…}}`.
8. **Titres ambigus** (homonymes, reprises) → conserver le `pageid` comme clé stable, jamais le
   titre seul.
9. **Dates saisies avec des lettres** (`O6/O6/2016`) → normalisation `O` → `0`.
10. **Faux trous** (`* (date)`, `* Masters 2012 :`) → ignorés ou traités comme libellés de palier.
11. **Pages ébauches** (`{{Chanson non proposée}}`, section « Paroles » vide) → exclues du
    catalogue et comptées séparément, pas considérées comme des erreurs.

### 6.5 Cadre juridique (important)

| Élément | Statut |
|---|---|
| Texte du wiki | **CC-BY-SA** (confirmé par `rightsinfo`) |
| Paroles des chansons | **Œuvres protégées** — le wiki ne détient pas les droits |

Conséquences :

- **Usage personnel/privé (choix retenu)** : risque faible. L'app doit malgré tout **créditer**
  le wiki, lier la page source et mentionner la licence CC-BY-SA.
- **Publication publique** (hors périmètre) : il faudrait soit des accords avec les éditeurs
  (SACEM/ayants droit), soit ne diffuser que des paroles **fournies par l'utilisateur**.
  À prévoir dans l'architecture, pas à improviser plus tard.
- Le pipeline doit conserver pour chaque chanson : `source_url`, `source_revid`,
  `source_timestamp`, afin de pouvoir attribuer et mettre à jour proprement.

### 6.6 Politique d'accès

- Pas de scraping HTML : **API uniquement**.
- Requêtes groupées, cache, backoff exponentiel en cas d'erreur 429/5xx.
- Le catalogue est **généré hors ligne** (voir §7.2) : l'app ne tape jamais le wiki à chaque
  lancement. La mise à jour est un acte explicite (ou planifiée).
- Si Cloudflare bloque l'IP (risque réel sur les runners CI), le pipeline doit pouvoir tourner en
  local et publier l'artefact manuellement.

---

## 7. Architecture

### 7.1 Vue d'ensemble

```
┌────────────────────────────┐        ┌──────────────────────────────┐
│  Wiki Fandom NOPLP (API)   │        │  Dépôt GitHub « Lyricae »    │
└─────────────┬──────────────┘        │                              │
              │  MediaWiki API        │  ┌────────────────────────┐  │
              ▼                       │  │ tools/import (Python 3)│  │
┌────────────────────────────┐        │  │  - fetch par lots      │  │
│  Pipeline d'import (ETL)   │───────▶│  │  - parse wikitext      │  │
│  hors application          │        │  │  - normalise           │  │
└────────────────────────────┘        │  │  - construit catalog.db│  │
              │                       │  └───────────┬────────────┘  │
              │  catalog.db           │              │ GitHub Actions │
              ▼                       │              ▼ (hebdo)       │
┌────────────────────────────┐        │  ┌────────────────────────┐  │
│  Release GitHub            │◀───────┼──│  assets/catalog.db     │  │
│  (asset catalog.db + json) │        │  └────────────────────────┘  │
└─────────────┬──────────────┘        └──────────────────────────────┘
              │  téléchargement (v1.1+)
              ▼
┌──────────────────────────────────────────────┐
│  App Flutter (Android / iOS)                 │
│  ├─ UI Material 3 (widgets natifs)           │
│  ├─ catalog.db embarqué (lecture seule)      │
│  ├─ progress.db local (SRS + tentatives)     │
│  └─ Moteur de quiz testable en pur Dart      │
└──────────────────────────────────────────────┘
```

### 7.2 Pipeline d'import (ETL)

Outil en ligne de commande, **en Python 3 sans dépendance externe** dans la v1. Le pipeline est
déjà implémenté dans [`tools/import/`](../tools/import/README.md). Un portage en Dart pourra venir
plus tard si le partage des modèles avec l'app le justifie ; ce n'est pas bloquant.

Étapes :

1. **Découverte** : `list=allpages` (ns=0) → liste des `pageid`/titres.
2. **Filtrage** : récupérer le wikitext par lots de 50 ; garder les pages contenant `== Paroles ==`
   et `Interprète`.
3. **Parsing** :
   - métadonnées : interprète(s), année, catégories, vidéos ;
   - paroles : découpage en strophes → lignes ; détection du gras/italique ; gestion `(x N)` ;
   - trous : sections `N points` et `Maestro`/paliers, dates, « prise »/« non prise ».
4. **Rattachement** : chaque trou est localisé dans les paroles (normalisation + fuzzy).
   Sortie : `matched`, `partial`, `orphan`.
5. **Validation** : rapport de qualité (`pages_ok`, `pages_ko`, `trous_matched`, `trous_orphans`,
   liste des 200 orphelins les plus fréquents).
6. **Génération** : `catalog.db` (SQLite pré-rempli, index) + `manifest.json` (version, date,
   taille, sha256) + `report.md` (rapport de qualité et orphelins).
7. **Publication** : release GitHub `catalog-YYYY.MM.DD` avec les assets.

**Idempotence** : le pipeline repart de zéro à chaque exécution et produit un artefact déterministe
(tri stable, pas d'horodatage volatile dans le hash).

### 7.3 Application Flutter

- **Local-first** : `catalog.db` (28 Mo) est livré en asset (`app/assets/catalog.db`), copié une
  fois dans le dossier de support de l'app, puis ouvert en lecture seule. La version du catalogue
  est lue dans `catalog_manifest.json` ; un changement de version déclenche une nouvelle copie
  (écriture dans un fichier temporaire puis renommage).
- **Progression séparée** : `progress.db` (SRS + tentatives) est créé au premier lancement et
  n'est jamais écrasé par une mise à jour du catalogue. Les clés sont les `blank.external_key`.
- **Aucune requête réseau en v1.**
- **Moteur de quiz** isolé de l'UI : normalisation, correction, masquage et SRS sont des fonctions
  pures testables (`app/lib/src/logic/`).
- **État** : `InheritedWidget` (`AppScope`) et `setState`, sans dépendance externe.
  **Navigation** : `Navigator`/`MaterialPageRoute`. **DB** : paquet `sqlite3` + requêtes SQL
  explicites, sans ORM ni génération de code.
- **Écrans** : accueil (stats, révision, recherche), fiche chanson (trous + aperçu masqué), quiz
  (saisie, correction, bilan), feuille « À propos ».
- **Thème** : Material 3, clair/sombre, couleur d'accent unique (`#5B3FD1`).
- **Tests** : `flutter_test` (logique pure + requêtes réelles sur `build/catalog.db`).

### 7.4 Base locale : tables applicatives vs catalogue

Deux fichiers SQLite :

- **`catalog.db`** (lecture seule, remplaçable) : `meta`, `artist`, `song`, `song_artist`,
  `section`, `line`, `blank`, `blank_occurrence`, `media`, `category`, `song_category`.
- **`progress.db`** (jamais écrasé) :
  - `srs(blank_key, ease, streak, lapses, interval_days, due_at, last_seen)` ;
  - `attempt(id, blank_key, song_id, verdict, success, given, created_at)`.

Lors d'une mise à jour du catalogue : on remplace le fichier catalogue, et la progression est
reconnectée via `blank.external_key` (stable entre imports). Les favoris, réglages et la reprise
de session sont prévus dans `progress.db` (backlog).

### 7.5 Synchronisation future (v1.1+)

- L'app interroge un `manifest.json` (hébergé en release GitHub) : version, taille, sha256.
- Téléchargement du `catalog.db` si version plus récente, vérification du hash, remplacement
  transactionnel, conservation des données utilisateur.
- Pas de backend, pas de compte → coût nul, confidentialité totale.
- Option « Vérifier les mises à jour » manuelle + rappel discret au lancement.

---

## 8. Modèle de données (SQLite)

```sql
-- ---------- CATALOGUE ----------
CREATE TABLE meta (
  key    TEXT PRIMARY KEY,
  value  TEXT NOT NULL
);

CREATE TABLE artist (
  id            INTEGER PRIMARY KEY,
  name          TEXT NOT NULL UNIQUE,
  slug          TEXT NOT NULL UNIQUE
);

CREATE TABLE song (
  id                INTEGER PRIMARY KEY,
  wiki_page_id      INTEGER NOT NULL UNIQUE,
  title             TEXT NOT NULL,
  slug              TEXT NOT NULL,
  year              INTEGER,
  interpreter_raw   TEXT,               -- ligne « Interprète » d'origine
  lyrics_raw        TEXT NOT NULL,      -- wikitext de la section Paroles
  word_count_bucket TEXT,               -- ex. « Entre 200 et 299 mots »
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
  kind      TEXT NOT NULL DEFAULT 'strophe'  -- strophe | refrain | pont | instrumental
);

CREATE TABLE line (
  id            INTEGER PRIMARY KEY,
  section_id    INTEGER NOT NULL REFERENCES section(id) ON DELETE CASCADE,
  position      INTEGER NOT NULL,
  text          TEXT NOT NULL,          -- texte nettoyé
  is_shown      INTEGER NOT NULL DEFAULT 0,  -- gras = montré à l'émission
  is_uncertain  INTEGER NOT NULL DEFAULT 0,  -- italique
  repeat_count  INTEGER NOT NULL DEFAULT 1
);
CREATE INDEX idx_line_section ON line(section_id, position);

CREATE TABLE blank (
  id             INTEGER PRIMARY KEY,
  external_key   TEXT NOT NULL UNIQUE,  -- stable entre imports
  song_id        INTEGER NOT NULL REFERENCES song(id) ON DELETE CASCADE,
  line_id        INTEGER REFERENCES line(id),   -- NULL si orphelin
  line_span      INTEGER NOT NULL DEFAULT 1,    -- trou sur 1 à 5 lignes
  offset_start   INTEGER,               -- position dans line.text
  answer_text    TEXT NOT NULL,         -- réponse attendue
  answer_norm    TEXT NOT NULL,         -- réponse normalisée (recherche/correction)
  format         TEXT NOT NULL,         -- points | maestro | legacy | unknown
  points         INTEGER,               -- 10..50
  amount         INTEGER,               -- montant € (Maestro 250..20000, formule 250..100000)
  weight         INTEGER NOT NULL DEFAULT 10, -- points de révision
  match_status   TEXT NOT NULL,         -- matched | partial | orphan
  match_method   TEXT,                  -- exact | tokens | tokens-gap | fuzzy
  match_ratio    REAL,
  created_at     TEXT NOT NULL
);
CREATE INDEX idx_blank_song ON blank(song_id);

CREATE TABLE blank_occurrence (
  id        INTEGER PRIMARY KEY,
  blank_id  INTEGER NOT NULL REFERENCES blank(id) ON DELETE CASCADE,
  aired_on  TEXT,
  taken     INTEGER,                    -- 1 prise, 0 non prise, NULL inconnu
  raw       TEXT                        -- texte d'origine du wiki
);

CREATE TABLE media (
  id       INTEGER PRIMARY KEY,
  song_id  INTEGER NOT NULL REFERENCES song(id) ON DELETE CASCADE,
  kind     TEXT NOT NULL,               -- clip | karaoke
  url      TEXT NOT NULL
);

CREATE TABLE category (
  id    INTEGER PRIMARY KEY,
  name  TEXT NOT NULL UNIQUE,
  kind  TEXT NOT NULL                    -- artiste | mots | emission | autre
);

CREATE TABLE song_category (
  song_id      INTEGER NOT NULL REFERENCES song(id) ON DELETE CASCADE,
  category_id  INTEGER NOT NULL REFERENCES category(id),
  PRIMARY KEY (song_id, category_id)
);

-- ---------- PROGRESSION (progress.db, créé par l'app) ----------
CREATE TABLE srs (
  blank_key     TEXT PRIMARY KEY,       -- blank.external_key
  ease          REAL NOT NULL DEFAULT 2.3,
  streak        INTEGER NOT NULL DEFAULT 0,
  lapses        INTEGER NOT NULL DEFAULT 0,
  interval_days INTEGER NOT NULL DEFAULT 0,
  due_at        TEXT,                   -- ISO 8601 UTC, NULL = jamais révisé
  last_seen     TEXT
);

CREATE TABLE attempt (
  id         INTEGER PRIMARY KEY AUTOINCREMENT,
  blank_key  TEXT NOT NULL,
  song_id    INTEGER NOT NULL,
  verdict    TEXT NOT NULL,             -- correct | almost | wrong
  success    INTEGER NOT NULL,
  given      TEXT NOT NULL,
  created_at TEXT NOT NULL
);
CREATE INDEX idx_attempt_created ON attempt(created_at);
```

> Note : `attempt.blank_key` et `srs.blank_key` référencent `blank.external_key`.
> C'est ce qui permet de remplacer le catalogue sans perdre la progression de l'utilisateur.
> `progress.db` est indépendant du catalogue ; les tables `favorite`, `settings` et `session`
> (reprise de manche) seront ajoutées lors des jalons suivants.

---

## 9. Exigences fonctionnelles

| ID | Exigence | Priorité |
|---|---|---|
| F-01 | L'app démarre et fonctionne sans réseau, avec le catalogue embarqué. | Must |
| F-02 | Recherche par titre et par interprète (insensible aux accents, tolérante aux fautes). | Must |
| F-03 | Liste des chansons avec filtres (favoris, Maestro, déjà révisées, à revoir). | Must |
| F-04 | Fiche chanson : paroles complètes, passages montrés à l'émission mis en évidence, interprète, année, liens vidéo. | Must |
| F-05 | Lancer une manche « Le Trou » depuis une chanson. | Must |
| F-06 | Saisie clavier + correction normalisée + diff mot à mot. | Must |
| F-07 | Deux niveaux d'indice avec impact sur le score. | Must |
| F-08 | Mode oral auto-évalué (« Je l'avais » / « Raté »). | Must |
| F-09 | Session aléatoire et session « À revoir » (SRS). | Must |
| F-10 | Reprise d'une session interrompue. | Must |
| F-11 | Statistiques : trous vus, réussite, série en cours, temps moyen. | Should |
| F-12 | Favoris. | Should |
| F-13 | Réglages : thème, taille de texte, tolérance aux fautes, inclure passages incertains, réinitialiser les stats. | Should |
| F-14 | Écran « À propos » : version, crédit wiki + licence CC-BY-SA, lien cliquable vers le wiki. | Must |
| F-15 | Rapport de données : signaler un trou incohérent (stocké localement, exportable). | Could |
| F-16 | Vérification/mise à jour du catalogue via release GitHub. | v1.1 |
| F-17 | Import manuel de paroles par l'utilisateur. | v2 |

**État au 9/12/2026 (MVP en cours)** : F-01, F-05, F-06 (sans diff mot à mot), F-09 (SRS), F-11
(partiel), F-14 sont opérationnels. F-02 est une recherche par sous-chaîne
sans tolérance aux fautes ; F-03, F-04 (paroles complètes), F-07, F-08, F-10, F-12, F-13 et F-15
restent à faire.

---

## 10. Écrans

```
[Accueil]
 ├─ Stats : à réviser / aujourd'hui / réussite 7 j
 ├─ Bouton « Réviser » (SRS + nouveautés)
 ├─ Recherche (titre, interprète)
 ├─ Liste des chansons
 └─ Feuille « À propos »

[Recherche] ──▶ [Fiche chanson] ──▶ [Manche] ──▶ [Bilan de session]
                                   ▲
[Session « Réviser »] ─────────────┘

[Fiche chanson]
 ├─ Titre, année, interprète
 ├─ Badges : nombre de trous, Maestro
 ├─ Liste des trous (valeur + aperçu masqué)
 └─ Bouton « Réviser cette chanson »

[Manche]
 ├─ Progression « Trou n / N »
 ├─ Strophe avec le passage masqué
 ├─ Champ de saisie
 ├─ « Valider » / « Je ne sais pas »
 └─ Feedback : bonne réponse / presque / raté + réponse attendue

[Bilan]
 ├─ Bonnes réponses / total, pourcentage
 ├─ Détail exactes / presque / ratés
 └─ « Rejouer » / « Terminer »
```

**Backlog UI** : favoris, réglages, reprise de session, indices, mode oral, paroles complètes et
filtres. Les maquettes détaillées restent à produire ; le MVP sert de base de validation.

---

## 11. Exigences non fonctionnelles

| ID | Exigence |
|---|---|
| N-01 | **Hors-ligne total** en v1 ; aucune télémétrie, aucun compte. |
| N-02 | Temps de démarrage à froid < 2 s ; ouverture d'une fiche < 150 ms. |
| N-03 | Taille de l'APK cible < 60 Mo (catalogue compressé inclus). |
| N-04 | Base catalogue en lecture seule ; les écritures utilisateur dans des tables séparées. |
| N-05 | Migrations de base versionnées, jamais destructrices pour les données utilisateur. |
| N-06 | Accessibilité : police redimensionnable jusqu'à 200 %, contraste AA, libellés lecteur d'écran. |
| N-07 | Thème clair/sombre, Material 3. |
| N-08 | Pipeline Python : tests unitaires verts (`python3 -m unittest`), import complet reproductible. Code Dart de l'app : analyse statique sans avertissement, tests du moteur de quiz. |
| N-09 | Compatibilité Android ≥ 8.0 (API 26) et iOS ≥ 15. |
| N-10 | Aucune dépendance à un service payant pour la v1. |
| N-11 | Confidentialité : les statistiques restent sur l'appareil ; export/import JSON manuel possible (Could). |

---

## 12. Stack technique

| Couche | Choix | Justification |
|---|---|---|
| Framework | **Flutter 3.50 / Dart 3.14** | Un code pour Android + iOS, rendu natif, offline solide. |
| État | `InheritedWidget` + `setState` | Suffisant pour un MVP solo ; aucune dépendance de gestion d'état. |
| Navigation | `Navigator` + `MaterialPageRoute` | Écrans simples, pas de deep links en v1. |
| Base locale | **`sqlite3`** + SQL explicite | Requêtes directes, aucune génération de code ni ORM. |
| Modèles | classes Dart immuables (`models.dart`) | Simplicité, pas de `build_runner`. |
| Pipeline | **Python 3.12** (`tools/import`) | Zéro dépendance, rapide à itérer, déjà opérationnel. |
| Parseur wikitext | `re` + `html` (stdlib) | Le wikitext NOPLP est simple et régulier. |
| Fuzzy matching | `SequenceMatcher` + recouvrement de jetons | Rattachement rapide des trous aux lignes. |
| Tests | `unittest` (pipeline) + `flutter_test` (app) | 19 tests parseur + 18 tests app (logique et catalogue réel). |
| CI | GitHub Actions | Analyse, tests, build APK, génération du catalogue. |
| Distribution v1 | APK direct / builds locaux | Usage privé, pas de store. |
| Audio (v2) | just_audio + YouTube (selon faisabilité) | Hors périmètre v1. |

**Alternatives écartées** : React Native (moins bon pour l'offline SQLite riche et le pipeline
partagé), Kotlin+Swift natif (deux bases de code pour un projet solo), Riverpod/drift/go_router
(sur-dimensionnés pour un MVP à un seul écran de jeu, réévaluables si l'app grossit).

---

## 13. Planning indicatif

| Jalon | Contenu | État |
|---|---|---|
| J0 | Validation du présent document | ✅ |
| J1 | Pipeline : découverte, fetch, parsing paroles | ✅ 9/12/2026 |
| J2 | Trous + rattachement fuzzy + génération `catalog.db` | ✅ 9/12/2026 |
| J3 | Squelette Flutter : thème, navigation, ouverture DB, recherche, fiche chanson | ✅ 9/12/2026 |
| J4 | Moteur de quiz + correction + bilan | 🟡 clavier, correction et bilan faits ; indices, mode oral et score restants |
| J5 | SRS, sessions, reprise, stats, favoris, réglages | 🟡 SRS et stats faits ; reprise, favoris et réglages restants |
| J6 | Polissage UI, accessibilité, tests, build APK de test | 🟡 tests verts, build APK en cours ; accessibilité à valider |
| J7 | Recette sur un panel restreint, ajustements de barème | ⏳ |

Total indicatif : **3 à 4 semaines** à temps partiel.

**État au 9/12/2026 :** J1 et J2 sont terminés (voir Annexe C). Le catalogue complet contient
**3 034 chansons**, **138 075 lignes** et **35 397 trous**, dont **95,1 % rattachés**,
3,6 % partiels et 1,2 % d'orphelins. L'app Flutter démarre sur ce catalogue, avec recherche,
fiche chanson, quiz « Le Trou », correction tolérante, SRS et statistiques. `flutter analyze`
est sans erreur et les 18 tests de l'app sont verts.

---

## 14. Critères d'acceptation de la v1

1. Sur un échantillon de **500 chansons**, ≥ 90 % produisent au moins une strophe et une ligne.
2. ≥ 95 % des trous du wiki sont `matched` ou `partial` ; les orphelins sont listés dans un rapport.
3. Une manche complète se déroule sans réseau, y compris en mode avion.
4. La correction accepte « quatre mots sur un piano » pour « Quatre mots sur un piano » et refuse
   une réponse sans rapport.
5. Une session interrompue (app tuée) reprend au même point.
6. Un trou raté revient dans la session « À revoir » selon le planning SRS.
7. L'écran « À propos » crédite le wiki et la licence CC-BY-SA avec un lien cliquable.
8. `flutter analyze` sans erreur, tests du moteur de quiz et du parseur au vert.
9. L'APK s'installe et démarre sur un Android 8 et un Android 14.

**Avancement au 9/12/2026** : critères 1, 2, 4 et 8 validés. Le critère 3 est respecté par
construction (aucun appel réseau dans l'app) mais reste à confirmer en mode avion sur un appareil.
Critère 5 non implémenté (pas de reprise de session). Critère 6 couvert par le SRS et ses tests.
Critère 7 couvert (crédit + lien cliquable vers le wiki). Critère 9 en cours (build APK).

---

## 15. Risques

| Risque | Impact | Mitigation |
|---|---|---|
| Cloudflare bloque l'API (CI ou app) | Élevé | Pipeline en local + publication manuelle ; cache ; User-Agent explicite ; pas d'appel runtime. |
| Droit d'auteur sur les paroles | Élevé si publication | Usage privé assumé ; crédit CC-BY-SA ; architecture compatible avec un mode « paroles fournies par l'utilisateur ». |
| Qualité inégale du wiki (trous orphelins, sections manquantes) | Moyen | Rapport de qualité, marquage `orphan`, revue manuelle des cas fréquents. |
| Volume de données (≈ 7 000 pages) | Moyen | Base compressée, index, chargement paresseux des paroles, cible < 60 Mo. |
| Variantes de wikitext | Moyen | Parseur tolérant + tests de non-régression sur un corpus figé. |
| Dérive du périmètre vers plusieurs modes | Moyen | v1 verrouillée sur « Le Trou » ; backlog explicite. |
| Barème non représentatif de l'émission | Faible | Barème configurable, ajusté après tests. |

---

## 16. Questions ouvertes

1. **Nom et identité visuelle** : « Lyricae » est-il définitif ? Logo/couleur ?
2. **Périmètre du catalogue** : toutes les chansons, ou seulement celles ayant des trous renseignés ?
   (recommandation : toutes, mais l'onglet « À revoir » ne propose que les trous exploitables)
3. **Mode « La suite »** : à planifier en v1.1 ou v2 ?
4. **Audio** : souhaite-t-on un jour un karaoké intégré (complexité juridique et technique) ?
5. **Publication** : confirmation de l'usage strictement privé pour l'instant ?
6. **Multi-appareils** : un export/import manuel suffit-il, ou faut-il viser un sync cloud plus tard ?

---

## Annexe A — Exemples d'appels API

```bash
# 1. Informations générales et licence
curl -s 'https://n-oubliez-pas-les-paroles.fandom.com/fr/api.php?action=query&meta=siteinfo&siprop=general|statistics|rightsinfo&format=json&formatversion=2'

# 2. Liste des pages (pagination via continue)
curl -s 'https://n-oubliez-pas-les-paroles.fandom.com/fr/api.php?action=query&list=allpages&apnamespace=0&aplimit=500&format=json&formatversion=2'

# 3. Contenu de plusieurs pages (max 50 titres)
curl -s -G 'https://n-oubliez-pas-les-paroles.fandom.com/fr/api.php' \
  --data-urlencode 'action=query' \
  --data-urlencode 'prop=revisions' \
  --data-urlencode 'rvslots=main' \
  --data-urlencode 'rvprop=ids|timestamp|content' \
  --data-urlencode 'titles=4 mots sur un piano|1er gaou' \
  --data-urlencode 'format=json' --data-urlencode 'formatversion=2' \
  --data-urlencode 'maxlag=5'

# 4. Membres d'une catégorie
curl -s -G 'https://n-oubliez-pas-les-paroles.fandom.com/fr/api.php' \
  --data-urlencode 'action=query' --data-urlencode 'list=categorymembers' \
  --data-urlencode 'cmtitle=Catégorie:Patrick Fiori' --data-urlencode 'cmlimit=500' \
  --data-urlencode 'format=json' --data-urlencode 'formatversion=2'
```

## Annexe B — Format du manifeste de catalogue

```json
{
  "schema_version": 1,
  "catalog_version": "2026.12.09",
  "generated_at": "2026-12-09T08:30:00Z",
  "source": {
    "wiki": "https://n-oubliez-pas-les-paroles.fandom.com/fr",
    "license": "CC-BY-SA",
    "api": "https://n-oubliez-pas-les-paroles.fandom.com/fr/api.php"
  },
  "stats": {
    "pages_selected": 6966,
    "songs_parsed": 3034,
    "lines": 138075,
    "blanks": 35397,
    "matched": 33680,
    "partial": 1281,
    "orphan": 436
  },
  "assets": [
    { "name": "catalog.db", "size": 0, "sha256": "…" }
  ]
}
```

## Annexe C — Pipeline d'import (implémenté)

Le pipeline vit dans [`tools/import/`](../tools/import/README.md) et ne dépend que de la
bibliothèque standard Python.

```bash
# Échantillon aléatoire (validation)
python3 tools/import/import_wiki.py --sample 300

# Wiki complet
python3 tools/import/import_wiki.py --delay 0.4

# Tests de non-régression du parseur
python3 -m unittest discover -s tools/import/tests -v
```

Sorties : `build/catalog.db`, `build/manifest.json`, `build/report.md`.

**Import complet du 9/12/2026** : 6 966 pages lues, 3 034 chansons, 138 075 lignes,
35 397 trous (33 680 `matched`, 1 281 `partial`, 436 `orphan`), catalogue de 27,9 Mo.
Depuis le cache : 0 requête API et environ 27 s de génération.

Garde-fous intégrés : User-Agent explicite, `maxlag`, lots de 50, throttling (0,4–0,5 s),
cache disque par page, reprise sans réseau, rapport des orphelins pour revue manuelle.
