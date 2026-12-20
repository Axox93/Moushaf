import SwiftUI

@MainActor struct VoiceSettingsView:View {
    @AppStorage("voiceTracking.v1") private var tracking=true
    @AppStorage("voicePronunciation.v1") private var pronunciation=true
    @AppStorage("voiceManualProfile.v1") private var manual=false
    @AppStorage("voiceAutoPage.v1") private var autoPage=true
    @AppStorage("voiceDetailed.v1") private var detailed=true
    var body:some View {
        Form {
            Section("Suivi vocal facultatif") {
                Toggle("Suivi mot par mot",isOn:$tracking)
                Toggle("Prononciation et Tajweed",isOn:$pronunciation)
                Toggle("Analyse approfondie",isOn:$detailed)
                Toggle("Tourner les pages automatiquement",isOn:$autoPage)
                Text("Le micro démarre uniquement après votre appui. Votre voix est traitée sur cet iPhone, sans enregistrement permanent ni télémétrie.").font(.footnote)
            }
            Section("Profil de récitation") {
                Toggle("Profil enfant ou récitation très rapide",isOn:$manual)
                Text("Hafs uniquement. Pour un enfant ou un débit très rapide, utilisez le mode manuel : le moteur n’est pas validé pour ces profils. L’âge n’est jamais déduit de la voix.").font(.footnote)
            }
            Section("Disponibilité") {
                Text("Analyse approfondie : modèle complet de 68 Mo ; modèle léger de 25 Mo disponible en désactivant cette option. Installation à la demande, puis utilisation hors connexion tant que le cache reste présent.")
                Text("Mode prononciation : politique transmise aux récitations libres et guidées si activée.")
                Text("Vérificateur V5 : prévu par le SDK officiel. Son exécution n’est pas observable par l’API Swift publique ; elle reste à vérifier sur appareil. Aucun statut « V5 actif » n’est affirmé.").font(.footnote)
                Text("Les alertes conservées en fin de récitation guidée créent un repère rouge clair. Une reprise sans alerte le passe en jaune ; la suivante le retire. Les fautes de voyelles ne sont pas toutes détectées ; ce suivi ne remplace pas un enseignant.").font(.footnote)
            }
            #if DEBUG
            Section("Développement · moteur vocal") {
                Text("SDK Tilawa 2.5.1 · \(OfficialRecitationEngine.revision)").font(.caption.monospaced())
                Text("Tracker V3 complet ou léger · télémétrie désactivée · preuves audio désactivées")
                Text("Quran Lab : non configuré, hors compilation standard. Natlu : référence technique, aucun adaptateur actif.")
                Text("iPhone physique et latence : non testés.")
            }
            #endif
        }.navigationTitle("Suivi vocal")
    }
}

@MainActor struct VoiceControls:View {
    @Bindable var voice:RecitationController
    var passage:RecitationPassage?=nil
    var allowedWordIDs:Set<String>?=nil
    var confirm:((RecitationAlert)->Void)?=nil
    @AppStorage("voiceManualProfile.v1") private var manual=false
    @State private var consent=false
    @State private var playbackError:String?
    var body:some View {
        VStack(alignment:.leading,spacing:8) {
            HStack {
                Image(systemName:voice.active ? "mic.fill" : "mic")
                Text(voice.state.rawValue).font(.subheadline.bold())
                if let location=voice.location { Text(location.reference).font(.caption.monospacedDigit()) }
                Spacer()
                if voice.active {
                    Button { Task { await voice.pause() } } label:{ Image(systemName:"pause.fill").frame(width:44,height:44) }.accessibilityLabel("Mettre le micro en pause")
                    Button { Task { await voice.stop() } } label:{ Image(systemName:"stop.fill").frame(width:44,height:44) }.accessibilityLabel("Arrêter le micro")
                } else {
                    Button { consent=true } label:{ Label(voice.state == .paused ? "Reprendre" : "Micro",systemImage:"mic.fill").padding(10).background(Palette.burgundy,in:Capsule()).foregroundStyle(.white) }
                }
            }
            if voice.state == .preparing { ProgressView(value:voice.progress) }
            if voice.active {
                ProgressView(value:voice.level).accessibilityLabel("Volume réel du microphone")
                Text("Micro actif · traitement local · retour automatique à vérifier").font(.caption).foregroundStyle(.secondary)
                if voice.pronunciationRequested {
                    Text(voice.verifierAvailable ? "Prononciation demandée · ressource V5 vérifiée, exécution non observable" : "Suivi disponible · ressource V5 indisponible").font(.caption).foregroundStyle(.secondary)
                    if !voice.verifierAvailable { Button("Réessayer le modèle complémentaire") { Task { await voice.retryModels() } };Button("Continuer avec le suivi seul") { UserDefaults.standard.set(false,forKey:"voicePronunciation.v1");Task { await voice.pause();await voice.resume() } } }
                }
            }
            if let error=voice.error {
                Text(error).font(.footnote).foregroundStyle(.secondary)
                if voice.denied,let url=URL(string:UIApplication.openSettingsURLString) { Link("Ouvrir les réglages",destination:url) }
                else { Button("Réessayer") { Task { await voice.start(passage:passage) } } }
                Button("Continuer sans micro") { Task { await voice.stop() } }
                Button("Continuer avec le suivi seul") { UserDefaults.standard.set(false,forKey:"voicePronunciation.v1");Task { await voice.start(passage:passage) } }
            }
            if let alert=voice.alerts.last(where:{ allowedWordIDs?.contains($0.location.wordID) ?? true }) {
                VStack(alignment:.leading,spacing:5) {
                    Text(alert.label).font(.subheadline.bold())
                    Text("\(alert.location.reference) · \(VerifiedVoiceWords.words[alert.location.wordID] ?? "Passage à vérifier")").font(.body)
                    Text("Une alerte conservée en fin de prise guidée sera gardée pour la prochaine lecture. Ignorez-la si elle est incorrecte.").font(.caption)
                    HStack {
                        if let confirm { Button("Confirmer l’erreur") { confirm(alert);voice.ignore(alert.id) } }
                        Button("Ignorer") { voice.ignore(alert.id) }
                    }
                    HStack {
                        Button("Réécouter le modèle") { replay(alert) }
                        Button("Réessayer") { Task { await voice.pause();await voice.resume() } }
                    }
                    if let playbackError { Text(playbackError).font(.caption) }
                }.padding(10).frame(maxWidth:.infinity,alignment:.leading).background(.orange.opacity(0.1),in:RoundedRectangle(cornerRadius:12))
            }
        }.padding(.horizontal,16).padding(.vertical,4)
        .confirmationDialog("Activer le suivi vocal",isPresented:$consent,titleVisibility:.visible) {
            if !manual { Button("Commencer sur cet iPhone") { Task { await voice.startOrResume(passage:passage) } } }
            Button("Continuer sans micro",role:.cancel) {}
        } message:{ Text(manual ? "Ce profil utilise le mode manuel, car les voix d’enfants et le débit très rapide ne sont pas validés." : "Hafs. Le premier démarrage télécharge les modèles. Votre voix reste sur cet iPhone. Les retours de prononciation restent à vérifier.") }
    }
    private func replay(_ alert:RecitationAlert) {
        let audio=AudioPlayer.shared
        guard let track=audio.tracks.first(where:{$0.chapter==alert.location.chapter && $0.verse==alert.location.verse}) else { playbackError="Importez un enregistrement autorisé de ce verset dans Écoute et téléchargements.";return }
        playbackError=nil
        Task {
            await voice.pause()
            let key=alert.location.chapter*1000+alert.location.verse
            audio.allowedReferenceRange=key...key;audio.load(track);audio.play()
        }
    }
}
