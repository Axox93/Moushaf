# Audit du SDK Tilawa

Sources officielles clonées dans `work/tilawa-sdk-audit`. Révision main inspectée : `6d0e621ff15487eb5444f79766ed2eeae56b3387`. Tag stable `v2.5.1` : `dd54b48e923428b26e937e6808cf79f616ecd205`. `git diff v2.5.1 HEAD -- Package.swift packages/tilawa-swift` est vide : manifeste et couche Swift, moteur JS embarqué compris, identiques. Épingler ce tag/SHA stable convient à l'intégration étudiée ; aucune exécution iOS n'a été effectuée dans cet audit.

## Chemin V5 confirmé dans les sources

`packages/tilawa-swift/Sources/Tilawa/Resources/tilawa-embedded.js` : registre V3 ligne14192 décrit le vérificateur `tilawa-v5-word-microscope-int8`, version1, fichier model.onnx, 2293351octets, SHA256 `419d9d508b8898e015043e64611961d63cbcee956f963f965b62f63827058013`, inventaire `tilawa-atomic-v3`. Le chargeur embedded ligne16572 prend `ctx.registry.verifier` si aucun modèle personnalisé n'est fourni ; ligne16583 le charge via le host Swift et construit `createWordVerifier`. ATTENTION : son échec est avalé par un catch vide, donc create réussi ne démontre pas la présence du vérificateur.

La session ligne14981 exige à la fois une politique de prononciation, un vérificateur et un inventaire compatible. Ligne15049, `verifyQueuedWords` appelle réellement `model.wordVerifier.verifyWord` pour chaque mot terminé remonté par le checker. Cela prouve le chemin statique et non son exécution sur appareil. Une politique `.all`, un fichier en cache ou un événement checker ne constitue pas cette preuve.

## API Swift réelle

```swift
var options = TilawaOptions(tier: .lite, telemetry: false)
options.models = "v3"
options.recordEvidence = false
let sdk = try await Tilawa.create(options)
let policy = SessionPolicy(pronunciation: .all)
let free = try await sdk.startFreeRecitation(policy: policy)
let guided = try await sdk.startMemorization(
    Passage(surah: 18, fromAyah: 60, toAyah: 70), policy: policy)
// Ne démarrer qu'une seule de ces sessions à la fois.
let microphone = try await sdk.listen(free)
// for try await event in free.events { ... }
_ = try await microphone.stop()
await sdk.dispose()
```

`TilawaOptions.models` accepte v3/v2/v1 ; aucun v5 tracker. `telemetry` vaut true par défaut : passer explicitement false. `recordEvidence` vaut false : le conserver et ne pas activer les API de rapports ou enregistrements. Le cache par défaut est Caches/tilawa, purgeable par iOS ; premier téléchargement réseau requis après purge. `modelDirectory` désactive le chargeur automatique V5 : à éviter ici.

## Microphone et cycle de vie

`Microphone.swift` demande la permission au démarrage, configure AVAudioSession playAndRecord/measurement/defaultToSpeaker et capture par AVAudioEngine. stop ferme le micro ET termine la session. Pas de pause/reprise publique du microphone : la reprise applicative doit créer une nouvelle session conservant explicitement passage et politique. Le SDK relance sa capture après interruption autorisée/changement de route ; l'app doit arrêter au départ de l'écran et en arrière-plan. Il désactive la session audio à l'arrêt, mais ne restaure pas l'ancienne catégorie : coordination applicative requise. Aucun niveau de volume public n'est fourni par Microphone ; pour mesurer le volume réel, l'app peut posséder la capture et employer `session.pushAudio(AVAudioPCMBuffer)`.

## Dépendances et droits

Swift tools5.9, iOS15.4minimum donc compatible cible17. JavaScriptCore exécute le moteur embarqué ; ONNXRuntime1.24.3, binaryTarget52Mo annoncé, archive officielle réhébergée avec checksum SwiftPM `b7eedc45932bac758ffd057cac0feb3f682269e47750b159e4c865145cbf0a8e`. Pas de collision avec le module applicatif actuel Moushaf. README ligne167 déclare SDK, poids trackerV3 et vérificateurV5 MIT. Conserver LICENSE et NOTICE.md et avis tiers ONNX ainsi que sources d'entraînement décrites dans les manifests.

## Vérification restante

Compiler le tag épinglé sur Mac, télécharger les ressources via le chargeur officiel, vérifier la table de mots ref-v3 contre QPC sans supposer un découpage identique, puis tester deux politiques sur les mêmes extraits autorisés en libre et guidé. Pour une preuve d'appels V5, l'API Swift publique nécessite une inspection supplémentaire : les informations JS contiennent wordVerifier mais le modèle Swift peut ignorer ce champ. Un compteur d'inférence explicitement relié au modèle V5 serait nécessaire pour afficher « V5 actif » ; ne pas assimiler disponibilité et exécution.
