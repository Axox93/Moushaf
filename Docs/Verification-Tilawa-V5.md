# Vérification Tilawa V5

## État des preuves

| Élément | État actuel | Preuve / limite |
| --- | --- | --- |
| Révision Swift | Auditée, épinglée | SDK 2.5.1, dd54b48e923428b26e937e6808cf79f616ecd205 |
| Suivi V3 Lite | Intégré, tests natifs en cours | Session libre et guidée, événements locked seulement ; aucun avancement chronométré |
| Mode prononciation | Politique intégrée | SessionPolicy(confirm: .nextWord, pronunciation: .all) dans les deux parcours si choisi |
| Vérificateur V5 | Chemin statique audité ; exécution non démontrée | Le SDK charge son modèle complémentaire et appelle verifyWord ; API Swift sans compteur public, échec complémentaire silencieux |
| Micro iPhone physique | Non testé | Aucun iPhone connecté à cet environnement Windows |
| Mesures acoustiques / énergie | Non mesurées | Aucun résultat inventé à partir de la compilation ou du simulateur |

V3 désigne le tracker ; V5 désigne le vérificateur de mots, pas une famille de tracker ni une version Swift majeure. Le produit Swift reste Tilawa dans une app dont le module technique reste Moushaf.

## Correspondance canonique

L’import reproductible `Scripts/build_voice_word_map.py --reference <ref-v3.json>` vérifie le SHA256 officiel, les mots de la référence et les tokens du texte Tanzil non modifié, puis les positions canoniques QUL et leur nombre. Aucune correspondance approximative. 76 687 positions vérifiées ; 113 versets dont le découpage diffère restent au niveau du verset. Les médaillons sont exclus. Un signal sans correspondance ne provoque pas un faux curseur mot.

## Protocole reproductible sur iPhone

1. Installer comme mise à jour avec le même bundle ID et la même équipe de signature. Exporter une sauvegarde avant l’essai. Ne pas désinstaller l’app. Vérifier les notes, signets, positions, réglages et fichiers audio après mise à jour.
2. Refuser d’abord le micro ; vérifier Continuer sans micro et Ouvrir les réglages. Puis l’autoriser par un appui explicite. Contrôler le niveau réellement mesuré et l’indicateur de capture iOS.
3. Télécharger les modèles en Wi-Fi, quitter puis activer le mode avion et redémarrer. Si le cache a été supprimé par iOS, vérifier l’erreur et le réessai, sans bloquer la lecture.
4. Sur les mêmes extraits autorisés, tester prononciation désactivée puis activée, en libre et dans Programme → Réciter. Préparer une lecture correcte, une erreur annotée, un oubli, une autocorrection, un silence et du bruit. Ne pas exiger d’alerte sur chaque extrait.
5. Tester Al-Fatiha ; milieu de 2:6 ; pages 2→3 ; Qaf→Adh-Dhariyat page 520 ; At-Tur 52:1, 52:2 et 52:8 page 523 ; page 604. Vérifier répétitions, retours, ambiguïtés et stabilisation avant saut éloigné.
6. Zoomer, déplacer et feuilleter manuellement. Vérifier Recentrer, curseur dans le même repère, et retour du Tafsir sans perte du zoom.
7. Pendant une capture, lancer Réécouter : le micro doit s’arrêter avant le récitateur. Tester appel, changement d’écouteurs, arrière-plan et fermeture. Aucun redémarrage du micro sans action explicite après interruption.
8. En récitation masquée, révéler un mot : un indice unique, distinct d’une erreur. Une alerte résolue doit disparaître ; une alerte ignorée ne doit pas créer d’erreur. Confirmer explicitement une difficulté avant son ajout à Mes erreurs.
9. Pour V5, obtenir un compteur officiel ou une révision publique fournissant les appels d’inférence. Un fichier présent, une politique .all ou un événement checker ne prouve pas l’exécution du vérificateur. Conserver le statut non démontré tant que cette preuve manque.

## Tableau de mesures à compléter sur appareil

Documenter iPhone, iOS, révision, hash des modèles, profil Hafs, passage et autorisation des extraits. Pour chaque parcours et politique : délai de localisation, retard médian/p95, mots correctement localisés, pertes, alertes justifiées/injustifiées, mémoire, énergie et échauffement. Toutes ces valeurs sont actuellement non mesurées. Aucune voix personnelle ne doit servir de corpus sans accord explicite.

## Dépendances externes

- Français mot par mot QUL : compte gratuit requis, licence indiquée « Not yet confirmed » lors de la consultation. Pas d’alignement français inventé. Traduction complète Muhammad Hamidullah/Tanzil disponible pour usage non commercial.
- Quran Lab : SDK officiel consulté ; clé liée au bundle et conditions NPL/transmissions techniques à valider avant activation. Non lié à la compilation standard ; aucune clé dans Git.
- Natlu : référence de conception uniquement ; aucun adaptateur natif fonctionnel revendiqué.
- Autres tafsirs français : seuls As-Sa’di et Al-Qurtubi actuellement intégrés sont proposés. Les ouvrages non importés ne deviennent pas disponibles sur la foi d’une maquette.

## Sources et attribution hors interface de lecture

Les textes des tafsirs existants proviennent de Kutub : https://kutub.io/fr/book/42 et https://kutub.io/fr/book/20855. Traductions assistées par IA. Conditions https://kutub.io/fr/legal/terms, sections 7 et 8 : usage et partage libres, intégrité des œuvres et citation de la source lorsque approprié. Attribution conservée dans ces documents et les notices de ressources, sans lien ni marque du fournisseur dans le lecteur. Aucune page de référence graphique n’est embarquée.
