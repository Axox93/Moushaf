# Ibn Kathir en français : édition locale

La version 0.15 ajoute un lecteur par verset et l’importation d’un fichier JSON fourni par l’utilisateur. Aucun texte français d’Ibn Kathir n’est inclus dans le binaire : les sources examinées ne fournissent pas encore de droits d’embarquement confirmés. As-Sa’di reste disponible hors connexion.

Sources examinées le 27 décembre 2026 :

- [GTAF : annonce du tafsir français](https://gtaf.org/blog/french-word-by-word-quran-translation/). Présence dans leur application confirmée ; export français et autorisation d’embarquement non trouvés dans leur dépôt public.
- [Tafsir en français](https://tafsir-french.org/). Présentation par verset ; édition/traducteur et licence de redistribution à confirmer. Les requêtes automatisées ont été refusées ; aucun contournement ni téléchargement massif n’a été réalisé.

## Format accepté

UTF-8, au maximum 32 Mo. Le texte doit provenir d’une édition française dont vous disposez légalement. Les métadonnées sont affichées telles que fournies ; l’application ne certifie pas l’édition.

```json
{
  "version": 1,
  "title": "Titre de votre édition française",
  "author": "Ibn Kathir",
  "language": "fr",
  "source": "Édition, traducteur et provenance",
  "license": "Conditions de votre édition",
  "verses": [
    {"surah": 1, "ayah": 1, "text": ""}
  ]
}
```

L’exemple est volontairement vide et sera refusé à l’importation. Il ne contient aucun commentaire inventé.

`toAyah` est facultatif pour un commentaire commun à plusieurs versets de la même sourate. Par exemple, `ayah: 1, toAyah: 3` couvre les versets 1 à 3. Les références doivent être valides et les groupes ne doivent pas se chevaucher. Un commentaire manquant est indiqué comme absent et n’est pas remplacé par celui d’un autre verset.

Dans Tilawa : ouvrir **Tafsirs**, puis **Ibn Kathir · importer ou lire**, ou choisir Ibn Kathir dans le menu du lecteur de Tafsir. Le contenu reste sur l’appareil, sans envoi à un serveur. Il est inclus dans la sauvegarde personnelle et restauré uniquement si aucune édition locale n’existe déjà. Remplacer une édition exige une confirmation dans l’app ; les notes et les résultats d’apprentissage sont conservés.
