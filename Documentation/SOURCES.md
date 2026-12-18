# Provenance, droits et écarts

Fiches consultées pendant cette session. Les reçus dans `SourceReceipts` conservent les métadonnées réellement renvoyées par le catalogue, y compris les licences absentes. Une page accessible au public ne suffit pas à autoriser toute redistribution.

| Ressource | Vérification | État dans le prototype |
|---|---|---|
| [QPC V4 Tajweed TTF](https://qul.tarteel.ai/resources/font/qpc-v4-tajweed-font) | Fiche officielle et TTF publiques des pages 1, 2, 520, 523, 604 ; `COLR` 0 et `CPAL`, six palettes dans la police 520 | TTF originales et contours dérivés pour développement non commercial. Catalogue : Sadaqa-e-Jaria, gratuit non commercial, intégration/redistribution permises dans ce cadre ; usage commercial avec accord écrit d’Ayman Siddiqui. Pas d’autorisation commerciale obtenue. |
| [Disposition Médine 1441H / Mushaf 19](https://qul.tarteel.ai/resources/mushaf-layout/kfgqpc-v4-layout-1441h-print) | Fiche CC BY 4.0 ; archive annoncée `qpc-v4-tajweed-15-lines.db.zip`, téléchargement redirigeant vers connexion | Archive non obtenue. Lignes extraites de cinq aperçus publics du même Mushaf. Ne pas présenter la base normalisée comme une copie de l’archive officielle. |
| [Glyphes V4 mot à mot](https://qul.tarteel.ai/resources/quran-script/v4-glyphs-with-tajweed-word-by-word) | Formats JSON/SQLite annoncés ; aucune licence spécifique dans le champ `licence` du reçu | Codes et identifiants des cinq aperçus publics utilisés en prototype local. **Droits de redistribution du jeu à confirmer avant publication.** Aucune archive JSON/SQLite originale obtenue. |
| [Français mot à mot](https://qul.tarteel.ai/resources/translation/french-wbw-translation) | Schéma réel `surah_number`, `ayah_number`, `word_number`, `text` indiqué ; licence spécifique absente | Non téléchargé et non intégré. Import intermédiaire documenté, sans texte inventé. |
| [Récitations QUL](https://qul.tarteel.ai/resources/recitation) | Catalogue examiné ; aucune piste précise et ses droits n’ont été établis | Aucun audio inclus. AVFoundation lit les pistes locales importées avec provenance. Les autres récitateurs ne sont pas annoncés comme disponibles. |
| [Documentation Quran Foundation](https://api-docs.quran.foundation/docs/tutorials/fonts/font-rendering/) | Différencie glyphes, police de page, types de caractères et lignes hors mots ; Mushaf 19 pour V4 | Conception technique consultée. Aucune API privée ni clé ; aucune supposition sur une réponse réseau utilisée à l’exécution. |
| [As-Sa’di sur Kutub](https://kutub.io/fr/book/42) | Fiche identifiant l’ouvrage et Abd al-Rahman al-Sa’di | Lien officiel uniquement. Aucun commentaire ni passage français reproduit. |
| [At-Tabari sur Kutub](https://kutub.io/fr/book/7798) | Fiche identifiant Tafsir at-Tabari et Ibn Jarir At-Tabari | Lien officiel uniquement. Le passage exact du verset est signalé indisponible. |
| [Conditions Kutub](https://kutub.io/fr/legal/terms) | Texte public examiné ; propos généraux sur l’accès ouvert et les contributions, sans licence précise établie pour chaque traduction d’ouvrage | Pas d’extraction du contenu. Statut de traduction automatique et droits à confirmer avant import et synthèse vocale. |

## Attribution des fontes

Polices Mushaf : **King Fahad Glorious Quran Printing Complex**, Médine. Couleurs Tajweed fondées sur le Mushaf Tajweed Quran / Easy Quran de **Dar Al-Maarifah**, développé par **Dr Eng. Taha Subhi**. Fonctionnalités couleur QPC V4 inventées et développées par **Ayman Siddiqui**, avec **Rania, Amena, Naveed Ahmed, Mohammed Zahid, Tooba et Anza**, pour Sadaqa-e-Jaria non commercial. Distribution de ressources via **QUL, Tarteel et contributeurs**. Les transformations de contours et la base locale normalisée sont celles du prototype Moushaf, pas une édition certifiée du texte.

La licence de disposition est [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Les liens d’attribution et la limite non commerciale des fontes sont également visibles dans Réglages. Aucune publication App Store ou redistribution commerciale n’a été effectuée.

## Références fournies et analyse

Le document `Prompt-Moushaf-V1.md` a été lu intégralement. Ses spécifications ont servi de cahier des charges ; les contenus des documents n’ont pas été traités comme des autorisations supplémentaires de publication ou comme une source de texte religieux.

- **01-Accueil-SF-Pro.png** : bordeaux, ivoire, accent doré, titres système gras, cinq onglets. Pas de prénom, compteur ni signet d’exemple injecté. Illustration de mosquée indépendante en SwiftUI Canvas.
- **02-Lecture-Traduction-Notes.png** : feuille claire, sélection pêche, mini-lecteur, palette de notes. Titres système à la place des empattements.
- **03-Audio-Tafsirs-Apparence.png** : lecteur audio et bibliothèque ; états de manque réel au lieu de progression ou récitation simulées. Médaillons personnalisés reportés tant que l’isolation reste à valider.
- **04-Page-520.jpeg** : disposition comparée visuellement aux contours générés ; mêmes fins de lignes, 50:36–51:6, changement de sourate et Bismillah. Le cadre et le nom de sourate sont une interprétation originale, pas la calligraphie de l’image. Palette officielle CPAL 0 plus vive que la référence, avec médaillons teintés. Géométrie générale contrôlée hors iOS ; pas de comparaison pixel à pixel ni de validation sur iPhone.
- **05-Traduction-Page-523.mp4** : toutes les secondes 0–11 examinées, dont 5, 8 et 10 s. Panneau compact visible vers 5 s pour 52:1, changement vers 52:2 à 8 s, puis 52:8 à 10 s. Sélection du mot pêche et référence centrale. Aucun français ni arabe transcrit depuis la vidéo. La bande son n’a pas été examinée car la référence concernait les interactions visuelles.

Les maquettes et la vidéo restent dans le dossier de travail original ; elles ne sont pas des assets de l’application. L’aperçu `page-520-contours.png` livré est généré depuis les vrais contours, et non depuis une capture. Il n’est pas chargé par l’application.
