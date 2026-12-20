# Tilawa 0.6 — programme, lecture et erreurs

Le programme dispose d’un éditeur en quatre étapes : acquis par sourate ou verset, objectif, rythme et jours/cycle de révision. Intensif utilise les pages réelles, avec une quantité personnalisable. Les acquisitions déclarées sont distinctes d’une leçon terminée aujourd’hui ; elles n’inventent aucun temps de travail. Les anciens résultats et identifiants restent conservés. Une révision terminée ne masque plus les autres révisions dues le même jour.

Le lecteur démarre par défaut une récitation guidée depuis le verset affiché/sélectionné, afin que le SDK dispose d’un passage attendu pour ses verdicts d’omission et de substitution. Le mode libre reste disponible dans les options du micro. Les erreurs stabilisées sont affichées comme possibles, avec repère du verset et surlignage du mot si sa correspondance canonique est vérifiée. Elles nécessitent une confirmation avant leur ajout aux erreurs personnelles.

Les verdicts rendus par `session.end()` et `session.mistakes()` sont récupérés à l’arrêt. Les auto-corrections retirent les alertes concernées. Les bornes de mots des passages partiels filtrent les verdicts hors sélection. Une fin de sourate reconnue peut poursuivre vers la suivante ; un arrêt, une pause ou un départ annule les continuations tardives. Les essais physiques d’interruption et de microphone restent nécessaires.

Le bouton micro de 52 points reste visible lorsque les autres commandes sont masquées. Il ne signifie pas que le micro enregistre en permanence : le démarrage reste explicite, avec permission iOS et traitement local sans enregistrement de preuves. Le contenu QPC occupe davantage la largeur disponible, sans étirement horizontal, avec ses 15 lignes conservées. Les changements de page utilisent un fondu de 280 ms et respectent Réduire les animations ; la page précédente reste visible pendant le chargement de la suivante.

## Preuve acoustique

La première validation du commit `279cd21` a passé 44 tests, dont un nouveau test acoustique réel : https://github.com/Axox93/Moushaf/actions/runs/50619297685.

Le test retire 9,55–15,60 s du fixture officiel autorisé Yasin 36:1–5, autour du verset 36:3. Il s’agit d’un montage volontaire, pas d’une erreur humaine enregistrée. Le modèle officiel V3 Lite a rendu **`skipped_passage@36:3:1`**, avec trois événements checker. Le parcours Intensif en pages et le bouton micro en mode immersif ont aussi passé leurs tests d’interface.

Les derniers correctifs ont une validation native séparée. Les tests de routage de `wrong_word`, `omitted_word` et `skipped_passage` utilisent aussi les vrais types d’événements du SDK avec des données synthétiques ; ces tests ne mesurent pas la précision acoustique. La capture par microphone sur l’iPhone de l’utilisateur, les accents, les substitutions réelles et les bruits restent à valider. Aucun taux de détection universel n’est annoncé.

Le SDK reste épinglé à la même révision officielle 2.5.1. La politique de prononciation reste transmise ; l’exécution interne du complément V5 demeure non observable via son API Swift publique. Les réserves de ressources et de licences de la version 0.5 restent applicables. Bundle ID inchangé : `org.moushaf.ios` ; iOS 17 ; aucune publication App Store.
