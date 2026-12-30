import SwiftUI

@MainActor struct VoiceSettingsView:View {
    @AppStorage("voiceGrace.v1") private var grace=false
    @AppStorage("microSignals") private var signals=true
    @AppStorage("voiceGuidedReader.v1") private var guided=true
    @AppStorage("voiceTracking.v1") private var tracking=true
    @AppStorage("voicePronunciation.v1") private var pronunciation=true
    @AppStorage(RecitationCorrectionPolicy.tajweedKey) private var tajweedCorrections=false
    @AppStorage("voiceManualProfile.v1") private var manual=false
    @AppStorage("voiceAutoPage.v1") private var autoPage=true
    @AppStorage("voiceDetailed.v1") private var detailed=true
    @AppStorage("voiceErrorSound.v1") private var errorSound=true
    @AppStorage("voiceErrorVibration.v1") private var errorVibration=true
    @AppStorage("voiceSaveTakes.v1") private var saveTakes=false
    var body:some View {
        Form {
            Section("Correction vocale"){
                Picker("Sensibilité",selection:Binding(get:{tajweedCorrections ? 2:pronunciation ? 1:0},set:{level in
                    pronunciation=level>0;tajweedCorrections=level==2
                })){
                    Text("Souple").tag(0);Text("Normal").tag(1);Text("Strict").tag(2)
                }.pickerStyle(.segmented)
                Text(tajweedCorrections ? "Mots, voyelles et règles de Tajwid prises en charge." : pronunciation ? "Oublis, ajouts, substitutions et voyelles." : "Oublis, ajouts et substitutions.").font(.caption)
                Toggle("Laisser le temps de se corriger",isOn:$grace)
                if grace {Text("Son et vibration après 1,2 s si le signalement persiste.").font(.caption)}
            }
            Section("Pendant la récitation") {
                Toggle("Signaux de début et de fin du micro",isOn:$signals)
                Toggle("Vérifier le passage affiché",isOn:$guided)
                Toggle("Suivi mot par mot",isOn:$tracking)
                Toggle("Vérifier les voyelles",isOn:$pronunciation)
                Toggle("Corrections de Tajweed",isOn:$tajweedCorrections).accessibilityIdentifier("voice-tajweed-corrections")
                Text("Par défaut : oublis de mots, mots incorrects et voyelles. Les prolongations, la nasalisation et les autres règles de Tajweed sont optionnelles.").font(.footnote).foregroundStyle(.secondary)
                Text("Moteur Tilawa v6 · vérification acoustique locale").font(.footnote).foregroundStyle(.secondary)
                Toggle("Tourner les pages automatiquement",isOn:$autoPage)
                Text("Le suivi signale des écarts possibles. Il peut se tromper ou manquer une faute : vérifie les signalements.").font(.footnote).foregroundStyle(.secondary)
            }
            Section("Alertes d’erreur") {
                Toggle("Son à chaque erreur",isOn:$errorSound)
                Toggle("Vibration à chaque erreur",isOn:$errorVibration)
                Button("Tester le son et la vibration") {RecitationErrorFeedback.test()}.accessibilityIdentifier("test-error-feedback")
                Text("Le son utilise le volume multimédia et la sortie audio de l’iPhone. Les vibrations dépendent aussi des réglages de l’iPhone.").font(.footnote).foregroundStyle(.secondary)
            }
            Section("Mes récitations") {
                Toggle("Conserver mes enregistrements",isOn:$saveTakes)
                Text("Désactivé par défaut. Si tu l’actives, tes prises sont conservées uniquement sur cet iPhone, pendant dix minutes maximum par prise, et incluses dans tes sauvegardes. Aucun envoi de ta voix.").font(.footnote).foregroundStyle(.secondary)
            }
            Section("Sans microphone") {Toggle("Utiliser le suivi manuel",isOn:$manual);Text("Tu peux valider ton apprentissage ou ta révision avec la coche en bas du Moushaf, sans microphone.").font(.footnote).foregroundStyle(.secondary)}
        }.scrollContentBackground(.hidden).background(Palette.ivory).navigationTitle("Suivi vocal").navigationBarTitleDisplayMode(.inline).tint(Palette.burgundy)
    }
}

@MainActor struct VoiceControls:View {
    @Bindable var voice:RecitationController
    var passage:RecitationPassage?=nil
    var allowedWordIDs:Set<String>?=nil
    var confirm:((RecitationAlert)->Void)?=nil
    @AppStorage("voiceManualProfile.v1") private var manual=false
    @State private var checking:RecitationAlert?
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
                    Button {Task {await voice.startOrResume(passage:passage)}} label:{ Label(voice.state == .paused ? "Reprendre" : "Micro",systemImage:"mic.fill").padding(10).background(Palette.brand,in:Capsule()).foregroundStyle(.white) }
                }
            }
            if voice.state == .preparing { ProgressView(value:voice.progress) }
            if voice.active {
                ProgressView(value:voice.level).accessibilityLabel("Volume réel du microphone")
                Text(voice.state == .preparing ? "Préparation du moteur · micro pas encore actif" : "Micro actif · traitement sur cet iPhone").font(.caption).foregroundStyle(.secondary)
                if voice.pronunciationRequested {
                    Text(voice.verifierAvailable ? "Vérification de la prononciation activée" : "Suivi disponible · vérification de la prononciation indisponible").font(.caption).foregroundStyle(.secondary)
                    if !voice.verifierAvailable { Button("Réessayer la vérification") { Task { await voice.retryModels() } };Button("Continuer avec le suivi seul") { UserDefaults.standard.set(false,forKey:"voicePronunciation.v1");UserDefaults.standard.set(false,forKey:RecitationCorrectionPolicy.tajweedKey);Task { await voice.pause();await voice.resume() } } }
                }
            }
            if let error=voice.error {
                Text(error).font(.footnote).foregroundStyle(.secondary)
                if voice.denied,let url=URL(string:UIApplication.openSettingsURLString) { Link("Ouvrir les réglages",destination:url) }
                else { Button("Réessayer") { Task { await voice.retryModels() } } }
                Button("Continuer sans micro") { Task { await voice.stop() } }
                Button("Continuer avec le suivi seul") { UserDefaults.standard.set(false,forKey:"voicePronunciation.v1");UserDefaults.standard.set(false,forKey:RecitationCorrectionPolicy.tajweedKey);Task { await voice.start(passage:passage) } }
            }
            if let alert=voice.alerts.last(where:{ allowedWordIDs?.contains($0.location.wordID) ?? true }) {
                VStack(alignment:.leading,spacing:5) {
                    Text(alert.label).font(.subheadline.bold())
                    HStack{Text(alert.location.reference);TajwidWord(id:alert.location.wordID)}
                    Text("Une alerte conservée en fin de prise guidée sera gardée pour la prochaine lecture. Ignorez-la si elle est incorrecte.").font(.caption)
                    HStack {
                        Button("À vérifier") {checking=alert}
                            .sheet(item:$checking){entry in
                                VerseVerification(voice:voice,allowed:allowedWordIDs,confirm:nil,settings:{},resume:{checking=nil;Task{await voice.resume()}},selectedID:entry.id)
                            }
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
