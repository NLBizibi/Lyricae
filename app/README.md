# Lyricae — application Flutter

Application mobile (Android / iOS) du mode **« Le Trou »** : elle affiche un extrait de paroles
avec un passage masqué, l'utilisateur tape ce qui manque, puis la correction est immédiate.

L'app est **hors-ligne** : le catalogue est embarqué en asset et la progression reste sur
l'appareil.

## Prérequis

- Flutter **3.50** (Dart 3.14) et un JDK 17 pour Android.
- Le catalogue généré : `../build/catalog.db` et `../build/manifest.json`.

```bash
# Depuis la racine du dépôt
python3 tools/import/import_wiki.py --delay 0.4
cp build/catalog.db app/assets/catalog.db
cp build/manifest.json app/assets/catalog_manifest.json
```

> `app/assets/catalog.db` (~28 Mo) et les dossiers de build sont ignorés par Git. Sur une
> installation neuve, exécuter le pipeline (ou récupérer l'artefact) avant `flutter build`.

## Lancer

```bash
cd app
flutter pub get
flutter run          # appareil ou émulateur connecté
```

Si Flutter n'est pas dans le `PATH` :

```bash
export PATH="$HOME/development/flutter/bin:$HOME/development/jdk/bin:$PATH"
export JAVA_HOME="$HOME/development/jdk"
export ANDROID_HOME="$HOME/development/android-sdk"
```

## Tests et analyse

```bash
flutter analyze
flutter test
```

- `test/logic_test.dart` : normalisation, correction tolérante, masquage, SRS (18 tests).
- `test/catalog_test.dart` : requêtes réelles sur `../build/catalog.db` (statistiques, recherche,
  trous, tirage aléatoire). Les tests sont ignorés si le catalogue n'a pas été généré.

## Build APK

```bash
flutter build apk --debug
# APK : build/app/outputs/flutter-apk/app-debug.apk
```

La signature de développement est utilisée pour les builds `release` (configuration Flutter par
défaut). Pour un usage personnel, l'APK debug suffit.

## Architecture

```
lib/
├── main.dart
└── src/
    ├── app.dart                 # thème Material 3, AppScope, écran de démarrage
    ├── data/
    │   ├── models.dart          # SongSummary, BlankView, QuizItem, stats
    │   ├── catalog.dart         # catalog.db : copie, ouverture lecture seule, requêtes
    │   ├── progress.dart        # progress.db : SRS + tentatives
    │   └── app_services.dart    # point d'accès unique + composition des sessions
    ├── logic/
    │   ├── text_normalizer.dart # accents, ligatures, ponctuation
    │   ├── answer_check.dart    # exact / presque / raté
    │   ├── masking.dart         # masque la réponse dans la strophe
    │   └── srs.dart             # paliers de révision
    └── screens/
        ├── home_screen.dart     # stats, révision, recherche, à propos
        ├── song_screen.dart     # fiche chanson + liste des trous
        └── quiz_screen.dart     # manche, correction, bilan
```

### Données

| Fichier | Rôle | Écriture |
|---|---|---|
| `assets/catalog.db` | Catalogue wiki (chansons, lignes, trous) | jamais dans l'app |
| `<support>/catalog.db` | Copie locale du catalogue | remplacée si `catalog_version` change |
| `<support>/progress.db` | `srs` + `attempt` | à chaque réponse |

La progression utilise `blank.external_key`, stable entre deux imports : mettre à jour le
catalogue ne perd pas l'historique.

### Sessions

- « Réviser » pioche d'abord les trous dont la date SRS est dépassée, puis complète avec des trous
  jamais vus (poids ≥ 10).
- Une chanson peut être révisée depuis sa fiche, trou par trou.
- Chaque réponse enregistre une tentative et met à jour le SRS (réussite : palier suivant ;
  échec : retour à 10 minutes).

## Limites connues (MVP)

- Pas encore d'indices, de mode oral, de score, de favoris, de réglages ni de reprise de session.
- La recherche est une sous-chaîne insensible aux accents, sans correction de fautes.
- La fiche chanson liste les trous avec un aperçu masqué, pas les paroles complètes.
