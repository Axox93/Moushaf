# Lecture en pages — version 0.3.0

## Données et rendu

Les 604 pages utilisent les véritables fontes QPC V4 Tajweed et la disposition Mushaf 19 / 1441H. Les contours et couleurs sont extraits des tables COLR 0 / CPAL des fichiers TTF originaux ; ils sont conservés dans du JSON compressé avec une longueur UInt32 little-endian. Le rendu Core Graphics conserve les lignes et médaillons. Les polices et contours sont chargés à la demande dans un cache borné.

Les deux premières pages occupent un bloc centré. Toutes les pages tiennent dans la zone de lecture à l’échelle initiale, sans liste de versets ni défilement vertical. Zoom et sélection ne recomposent pas le texte. Les cadres décoratifs et le titre arabe sont dessinés par l’application ; aucun scan ni capture de référence n’est utilisé comme page.

Sources : [fontes QPC V4](https://qul.tarteel.ai/resources/font/qpc-v4-tajweed-font?tab=licence), [disposition QUL](https://qul.tarteel.ai/resources/mushaf-layout/kfgqpc-v4-layout-1441h-print?tab=licence), aperçus publics `https://qul.tarteel.ai/mushaf_layouts/19?page_number=N`. Les archives protégées SQLite/JSON ne sont pas obtenues ni contournées. Les conditions des fontes autorisent les applications gratuites non commerciales, leur intégration et leur republication ; un usage commercial requiert un accord écrit. La disposition est CC BY 4.0. Le catalogue ne fournit pas de licence ouverte distincte confirmée pour le jeu de codes de glyphes ; aucune licence libre globale de ces ressources n’est revendiquée. Les attributions et limites figurent dans les notices et Réglages.

Le texte Tanzil original, ses notices et ses métadonnées sont conservés. Les 6 236 versets sont comparés à l’identique. La pagination QPC peut différer des anciens repères Tanzil : la navigation utilise donc les 604 débuts de page QPC réels. Les noms français des sourates proviennent des métadonnées publiques `https://api.quran.com/api/v4/chapters?language=fr`, avec les nombres de versets vérifiés contre Tanzil. Ces noms de navigation ne sont pas une traduction française du Coran.

Le contrôle HarfBuzz des 604 fontes identifie 56 groupes dont les avances contextuelles diffèrent du hmtx brut, notamment les marques de hizb. `word-positions.json` conserve ces avances ; dessin et zones de sélection les utilisent ensemble. Un glyphe non vide d’avance nulle de la police 475 est conservé tel quel, sans ajouter artificiellement une largeur.

## Reprise et navigation

L’onglet Coran comprend recherche, trois positions de reprise, Sourates, Juz et hizb, Favoris. Une session met à jour sa position ; trois sessions ou endroits distincts sont conservés, sans doublons de position. La page mémorisée reste la destination de reprise. Les anciennes positions Unicode sont reprises si disponibles ; aucun exemple de lecture n’est injecté.

L’historique est local dans UserDefaults ; les signets restent dans SwiftData. Les sauvegardes SwiftData antérieures ne comprennent pas encore cet historique de reprise ni les favoris des tafsirs. Hifdh reste réservé à la version 2.

## Tafsir du verset

Les ouvrages sont As-Sa’di (2 175 pages françaises) et Al-Qurtubi (7 453 pages traitées, 7 428 françaises, 25 absences signalées). Ils proviennent du lecteur public Kutub, avec ses conditions de partage, sections 7.1–7.3. Les traductions sont assistées par IA et susceptibles d’erreurs.

L’index contient 6 236 entrées par ouvrage. Il s’appuie sur les références de sourate et verset des tables des matières et en-têtes originaux. Les citations arabes sont recoupées avec Tanzil en normalisant uniquement la comparaison orthographique, jamais le texte stocké ou affiché. Les sections partagées sont délimitées par les en-têtes numérotés de la table des matières et identifiées dans l’interface. Les recouvrements d’en-têtes privilégient le groupe le plus précis, puis sa première page. Un repère de 6:86 chez Al-Qurtubi est contrôlé explicitement par la citation unique d’Al-Yasaʿ dans le passage d’origine.

Le verset choisi remplace la position de reprise de l’ouvrage comme destination initiale. Un repère français publié, lorsqu’il existe, permet de défiler jusqu’au paragraphe correspondant. Une absence d’index ou de français est signalée au lieu d’ouvrir silencieusement la préface. Le code ne produit ni commentaire ni traduction de remplacement.

## Contrôles

`verify_offline_library.py --require-complete` contrôle versets, textes français, notes, index, pages ciblées et empreintes. `verify_corpus.py` contrôle les 604 pages, les 6 236 fins de verset, les glyphes, contours, fontes, dispositions et références Xcode. `verify_ipa.py` répète les contrôles sur les ressources extraites de l’IPA réellement livré. XCTest couvre notamment sauvegardes, historique persistant, migration, géométrie, sélection et résolution du tafsir. La CI avec les données produit des captures réelles de Fatiha, de la page 520, de la bibliothèque et des commentaires de 50:36.

L’IPA est non signé. Une signature Apple est nécessaire pour installation ; les tests sur simulateur ne constituent pas une validation sur iPhone physique.
