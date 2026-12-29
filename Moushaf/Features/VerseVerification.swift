import SwiftUI
import SwiftData

struct ArabicExcerpt:View {
    let reference:String
    let selected:Set<String>
    var tint:Color = .orange
    var size:CGFloat=27
    static func words(_ ref:String)->[(String,String)] {
        var result:[(String,String)]=[]
        for n in 1...400 {
            let id="\(ref):\(n)"
            guard let word=VerifiedVoiceWords.words[id] else {break}
            result.append((id,word))
        }
        return result
    }
    var body:some View {
        var text:AttributedString {
            var result=AttributedString()
            for (id,word) in Self.words(reference) {
                var part=AttributedString(word)
                if selected.contains(id) {part.backgroundColor=tint.opacity(0.24)}
                result+=part;result+=AttributedString(" ")
            }
            return result
        }
        Text(text).font(.custom("AmiriQuran-Regular",size:size)).multilineTextAlignment(.leading)
            .frame(maxWidth:.infinity,alignment:.leading).environment(\.layoutDirection,.rightToLeft).fixedSize(horizontal:false,vertical:true)
    }
}
@MainActor struct VerseVerification:View {
    let voice:RecitationController
    let allowed:Set<String>?
    let confirm:((RecitationAlert)->Void)?
    let settings:()->Void
    let resume:()->Void
    var selectedID:String?=nil
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var store=LearningProgramStore.shared
    @State private var deck=ClipDeck()
    @State private var qualifying:RecitationAlert?
    @State private var index=0
    @State private var ready=false
    @State private var retry=false
    @State private var deferred=Set<String>()
    @State private var message:String?
    @AppStorage("voiceSaveTakes.v1") private var retain=false
    private var queue:[RecitationAlert] {voice.reviewQueue.filter {!deferred.contains($0.id) && (allowed?.contains($0.location.wordID) ?? true)}}
    private var current:RecitationAlert? {queue.indices.contains(index) ? queue[index] : queue.last}
    var body:some View {
        NavigationStack {
            ScrollView {
                VStack(spacing:14) {
                    HStack {
                        Label("En pause",systemImage:"pause.circle.fill").foregroundStyle(Palette.burgundy)
                        Spacer()
                        if !queue.isEmpty {
                            Button {deck.stop();index=max(0,index-1)} label:{Image(systemName:"chevron.left").frame(width:32,height:38)}.disabled(index==0)
                            Text("Doute \(min(index+1,queue.count)) sur \(queue.count)").monospacedDigit()
                            Button {deck.stop();index+=1} label:{Image(systemName:"chevron.right").frame(width:32,height:38)}.disabled(index+1>=queue.count)
                        }
                    }.font(.subheadline)
                    if !ready {ProgressView("Fin de l’écoute…")}
                    else if let item=current {
                        let loc=item.location
                        VStack(alignment:.leading,spacing:6) {
                            Text("\(ChapterNames.name(loc.chapter)) · Verset \(loc.verse)").studyHeading()
                            Text(item.label).font(.caption.bold()).padding(6).background(.orange.opacity(0.17),in:Capsule())
                            ArabicExcerpt(reference:loc.reference,selected:[loc.wordID])
                        }.studyCard()
                        ComparisonPanel(location:loc,rule:item.rule,take:store.recordedSession(voice.alertTakes[item.id]),deck:deck,retain:retain).id(item.id)
                        VStack(spacing:10) {
                            HStack {
                                action("Ignorer","checkmark",.green){resolve(item,correct:true)}
                                action("Confirmer l’erreur","exclamationmark.triangle",.red){deck.stop();qualifying=item}
                            }
                            HStack {
                                action("Réessayer","mic",Palette.burgundy){deck.stop();retry=true}
                                action("Ajouter à réviser","calendar",Palette.burgundy){
                                    deck.stop()
                                    do {try store.addRevision([loc.reference],event:item.id);voice.decide(item);index=min(index,max(0,queue.count-1))}
                                    catch {message=error.localizedDescription}
                                }
                            }
                        }
                        Button("Vérifier plus tard"){resolve(item,later:true)}
                    } else {Text(deferred.isEmpty ? "Aucun signalement en attente." : "Les doutes sont conservés pour la fin de la séance.").studyCard()}
                    if let message {Text(message).foregroundStyle(.red)}
                    if let error=deck.error {Text(error).foregroundStyle(.secondary)}
                }.padding(15)
            }.background(Palette.ivory)
            .safeAreaInset(edge:.bottom) {
                Button("Reprendre ma récitation",systemImage:"mic") {deck.stop();resume()}.buttonStyle(StudyPrimaryButton()).padding(14).background(Palette.ivory).disabled(!ready)
            }
            .navigationTitle("Vérifier ma récitation").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement:.cancellationAction){Button("Fermer",systemImage:"xmark"){dismiss()}}
                ToolbarItem(placement:.primaryAction){Button("Réglages",systemImage:"gearshape"){deck.stop();settings()}.disabled(!ready)}
            }
        }.tint(Palette.burgundy)
        .sheet(item:$qualifying){item in QualifyDoubt(item:item){type,other in qualifying=nil;resolve(item,type:type,other:other)}}
        .interactiveDismissDisabled(!ready)
        .task {
            if voice.active {await voice.pause()}
            await store.prepare()
            index=queue.firstIndex(where:{$0.id==selectedID}) ?? max(0,queue.count-1);ready=true
        }
        .onDisappear {deck.stop()}
        .fullScreenCover(isPresented:$retry) {
            if let loc=current?.location {
                VersePracticeSession(words:store.words.filter {$0.chapter==loc.chapter && $0.verse==loc.verse},title:"Réessayer ce verset")
            }
        }
    }
    private func action(_ label:String,_ icon:String,_ color:Color,_ run:@escaping ()->Void)->some View {
        Button(action:run) {Label(label,systemImage:icon).font(.system(size:14,weight:.semibold)).minimumScaleFactor(0.78).frame(maxWidth:.infinity,minHeight:52).foregroundStyle(color).background(color.opacity(0.09),in:RoundedRectangle(cornerRadius:13))}
    }
    private func resolve(_ item:RecitationAlert,correct:Bool=false,later:Bool=false,type:String="",other:String?=nil) {
        deck.stop()
        let loc=item.location
        if later {deferred.insert(item.id)}
        else if correct {
            do {try store.decideDoubt(item,take:voice.alertTakes[item.id])} catch {message=error.localizedDescription;return}
        } else {
            guard let page=(try? QuranNavigation.bundled())?.pageForReference(chapter:loc.chapter,verse:loc.verse),VerifiedVoiceWords.words[loc.wordID] != nil else {message="Mot introuvable.";return}
            let note=Annotation(startID:loc.wordID,endID:loc.wordID,page:page,note:type,category:0,review:true)
            do {
                context.insert(note)
                try context.save()
                try store.decideDoubt(item,take:voice.alertTakes[item.id],annotation:note.id,page:page,type:type,other:other)
            } catch {context.delete(note);try? context.save();message=error.localizedDescription;return}
        }
        voice.decide(item,later:later)
        index=min(index,max(0,queue.count-1))
    }
}
@MainActor struct ComparisonPanel:View {
    let location:RecitationLocation
    let rule:String
    let take:RecordedTake?
    let deck:ClipDeck
    let retain:Bool
    @State private var comparing=false
    @State private var mode=2
    @State private var mine:WaveClip?
    @State private var reference:WaveClip?
    @State private var word:WaveClip?
    @State private var failed=false
    @State private var loaded=false
    @State private var reload=0
    private var slice:VoiceSlice? {take?.slice(location.wordID)}
    var body:some View {
        VStack(alignment:.leading,spacing:12) {
            HStack {
                Label("Ma récitation",systemImage:"mic").font(.headline)
                Spacer()
                Menu {
                    ForEach([Float(0.5),0.75,1,1.25,1.5],id:\.self) {speed in Button("×\(speed.formatted())"){deck.rate=speed}}
                } label:{Text("×\(deck.rate.formatted())").font(.subheadline.bold()).padding(7).background(Palette.brand.opacity(0.1),in:Capsule())}
            }
            if let mine {
                if comparing {Label(deck.playing==1 ? "Ma voix":deck.playing==2 ? "Modèle":"Comparaison",systemImage:"waveform").font(.caption.bold())}
                Text("Verset \(location.verse) · repères automatiques").font(.caption).foregroundStyle(.secondary)
                WaveRow(clip:mine,id:1,deck:deck,marker:slice?.marker)
                if let word {Button("Réécouter le mot",systemImage:"scope"){deck.play([(3,word)])}.foregroundStyle(.orange)}
            } else if loaded {Text(retain ? "Pas de repères fiables pour cet extrait." : "Active « Conserver mes enregistrements » pour les prochaines récitations.").font(.caption)}
            else {ProgressView()}
            Divider()
            Label("Récitation de référence",systemImage:"headphones").font(.headline)
            Text(AudioPlayer.shared.reciter.name).font(.caption).foregroundStyle(.secondary)
            if let reference {WaveRow(clip:reference,id:2,deck:deck)}
            else if failed {Button("Recharger la référence"){reload+=1}}
            else {ProgressView()}
            if comparing,let mine,let reference {
                Picker("Mode",selection:$mode){Text("Ma voix").tag(0);Text("Modèle").tag(1);Text("Enchaîner").tag(2)}.pickerStyle(.segmented).onChange(of:mode){deck.stop()}
                Toggle("Répéter",isOn:Binding(get:{deck.loop},set:{deck.loop=$0}))
                Button(deck.playing==0 ? "Écouter":deck.paused ? "Reprendre":"Pause"){
                    if deck.playing != 0 {deck.togglePause()}
                    else {deck.play(mode==2 ? [(1,mine),(2,reference)]:mode==0 ? [(1,mine)]:[(2,reference)])}
                }.buttonStyle(StudyPrimaryButton())
                Button("Revenir au signalement"){deck.stop();deck.loop=false;comparing=false}
            } else {
                Button("Comparer les deux extraits",systemImage:"arrow.left.arrow.right"){deck.stop();comparing=true}.buttonStyle(.bordered).disabled(mine==nil || reference==nil)
            }
        }.studyCard()
        .onDisappear{deck.stop();deck.loop=false}
        .task {
            if let slice {
                mine=try? await WaveClip.read(slice.url,range:slice.range)
                if !["omitted_word","added_word","skipped_passage"].contains(rule),let range=slice.word {word=try? await WaveClip.read(slice.url,range:range)}
            }
            loaded=true
        }.task(id:reload) {
            failed=false
            do {
                let url=try await AudioPlayer.shared.referenceFile(location.chapter,location.verse)
                reference=try await WaveClip.read(url)
            } catch {failed=true}
        }
    }
}
