# Tilawa — iPhone natif, version 0.9.0

## Changements 0.9.0

Planning hebdomadaire par journée, une seule carte Réviser avec les catégories récentes/acquises, compteurs de passages terminés et séance guidée. Les acquis sont dédupliqués par mot et verset ; une validation partielle conserve le reste du programme du jour. Le menu du Moushaf propose les validations d’apprentissage et de révision sans microphone, par page(s) ou versets, avec trois évaluations.

Bilan Lecture / Mémorisation / Révisions, progression bordeaux et dorée, graphique intégré et grille interactive des 30 juz. Les objectifs personnels stockés restent conservés, mais leur section est retirée de Progrès. Le vocabulaire reste accessible depuis Progrès.

Le panneau de traduction propose le mot à mot français complet de Dr. Usama Nonnenmacher (77 432 repères, 6 236 versets), avec surlignage du groupe français lié au mot sélectionné ou récité. Les trois expressions partagées entre deux mots arabes restent une seule unité française. La traduction de verset Hamidullah demeure un mode distinct ; aucun alignement de ses mots n’est inventé.

L’œil masque les mots en conservant la disposition et les médaillons ; seuls les mots observés sans alerte sont dévoilés. L’en-tête reste visible. Les fiches de signalements et les séances de reprise conservent les dates, corrections et fausses alertes. L’enregistrement personnel est facultatif, local, limité à dix minutes par prise et inclus dans la sauvegarde ; il est désactivé par défaut. L’écoute du réciteur télécharge seulement le verset demandé depuis EveryAyah, puis le conserve sur l’iPhone.

L’éditeur Annoter sépare sélection, couleur, catégorie, note et révision manuelle. Les réglages sont regroupés en cinq catégories, avec apparence du Moushaf, palette, audio et sauvegarde. Les sons et vibrations sont autorisés pendant la capture audio, avec interrupteurs indépendants et bouton de test. Leur rendu physique et la précision acoustique sur le téléphone de l’utilisateur restent à vérifier.

Le bundle ID et le schéma SwiftData V2 restent inchangés. Les nouveaux champs du programme sont optionnels et les couleurs séparées sont sauvegardées par identifiant de note. Aucun magasin personnel n’est effacé.

## Historique 0.8.0

Onglet Progrès : périodes, graphique natif, objectifs, quiz et défis personnels persistants. Le vocabulaire reste accessible depuis cet onglet. Programme en trois catégories françaises, avec planning indicatif du jour, de la semaine et du mois, historique et révisions en retard. Les identifiants Codable des catégories restent inchangés pour préserver les sauvegardes.

Les calculs de progression réutilisent les ensembles d’acquis et l’index par page. Le formulaire conserve les choix d’acquis au retour du sélecteur ; les séances devenues obsolètes n’imposent plus de réapprendre un passage connu. L’en-tête du lecteur reste visible. Le micro démarre sur appui sans confirmation applicative, avec permission iOS ; préparation anticipée sans capture et réutilisation d’un moteur chargé. Le chargement à froid et la latence d’analyse ne sont pas supprimés. Les temps sur iPhone restent à mesurer.

## Changements 0.7.0

Accueil et résumé du programme remaniés : reprise, raccourcis, statistiques réelles, planning et cycle de révision. Les réglages restent accessibles par la roue de l’accueil ; les signets par le raccourci dédié. Les séances, le calendrier, la progression et les erreurs restent disponibles dans Programme. La barre d’onglets comporte Accueil, Coran, Programme et Vocabulaire.

La traduction s’ouvre par le petit livre ou un appui sur le texte dans un panneau compact tout en bas, avec navigation entre versets et accès direct à As-Sa’di. Le lecteur utilise la hauteur disponible et garde les lignes QPC sans déformation. Enregistrer une note ne réactive plus un surlignage retiré ni des mots précédemment gommés.

Une alerte conservée en fin de récitation guidée crée un repère rouge clair persistant. Une reprise du mot sans alerte le passe en jaune ; une deuxième le retire. Un nouveau défaut le remet en rouge. L’historique reste conservé. Un mot non observé, le silence ou un simple changement de page ne comptent pas comme une reprise correcte. « Ignorer » permet de rejeter un faux positif.

L’analyse approfondie utilise le tracker V3 complet (68 Mo), avec le contrôle de prononciation du SDK ; le modèle léger reste disponible. Le contrôle de prononciation refuse désormais de démarrer si sa ressource complémentaire n’a pas été vérifiée. Cela ne garantit pas la détection de chaque voyelle : les tests d’adaptation d’événements ne mesurent pas la précision acoustique. L’exécution interne V5 n’est pas observable par l’API Swift publique. Les modèles se téléchargent au premier usage et la voix reste locale. Le protocole d’essai sur iPhone reste nécessaire.

Application Swift / SwiftUI, iOS 17 minimum. Le dépôt contient le code et toutes les ressources embarquées, publiés sur demande explicite de l’utilisateur.

## Lecture

- 604 pages QPC V4 Tajweed, véritables polices couleur et contours COLR/CPAL, disposition fixe et médaillons originaux. Une page tient à l’écran ; le zoom conserve les lignes. Les pages 1 et 2 sont centrées comme dans le livre.
- Onglet Coran : recherche, vingt dernières positions distinctes persistantes, Sourates, Juz et hizb, Favoris. Les anciennes positions sont reprises quand elles existent.
- Un appui court montre la traduction ; un appui long ouvre la palette d’annotation. Le Tafsir natif s’ouvre au commentaire vérifié du verset. Les groupes de versets sont indiqués ; un passage non indexé reste explicitement indisponible.
- 114 sourates, 6 236 versets Tanzil conservés à l’identique pour la recherche et les extraits.
- As-Sa’di uniquement : 2 175 pages françaises et 6 236 ancres. Les autres ouvrages et leurs index ont été retirés de la base embarquée.

Les éventuelles notes personnelles relatives aux anciens ouvrages restent dans les sauvegardes personnelles ; aucun magasin utilisateur n’est supprimé. Les anciens scripts d’import multi-ouvrages sont conservés comme historique technique et ne sont pas exécutés par la compilation. `verify_offline_library.py` exige que la base publiée contienne exactement le livre 42.

Traduction complète Muhammad Hamidullah/Tanzil, 6 236 versets. Le mot à mot de Dr. Usama Nonnenmacher est embarqué depuis la source publique de son auteur CoranMot, avec attribution et confirmation publique QUL de redistribution. Voir `FRENCH-WBW-NOTICE.md`.

Les traductions françaises des tafsirs proviennent de Kutub et sont assistées par IA, donc susceptibles d’erreurs. Aucun commentaire n’est généré. Les attributions restent dans les notices et ce dépôt.

## Programme et suivi vocal

L’éditeur du programme suit quatre étapes : acquis, objectif, rythme et jours/cycle. Intensif fonctionne en pages, avec quantité personnalisable. Le micro compact reste visible dans le lecteur immersif. Le suivi guidé par défaut juge les erreurs possibles contre le passage attendu ; le mode libre reste disponible. Les verdicts de fin de prise sont conservés. Un montage du fixture officiel omettant 36:3 a été détecté par le vrai modèle (`skipped_passage@36:3:1`). Le lecteur utilise davantage la largeur disponible et un fondu entre pages. Voir `Docs/Verification-Tilawa-0.6.md` pour les preuves et limites.

Programme persistant local : Sabaq, Sabqi, Manzil, quantités calculées sur les lignes et pages réelles, journées types, calendrier, reprise de séance, masquage, indices, autoévaluation et échéances. Les exercices sur les acquis utilisent le même lecteur. Depuis 0.7.0, les alertes conservées en fin de récitation guidée créent des repères d’erreur persistants ; aucune maîtrise n’est déclarée automatiquement.

SDK officiel Tilawa 2.5.1 épinglé à `dd54b48e923428b26e937e6808cf79f616ecd205`, tracker V3 complet ou léger, téléchargement initial puis cache vérifié par taille et SHA256. Capture explicite, traitement local, télémétrie et preuves audio désactivées. Le modèle complémentaire V5 est disponible et vérifié ; son exécution n’est pas observable par l’API Swift publique. Aucun statut « V5 actif » n’est revendiqué. Voir `Docs/Audit-SDK-Tilawa.md` et `Docs/Verification-Tilawa-V5.md`.

## Compilation et vérification

Ouvrir `Moushaf.xcodeproj`, schéma Moushaf. GitHub Actions compile sous macOS, exécute XCTest avec les données, produit les captures du simulateur et un IPA **non signé** contenant les ressources. Une signature Apple est nécessaire pour installation sur iPhone.

```sh
python3 Scripts/verify_offline_library.py --require-complete
python3 Scripts/verify_corpus.py
python3 Scripts/verify_ipa.py chemin/Moushaf-unsigned.ipa
```

Le module et le projet restent nommés Moushaf ; le nom visible est Tilawa. Le bundle ID `org.moushaf.ios` est conservé. Le schéma SwiftData est versionné avec migration et sauvegarde compatible ; le programme utilise un document séparé. Pour conserver les données d’un iPhone, installer comme mise à jour avec la même équipe de signature, sans désinstaller. La migration est testée sur simulateur, pas sur les données du téléphone de l’utilisateur.

Le lecteur utilise SQLite et des contours compressés locaux. Aucun serveur ni compte n’est nécessaire pour lire. Les données personnelles restent dans le conteneur de l’iPhone et ne figurent pas dans ce dépôt. Aucune publication App Store.

## Conditions des ressources

Les polices QPC sont mises à disposition pour les applications gratuites non commerciales, avec intégration et republication permises selon la fiche QUL. Une utilisation commerciale nécessite un accord écrit. Disposition QUL : CC BY 4.0. Tanzil : CC BY 3.0 et conditions spécifiques de conservation verbatim. Amiri Quran : SIL OFL. Kutub : conditions publiques de partage, sections 7.1–7.3. Conserver les notices et attributions.

Le jeu normalisé QPC provient des aperçus publics Mushaf 19 et des fontes originales. Il ne s’agit pas d’une copie des archives SQLite/JSON officielles accessibles après connexion, ni de scans. La ressource de codes de glyphes n’a pas de licence ouverte distincte confirmée au catalogue ; aucune licence libre globale de toutes les ressources n’est revendiquée. Lire les notices incluses et les fiches des sources.


### Validation et suivi des pages (0.10.0)

La coche de la barre inférieure ouvre une validation compacte, sans microphone : apprentissage ou révision, puis quatre niveaux de maîtrise. La prochaine échéance respecte le niveau choisi et les intervalles personnalisés existants (par défaut : aujourd’hui, J+1, J+3 ou J+7 ; les révisions parfaitement maîtrisées peuvent ensuite passer à J+14 et J+30). Le passage proposé peut être modifié, sauf pour une séance planifiée dont les limites sont conservées. Les validations successives ne comptent pas deux fois les mêmes versets acquis.

Dans Progrès, les vues Calendrier et Vue pages donnent accès aux séances enregistrées et aux 604 pages. Une déclaration d’acquis n’est pas présentée comme une séance réalisée. Les couleurs reflètent la dernière évaluation des mots ; une page partiellement travaillée reste fragile. Une révision ne transforme pas automatiquement un passage inconnu en nouvel acquis.

Les corrections de Tajweed sont optionnelles et désactivées par défaut. Les alertes de base concernent les oublis, les mots remplacés et les voyelles (si leur vérification est activée). Le réglage des couleurs imprimées est indépendant. La reconnaissance reste une aide et ne garantit pas la détection de chaque faute.

Le choix supplémentaire « Madani 1405 avec couleurs de Tajweed » n’est pas activé : aucune ressource correspondant exactement à cette édition et permettant un repérage fiable mot par mot n’a encore été validée pour ce projet. Le lecteur QPC V4 existant reste utilisé ; aucune image sans coordonnées fiables n’a été substituée.
