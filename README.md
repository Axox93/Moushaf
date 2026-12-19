# Moushaf — iPhone natif, version 0.3.0

Application Swift / SwiftUI, iOS 17 minimum. Le dépôt contient le code et toutes les ressources embarquées, publiés sur demande explicite de l’utilisateur.

## Lecture

- 604 pages QPC V4 Tajweed, véritables polices couleur et contours COLR/CPAL, disposition fixe et médaillons originaux. Une page tient à l’écran ; le zoom conserve les lignes. Les pages 1 et 2 sont centrées comme dans le livre.
- Onglet Coran : recherche, trois dernières positions de lecture persistantes, Sourates, Juz et hizb, Favoris. Les anciennes positions Unicode sont reprises quand elles existent.
- Un appui sur le texte ouvre les actions du verset. Le choix du tafsir mène au commentaire indexé de ce verset, et non à la préface. Les commentaires communs à plusieurs versets sont indiqués comme tels.
- 114 sourates, 6 236 versets Tanzil conservés à l’identique pour la recherche et les extraits.
- As-Sa’di : 2 175 pages françaises. Al-Qurtubi : 7 453 pages traitées, 7 428 françaises, 25 absences explicites. Index : 6 236 versets par ouvrage.

Les traductions françaises proviennent de Kutub et sont assistées par IA, donc susceptibles d’erreurs. L’index exploite les en-têtes et les tables des matières publiés, complétés par des contrôles de citations et un repère vérifié manuellement. Aucun commentaire n’est généré. Hifdh reste réservé à la version 2.

## Compilation et vérification

Ouvrir `Moushaf.xcodeproj`, schéma Moushaf. GitHub Actions compile sous macOS, exécute XCTest avec les données, produit les captures du simulateur et un IPA **non signé** contenant les ressources. Une signature Apple est nécessaire pour installation sur iPhone.

```sh
python3 Scripts/verify_offline_library.py --require-complete
python3 Scripts/verify_corpus.py
python3 Scripts/verify_ipa.py chemin/Moushaf-unsigned.ipa
```

Le lecteur utilise SQLite et des contours compressés locaux. Aucun serveur ni compte n’est nécessaire pour lire. Les données personnelles restent dans le conteneur de l’iPhone et ne figurent pas dans ce dépôt.

## Conditions des ressources

Les polices QPC sont mises à disposition pour les applications gratuites non commerciales, avec intégration et republication permises selon la fiche QUL. Une utilisation commerciale nécessite un accord écrit. Disposition QUL : CC BY 4.0. Tanzil : CC BY 3.0 et conditions spécifiques de conservation verbatim. Amiri Quran : SIL OFL. Kutub : conditions publiques de partage, sections 7.1–7.3. Conserver les notices et attributions.

Le jeu normalisé QPC provient des aperçus publics Mushaf 19 et des fontes originales. Il ne s’agit pas d’une copie des archives SQLite/JSON officielles accessibles après connexion, ni de scans. La ressource de codes de glyphes n’a pas de licence ouverte distincte confirmée au catalogue ; aucune licence libre globale de toutes les ressources n’est revendiquée. Lire les notices incluses et les fiches des sources.
