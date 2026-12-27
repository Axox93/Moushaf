import SwiftUI

/// Always visible, including when the page's reading controls are hidden.
@MainActor struct VoiceDock:View {
    @Bindable var voice:RecitationController
    var passage:RecitationPassage?=nil
    var allowedWordIDs:Set<String>?=nil
    var confirm:((RecitationAlert)->Void)?=nil
    var allowFreeTracking=false
    var startEnabled=true
    var onToggleReadingControls:(()->Void)?=nil
    var controlsVisible=true
    var hint:(()->Void)?=nil
    var onTranslation:(()->Void)?=nil
    var onValidation:(()->Void)?=nil
    var validationColor:Color = Palette.burgundy
    var validationSymbol:String = "checkmark"
    var validationDouble=false
    var pageFaultCount:Int?=nil
    var onListen:(()->Void)?=nil
    @State private var details=false
    @AppStorage("voiceManualProfile.v1") private var manual=false
    @AppStorage("voiceGuidedReader.v1") private var guided=true
    @AppStorage("voiceDetailed.v1") private var detailed=true
    @AppStorage("voicePronunciation.v1") private var pronunciation=true
    @AppStorage(RecitationCorrectionPolicy.tajweedKey) private var tajweedCorrections=false
    private var selectedPassage:RecitationPassage? {allowFreeTracking && !guided ? nil : passage}
    private var alert:RecitationAlert? {voice.alerts.last {allowedWordIDs?.contains($0.location.wordID) ?? true}}
    var body:some View {
        VStack(spacing:5) {
            if let alert {
                Button {details=true} label:{HStack(spacing:8) {Image(systemName:"exclamationmark.bubble.fill");Text("\(alert.label) · \(alert.location.reference)").font(.subheadline.bold()).lineLimit(2);Spacer();Text("Vérifier").font(.caption.bold())}.padding(11).foregroundStyle(Color(red:0.65,green:0.09,blue:0.19)).background(.red.opacity(0.08),in:RoundedRectangle(cornerRadius:13))}.accessibilityIdentifier("voice-error-banner")
            }
            HStack(spacing:onListen == nil ? 10 : 0) {
                if let onTranslation {Button(action:onTranslation) {Image(systemName:"book").font(.system(size:21)).frame(width:44,height:44).background(.gray.opacity(0.04),in:Circle())}.accessibilityLabel("Afficher la traduction").accessibilityIdentifier("reader-show-translation")}
                if onListen != nil {Spacer(minLength:0)}
                if let onValidation {Button(action:onValidation) {
                    HStack(spacing:-7) {
                        Image(systemName:validationSymbol)
                        if validationDouble {Image(systemName:"checkmark")}
                    }.font(.system(size:onListen == nil ? 18 : 11,weight:.semibold)).foregroundStyle(onListen == nil ? Color.white : validationColor).frame(width:44,height:44).background {if onListen == nil {Circle().fill(validationColor)} else {Circle().stroke(validationColor,lineWidth:1.6).frame(width:21,height:21)}}
                }.accessibilityLabel("Valider ma séance").accessibilityIdentifier("reader-validation").disabled(!startEnabled)}
                else if voice.active {
                    VStack(alignment:.leading,spacing:4) {Text(voice.state.rawValue).font(.caption).foregroundStyle(.secondary).lineLimit(1);ProgressView(value:voice.level).tint(Palette.burgundy).frame(width:60)}
                } else {Text(voice.warming ? "Préparation en arrière-plan" : voice.state == .paused ? "Suivi en pause" : voice.error != nil ? "Micro indisponible" : "Suivi de récitation").font(.caption).foregroundStyle(.secondary)}
                if let pageFaultCount {
                    Text("\(pageFaultCount)").font(.system(size:12,weight:.semibold)).monospacedDigit()
                        .foregroundStyle(pageFaultCount>0 ? Color.red : Color.secondary)
                        .accessibilityLabel("\(pageFaultCount) faute(s) signalée(s) sur cette page").accessibilityIdentifier("reader-page-fault-count")
                }
                if let onListen {
                    Spacer(minLength:0)
                    Button(action:onListen) {
                        Image(systemName:"play").font(.system(size:19)).frame(width:40,height:44)
                    }.accessibilityLabel("Écouter").accessibilityIdentifier("reader-listen").disabled(!startEnabled)
                    Spacer(minLength:0)
                } else {Spacer()}
                if onValidation==nil,let location=voice.location {Text(location.reference).font(.caption.monospacedDigit()).foregroundStyle(.secondary)}
                if let onToggleReadingControls {
                    if !controlsVisible,let hint {
                        Button(action:hint) {Image(systemName:"lightbulb").font(.subheadline).frame(width:36,height:44)}.accessibilityLabel("Dévoiler le mot suivant").accessibilityIdentifier("reader-hint")
                    }
                    Button(action:onToggleReadingControls) {Image(systemName:controlsVisible ? "eye.slash" : "eye").frame(width:44,height:44).background(.gray.opacity(0.05),in:Circle())}.accessibilityIdentifier("reader-toggle-controls").accessibilityLabel(controlsVisible ? "Masquer les versets" : "Afficher les versets")
                }
                if onListen != nil {Spacer(minLength:0)}
                Button {details=true} label:{Image(systemName:"slider.horizontal.3").frame(width:42,height:44).background(.gray.opacity(0.05),in:Circle())}.accessibilityLabel("Options du suivi vocal")
                if onListen != nil {Spacer(minLength:0)}
                Button {
                    if voice.active {Task {await voice.pause()}} else {Task {await voice.startOrResume(passage:selectedPassage)}}
                } label:{
                    if onListen != nil && !voice.active {
                        Image(systemName:voice.state == .preparing ? "hourglass" : "mic").font(.system(size:20)).frame(width:44,height:44)
                    } else {
                    Image(systemName:voice.state == .preparing ? "hourglass" : voice.active ? "waveform" : "mic.fill").font(.system(size:23,weight:.semibold)).foregroundStyle(voice.active ? .white : Palette.brand).frame(width:52,height:52).background(LinearGradient(colors:voice.active ? [Palette.brand,Color(red:0.78,green:0.13,blue:0.32)] : [Color(red:1,green:0.53,blue:0.38),Color(red:1,green:0.72,blue:0.34)],startPoint:.bottomLeading,endPoint:.topTrailing),in:Circle()).overlay(Circle().stroke(voice.active ? Palette.burgundy.opacity(0.18) : .clear,lineWidth:6)).shadow(color:.orange.opacity(0.17),radius:8,y:3)
                    }
                }.accessibilityLabel(voice.active ? "Mettre le micro en pause" : "Activer le micro").accessibilityIdentifier("reader-microphone").disabled(!startEnabled && !voice.active)
            }.foregroundStyle(onListen == nil ? Color.primary : Palette.burgundy).frame(minHeight:54)
            .frame(maxWidth:.infinity)
        }.padding(.horizontal,onListen == nil ? 16 : 4).padding(.vertical,4)

        .sheet(isPresented:$details) {
            NavigationStack {
                ScrollView {VStack {
                    Toggle("Vérifier les voyelles",isOn:$pronunciation).padding()
                    Toggle("Corrections de Tajweed",isOn:$tajweedCorrections).padding(.horizontal).accessibilityIdentifier("voice-tajweed-corrections")
                    Text("Tilawa v6 · suivi et vérification acoustique sur cet iPhone. Certaines fautes peuvent passer inaperçues : vérifie les signalements.").font(.caption).foregroundStyle(.secondary).padding()
                    if allowFreeTracking {Toggle("Vérifier le passage affiché",isOn:$guided).padding();Text(guided ? "Détecte les erreurs possibles par rapport au verset de départ." : "Localise librement la récitation ; les sauts ne sont pas jugés contre un passage imposé.").font(.caption).foregroundStyle(.secondary).padding(.horizontal)}
                    VoiceControls(voice:voice,passage:selectedPassage,allowedWordIDs:allowedWordIDs,confirm:confirm).padding(.vertical)
                }}
                    .navigationTitle("Suivi de récitation").navigationBarTitleDisplayMode(.inline).toolbar {Button("Fermer") {details=false}}
            }.presentationDetents([.medium,.large])
        }
        .task {await voice.prepareAhead()}
        .onChange(of:guided) {_,_ in if allowFreeTracking {Task {await voice.pause()}}}
        .onChange(of:detailed) {_,_ in Task {await voice.pause()}}
        .onChange(of:pronunciation) {_,_ in Task {await voice.pause()}}
        .onChange(of:tajweedCorrections) {_,_ in Task {await voice.pause()}}
    }
}
