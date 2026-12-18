# Moushaf — iPhone natif

Prototype Swift / SwiftUI iOS 17+, architecture et moteur de lecture Core Text / Core Graphics, annotations SwiftData, signets et audio local AVFoundation.

## Compilation GitHub Actions

Le workflow **iOS build and tests** compile sur macOS, exécute les tests XCTest sur un simulateur iPhone et construit une application iPhone non signée. Les rapports `.xcresult`, journaux, application simulateur et `.ipa` non signé sont joints à la compilation. L’IPA nécessite votre propre signature Apple avant installation ; ce n’est pas une distribution TestFlight ou App Store.

## Ressources absentes du dépôt public

Le corpus, les fichiers QPC et leurs contours, les images de contrôle, les traductions, récitations et documents originaux fournis par l’utilisateur ne sont pas publiés. Leurs conditions de redistribution doivent être confirmées. La CI publique n’en télécharge aucun. L’application compilée affiche donc explicitement l’état « corpus absent » dans le lecteur.

Cinq tests corpus/rendu sont **ignorés explicitement** quand la base est absente, pas déclarés réussis. Les quatre tests indépendants (page invalide, persistance, archivage invalide et chemins audio) restent exécutés. Importer localement les ressources autorisées selon [le guide](Documentation/IMPORT.md) réactive les tests dépendants des données.

Ouvrir `Moushaf.xcodeproj`, schéma **Moushaf**. Pour un iPhone physique, configurer votre équipe de signature dans Xcode. Le projet se régénère avec `python3 Scripts/generate_project.py`.

Le développement reste partiel ; ce dépôt n’est pas une V1 achevée. Hifdh est réservé à la V2. Voir [les sources et licences](Documentation/SOURCES.md) et [l’état des validations initiales](Documentation/TESTS.md). Les résultats de la CI associée au commit font foi pour la compilation publiée ; les contrôles historiques sous Windows ne constituent pas une compilation iOS.
