# Import reproductible

## Dépendances et corpus initial

Python 3.12 a été utilisé. L’application n’a aucune dépendance Python au runtime.

```sh
python3 -m venv .venv
source .venv/bin/activate
pip install -r Scripts/requirements.txt
```

`Scripts/import_resources.py` reconstruit la base depuis les fichiers `page1.html`, `page2.html`, `page520.html`, `page523.html`, `page604.html` et `p1.ttf`, etc. Les pages HTML sont les aperçus officiels **Mushaf 19**, et non du texte issu des maquettes. Les TTF proviennent des liens publics de la fiche officielle QUL.

```sh
python3 Scripts/import_resources.py --input /chemin/cache-QUL
python3 Scripts/verify_corpus.py
```

Le cache de téléchargement utilisé pendant le développement n’est pas livré avec les captures de référence. Les SHA-256 de chaque page source et chaque TTF sont dans `Moushaf/Resources/Corpus/manifest.json`.

Un second SHA-256 porte sur les lignes et mots normalisés, sans les jetons variables du HTML. Les polices et ces empreintes sémantiques sont comparées au manifeste livré ; une différence exige une revue puis l’option explicite `--accept-source-update`. Les empreintes complètes du HTML restent des reçus de provenance, pas des verrous sur les jetons de session du site.

Pour télécharger les fichiers manquants, **après confirmation de vos droits sur les données et des conditions non commerciales des fontes** :

```sh
python3 Scripts/import_resources.py --input /chemin/cache-QUL \
  --download --rights-confirmed
```

`--pages all` demande les 604 pages (volumétrie importante, import non exécuté ici). Le téléchargement n’utilise que les URLs publiques présentées par QUL, quatre requêtes simultanées maximum ; ni session, ni clé privée. Les ressources restreintes restent accessibles uniquement via leur procédure officielle. Le drapeau explicite est une attestation locale de droits, pas une façon de les obtenir.

Les signes de fin sont distingués par les classes `char-end` des données, pas par l’apparence de leur glyphe. `data-word-id` de l’aperçu est conservé comme identifiant de source opaque : **il ne sert pas au tri canonique ni à une jointure supposée avec une autre base**. Le tri est ligne/sourate/verset/position. Les identifiants stables de sélection sont `sourate:verset:position`.

Les tables `COLR` version 0 et `CPAL` de chaque TTF sont inspectées ; les contours quadratiques sont convertis sans rasterisation en commandes cubiques Core Graphics. Les composantes de glyphes sont développées par FontTools. Les couleurs de la palette CPAL 0 sont conservées. Les glyphes d’arrêt à avance nulle sont dessinés en ordre visuel RTL, contrôlé séparément avec HarfBuzz sur les cinq pages. Les prochaines versions de fontes demandent de refaire ce contrôle ; l’import refuse une autre version COLR.

La base est créée dans un fichier de staging et remplace l’ancienne après contrôle d’intégrité ; les fichiers vectoriels et TTF sont écrits avant ce commit. Conserver une copie du dossier de ressources avant un nouvel import. Le script ne prétend pas transformer un changement de format en résultat valide.

## Archives officielles SQLite

Les téléchargements de la disposition 1441H et des glyphes V4 redirigeaient vers la connexion QUL dans cette session. Connectez-vous sur le site et obtenez les archives par leur procédure officielle, en respectant leurs conditions. Décompresser localement sans changer les originaux. Les noms et empreintes MD5 annoncés sur le catalogue sont conservés dans `SourceReceipts` ; ils ne signifient pas que les archives ont été téléchargées ou testées.

L’importeur sait joindre `pages.first_word_id...last_word_id` au `words.id` du **jeu correspondant**. Il inspecte le schéma, refuse les colonnes manquantes et demande l’adaptation explicite des noms de colonnes :

```sh
python3 Scripts/import_resources.py --input /chemin/cache-import \
  --layout-db /chemin/qpc-v4-tajweed-15-lines.db \
  --script-db /chemin/qpc-v4.db \
  --location-column location --glyph-column text --kind-column char_type_name \
  --download --rights-confirmed
```

Cette voie SQLite est codée mais **non vérifiée contre les archives réelles**. Les trois noms de colonnes doivent correspondre à un schéma inspecté (`PRAGMA table_info(words)`). S’il n’y a pas de champ fiable de type `word`/`end`, fournir d’abord un adaptateur fondé sur les métadonnées officielles. Ne pas deviner quels codes sont des médaillons. Le code refuse les types inconnus plutôt que d’éliminer silencieusement des signes. La disposition et les glyphes doivent être de la même version. Les empreintes des fichiers SQLite sont enregistrées.

## Enrichissement Unicode et français

Le format intermédiaire explicite est :

```json
{
  "source": "URL exacte du jeu de données et version",
  "license": "Licence ou autorisation de redistribution vérifiée",
  "words": {
    "50:36:1": { "unicode": "TEXTE AUTORISÉ À FOURNIR", "french": "SENS AUTORISÉ À FOURNIR" }
  }
}
```

Cet exemple n’est pas un texte coranique et ne doit pas être importé tel quel. Utiliser `--enrichment /chemin/enrichment.json --rights-confirmed`. Aucun texte ni français n’est inventé par le script. Les champs absents restent `NULL`. L’import refuse les codes de présentation QPC et privés dans le champ Unicode pour éviter la copie de glyphes comme texte. Vérifier l’alignement par identifiant stable, jamais par simple rang dans une phrase française.

Une traduction fluide de verset et ses groupes alignés nécessitent un modèle supplémentaire ; l’interface reste explicitement au sens mot à mot. La ressource française QUL examinée n’affichait pas de licence précise dans son reçu : elle n’a pas été intégrée.

## Audio local

Créer un dossier contenant `manifest.json` et un fichier par verset. Ce manifeste est un **format local de l’application**, pas une API supposée :

```json
[
  {
    "id": "husary-50-36-version-a-verifier",
    "reciter": "Mahmoud Khalil Al-Husary",
    "chapter": 50,
    "verse": 36,
    "page": 520,
    "filename": "050036.mp3",
    "source": "URL exacte de l’enregistrement réellement obtenu",
    "license": "Licence ou autorisation réellement confirmée"
  }
]
```

Les valeurs de provenance ci-dessus sont des indications à remplacer, pas une attestation de droits. Importer le dossier dans l’onglet Audio via Fichiers. Les chemins relatifs imbriqués et liens symboliques sont refusés ; le manifeste est écrit après les médias. L’import lit les fichiers localement, sans téléchargement arbitraire depuis le manifeste. Pour de très grandes sourates, importer par lots : la copie reste synchrone dans ce prototype et doit passer à un service d’import en tâche de fond avant généralisation.

Les pistes sont parcourues dans l’ordre du manifeste ; n’y inclure que la séquence voulue. Une piste doit correspondre exactement à son verset. Le code ne fabrique pas les repères mot à mot. Aucun fichier audio n’est livré sans autorisation vérifiée.
