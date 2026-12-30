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
    var firstLetter:(()->Void)?=nil
    var maskOptions:(()->Void)?=nil
    var onTranslation:(()->Void)?=nil
    var onValidation:(()->Void)?=nil
    var validationColor:Color = Palette.burgundy
    var validationSymbol:String = "checkmark"
    var validationDouble=false
    var pageFaultCount:Int?=nil
    var onListen:(()->Void)?=nil
    var onHome:(()->Void)?=nil
    @State private var details=false
    @State private var verification=false
    @AppStorage("voiceSaveTakes.v1") private var retainVoice=false
    @AppStorage("voiceManualProfile.v1") private var manual=false
    @AppStorage("voiceGuidedReader.v1") private var guided=true
    @AppStorage("voiceDetailed.v1") private var detailed=true
    @AppStorage("voicePronunciation.v1") private var pronunciation=true
    @AppStorage(RecitationCorrectionPolicy.tajweedKey) private var tajweedCorrections=false
    private var selectedPassage:RecitationPassage? {allowFreeTracking && !guided ? nil : passage}
    @State private var selectedID:String?
    private var reviewScope:Set<String>? {onListen == nil ? allowedWordIDs : nil}
    private var alert:RecitationAlert? {
        if onListen != nil {return voice.alerts.last ?? voice.deferred.last}
        return (voice.active ? voice.alerts : voice.reviewQueue).last {allowedWordIDs?.contains($0.location.wordID) ?? true}
    }
    var body:some View {
        VStack(spacing:5) {
            if voice.active,let gate=voice.pageGate {Text(gate.label).font(.caption2).foregroundStyle(.secondary)}
            if let alert {
                Button {selectedID=alert.id;verification=true} label:{HStack(spacing:8) {Image(systemName:"exclamationmark.bubble.fill");Text("\(alert.label) · \(alert.location.reference)").font(.subheadline.bold()).lineLimit(2);Spacer();Text(onListen == nil ? "À vérifier":"\(voice.reviewQueue.count) à vérifier").font(.caption.bold())}.padding(11).foregroundStyle(Color(red:0.65,green:0.09,blue:0.19)).background(.red.opacity(0.08),in:RoundedRectangle(cornerRadius:13))}.accessibilityIdentifier("voice-error-banner")
            }
            HStack(spacing:onListen == nil ? 10 : 0) {
                if let onHome {Button(action:onHome){Image(systemName:"house").frame(width:44,height:44)}.accessibilityLabel("Revenir à l’accueil").accessibilityIdentifier("reader-home");Spacer(minLength:0)}
                if let onTranslation {Button(action:onTranslation) {Text("A/ع").font(.system(size:16,weight:.semibold)).frame(width:44,height:44).background(onListen == nil ? Color.gray.opacity(0.04) : .clear,in:Circle())}.accessibilityLabel("Afficher la traduction").accessibilityIdentifier("reader-show-translation")}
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
                        Image(systemName:"play").font(.system(size:19)).frame(width:44,height:44)
                    }.accessibilityLabel("Écouter").accessibilityIdentifier("reader-listen").disabled(!startEnabled)
                    Spacer(minLength:0)
                } else {Spacer()}
                if onValidation==nil,let location=voice.location {Text(location.reference).font(.caption.monospacedDigit()).foregroundStyle(.secondary)}
                if let onToggleReadingControls {
                    if !controlsVisible,let hint {
                        Menu {
                            if let firstLetter {Button("Première lettre",systemImage:"textformat"){firstLetter()}}
                            Button("Mot suivant",systemImage:"eye"){hint()}
                            if let maskOptions {Button("Masquage",systemImage:"slider.horizontal.3"){maskOptions()}}
                        } label:{Image(systemName:"lightbulb").font(.subheadline).frame(width:36,height:44)} primaryAction:{hint()}.accessibilityLabel("Mot suivant").accessibilityHint("Appui long pour la première lettre et le masquage").accessibilityIdentifier("reader-hint")
                    }
                    Button(action:onToggleReadingControls) {Image(systemName:controlsVisible ? "eye.slash" : "eye").frame(width:44,height:44).background(onListen == nil ? Color.gray.opacity(0.05) : .clear,in:Circle())}.accessibilityIdentifier("reader-toggle-controls").accessibilityLabel(controlsVisible ? "Masquer les versets" : "Afficher les versets")
                }
                if onListen != nil {Spacer(minLength:0)}
                if onHome==nil {Button {details=true} label:{Image(systemName:"slider.horizontal.3").frame(width:42,height:44).background(onListen == nil ? Color.gray.opacity(0.05) : .clear,in:Circle())}.accessibilityLabel("Options du suivi vocal")}
                Button {
                    if voice.active {Task {await voice.pause();if !voice.deferred.isEmpty {verification=true}}} else {Task {if voice.state == .paused {await voice.resume()} else {await voice.startOrResume(passage:selectedPassage)}}}
                } label:{
                    if onListen != nil && !voice.active {
                        Image(systemName:voice.state == .preparing ? "hourglass" : voice.state == .paused ? "play.fill":"mic.fill")
                            .font(.system(size:21)).foregroundStyle(Palette.brand).frame(width:44,height:44)
                            .background(LinearGradient(colors:AppTheme.shared.name=="Bordeaux" ? [Color(red:1,green:0.39,blue:0.35),Color(red:1,green:0.68,blue:0.29)] : [AppTheme.shared.colors.solid,AppTheme.shared.colors.soft],startPoint:.bottomLeading,endPoint:.topTrailing),in:Circle())
                            .shadow(color:.orange.opacity(0.28),radius:6,y:2)
                    } else {
                    Image(systemName:voice.state == .preparing ? "hourglass" : voice.active ? "pause.fill" : voice.state == .paused ? "play.fill":"mic.fill").font(.system(size:23,weight:.semibold)).foregroundStyle(voice.active ? .white : Palette.brand).frame(width:52,height:52).background(LinearGradient(colors:voice.active ? [Palette.brand,Color(red:0.78,green:0.13,blue:0.32)] : [Color(red:1,green:0.53,blue:0.38),Color(red:1,green:0.72,blue:0.34)],startPoint:.bottomLeading,endPoint:.topTrailing),in:Circle()).overlay(Circle().stroke(voice.active ? Palette.burgundy.opacity(0.18) : .clear,lineWidth:6)).shadow(color:.orange.opacity(0.17),radius:8,y:3)
                    }
                }.accessibilityLabel(voice.active ? "Mettre le micro en pause" : "Activer le micro").accessibilityIdentifier("reader-microphone").disabled(!startEnabled && !voice.active)
            }.foregroundStyle(onListen == nil ? Color.primary : Palette.burgundy).frame(minHeight:54)
                .buttonStyle(DockIconStyle(decorated:onListen != nil))
                .padding(.horizontal,onListen == nil ? 0 : (controlsVisible ? 9 : 3))
                .background {if onListen != nil {DockOrnament().allowsHitTesting(false)}}
                .padding(.top,onListen == nil ? 0 : 14)
            .frame(maxWidth:.infinity)
        }.padding(.horizontal,onListen == nil ? 16 : 4).padding(.vertical,4)

        .safeAreaInset(edge:.top) {
            if voice.state == .paused {Button("Terminer la séance",systemImage:"stop.circle"){Task {await voice.stop()}}.font(.caption)}
        }
        .keepReading().sheet(isPresented:$verification) {
            VerseVerification(voice:voice,allowed:reviewScope,confirm:confirm,settings:{details=true},resume:{
                verification=false
                Task {await voice.resume()}
            },selectedID:selectedID)
            .sheet(isPresented:$details) {NavigationStack {VoiceSettingsView().toolbar {Button("Fermer"){details=false}}}}
        }
        .sheet(isPresented:Binding(get:{details && !verification},set:{details=$0})) {
            NavigationStack {
                ScrollView {VStack {
                    Toggle("Conserver mes enregistrements",isOn:$retainVoice).padding(.horizontal)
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

private struct DockIconStyle:ButtonStyle {
    let decorated:Bool
    func makeBody(configuration:Configuration)->some View {
        configuration.label
            .background {if decorated {Circle().fill(Palette.heroEnd.opacity(0.21)).frame(width:42,height:42)}}
            .contentShape(Rectangle()).opacity(configuration.isPressed ? 0.52 : 1)
    }
}

private struct DockOrnament:View {
    private let gold=Color(red:0.85,green:0.63,blue:0.32)
    var body:some View {
        ZStack {
            Canvas {context,size in
                for x in stride(from:0,through:Int(size.width)+24,by:24) {
                    for y in [-6,18,42,66] {
                        var rose=Path()
                        for k in 0..<16 {
                            let a=Double(k)*Double.pi/8
                            let r:Double=k.isMultiple(of:2) ? 14 : 9
                            let point=CGPoint(x:Double(x)+cos(a)*r,y:Double(y)+sin(a)*r)
                            if k==0 {rose.move(to:point)} else {rose.addLine(to:point)}
                        }
                        rose.closeSubpath()
                        context.stroke(rose,with:.color(gold.opacity(0.085)),lineWidth:0.6)
                    }
                }
            }.padding(.top,-14)
            Capsule().fill(Palette.ivory.opacity(0.96))
                .shadow(color:Palette.brand.opacity(0.10),radius:6,y:3)
                .overlay(Capsule().stroke(gold.opacity(0.52),lineWidth:0.7))
                .overlay(alignment:.top) {
                    Canvas {ctx,_ in
                        var arch=Path()
                        arch.move(to:CGPoint(x:0,y:15))
                        arch.addCurve(to:CGPoint(x:22,y:0),control1:CGPoint(x:4,y:4),control2:CGPoint(x:17,y:11))
                        arch.addCurve(to:CGPoint(x:44,y:15),control1:CGPoint(x:27,y:11),control2:CGPoint(x:40,y:4))
                        ctx.fill(arch,with:.color(Palette.ivory))
                        ctx.stroke(arch,with:.color(gold.opacity(0.78)),lineWidth:1.3)
                        var dome=Path()
                        dome.move(to:CGPoint(x:15,y:18))
                        dome.addQuadCurve(to:CGPoint(x:22,y:7),control:CGPoint(x:14,y:11))
                        dome.addQuadCurve(to:CGPoint(x:29,y:18),control:CGPoint(x:30,y:11))
                        ctx.fill(dome,with:.color(gold.opacity(0.75)))
                        for x in [17,21,25] {
                            ctx.fill(Path(roundedRect:CGRect(x:CGFloat(x),y:14,width:2,height:6),cornerRadius:1),with:.color(Palette.ivory))
                        }
                    }.frame(width:44,height:20).offset(y:-15)
                }
        }
    }
}
