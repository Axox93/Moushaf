# Résultats de validation

## Effectivement exécuté sous Windows

| Contrôle | Résultat |
|---|---|
| `Scripts/verify_corpus.py` | **9 tests passés** : intégrité SQLite, lignes et types des 5 pages, limites 520, présence 52:1/2/8, identifiants et marqueurs, couverture vectorielle, SHA-256 des TTF, absence de texte non importé, références du projet et plist |
| `Scripts/check_swift_syntax.py` | **14 fichiers Swift, aucune erreur de grammaire** avec tree-sitter Swift. Ce contrôle ne résout pas les types, macros SwiftData ni API Apple. |
| `Scripts/verify_shaping.py` | **417 éléments vérifiés** par HarfBuzz : ordre RTL, identité des glyphes, avances et absence de décalages supplémentaires. Huit mots à deux glyphes, dont un glyphe d’arrêt d’avance nulle. Aucune exception sur le corpus fourni. |
| Réimport du cache | Reconstruction dans un deuxième dossier, mêmes tables de corpus et ressources ; pas de texte inventé. |
| Adaptateur SQLite sur fixture synthétique | Jointure disposition/glyphes testée avec un schéma contrôlé : les cinq empreintes sémantiques et 417 éléments correspondent au corpus. Cela ne valide pas les schémas des archives QUL non obtenues. |
| Aperçu vectoriel | SVG et PNG de page 520 générés et examinés visuellement. Correction de la taille basée sur l’encre réelle, conservation des fins de lignes. Différences de palette et de bandeau documentées dans SOURCES.md. |
| Environnement | Windows, Python 3.12.16 ; Xcode, `xcodebuild`, Swift et simulateur iOS absents. |

Dépendances optionnelles des contrôles avancés :

```sh
pip install tree-sitter==0.27.0 tree-sitter-swift==0.7.4 uharfbuzz==0.57.0 resvg-py==0.5.0
python3 Scripts/verify_corpus.py
python3 Scripts/check_swift_syntax.py
python3 Scripts/verify_shaping.py
python3 Scripts/render_preview.py 520
```

Les contrôles de corpus n’ont besoin que de la bibliothèque standard Python. Le générateur d’aperçu utilise FontTools et facultativement resvg-py. L’aperçu n’est pas une preuve d’exécution du code Swift.

## Tests XCTest écrits, non exécutés

Neuf tests dans `MoushafTests/MoushafTests.swift` :

1. Limites 50:36–51:6 et lignes spéciales 520.
2. Pages de contrôle, huit lignes pour les deux premières, quinze pour les suivantes.
3. Refus d’une page hors domaine.
4. Présence des versets 52:1, 52:2, 52:8.
5. Chargement de la vraie police, génération des zones et conservation d’identité après transformation/inversion du zoom.
6. Contours et avances non négatives pour chaque glyphe ; avance totale positive par mot.
7. Aller-retour et idempotence d’import des annotations et signets dans deux conteneurs SwiftData indépendants.
8. Rejet d’un export de version inconnue sans mutation.
9. Validation des chemins de fichiers audio.

**Aucune compilation iOS, aucun test XCTest et aucune exécution sur simulateur/iPhone ne sont déclarés réussis.** Le projet peut encore comporter des erreurs de typage ou d’intégration Apple que l’analyse de grammaire ne détecte pas. Exécuter ⌘U et corriger les diagnostics Xcode avant une diffusion.

## Recette à exécuter sur Mac et iPhone

- Compiler le schéma partagé ; exécuter les neuf XCTest, vérifier les ressources `Corpus` dans le bundle de l’app hébergeant les tests.
- Vérifier les cinq pages sur plusieurs tailles d’iPhone, les signes d’arrêt et la Bismillah, surtout après pincement/déplacement. Vérifier les gestes RTL et le double appui dans le vide ; le contrôle de transformation mathématique ne remplace pas un test tactile.
- Comparer les modes Core Text et vectoriel. La présence de COLR/CPAL ne prouve pas à elle seule la conservation des couleurs par Core Text iOS.
- Créer notes et collections, tuer puis relancer l’app, vérifier reprise du mot/page, export/import, absence de doublons et mode sans annotations.
- Tester mode avion après installation : les cinq pages intégrées doivent rester disponibles ; les fiches Kutub doivent dépendre du réseau.
- Importer un audio réellement autorisé, puis tester vitesse, pause, répétitions, silence, fin de piste, changement de piste, interruption téléphonique, arrière-plan et écran verrouillé. Aucun de ces parcours audio n’a été exécuté ici.
- Vérifier VoiceOver, Dynamic Type et contraste réel des sept surlignages et des thèmes. Pas de validation d’une palette Tajweed sombre pour l’instant.
- Mesurer défilement, temps de dessin, consommation mémoire et imports volumineux avant d’étendre le corpus ; le cache de fontes et de vecteurs est limité à cinq pages, mais les zones et contours de la page courante doivent être profilés sur appareil.
