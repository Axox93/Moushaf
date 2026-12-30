import SwiftUI

@MainActor struct ErrorsScreen:View {
    var open:(Int,String?)->Void={_,_ in}
    @State private var store=LearningProgramStore.shared
    @State private var filter="À revoir"
    @State private var sort="Fréquence"
    @State private var practice=false
    private var signals:[LearningPersonalError] {store.archive.errors.filter {$0.profileID==store.archive.profileID}}
    @State private var targets=[LearningWord]()
    private var pending:[LearningPersonalError] {signals.filter {$0.status == .unchecked}}
    private var filtered:[LearningPersonalError] {
        let matching=signals.filter {filter=="À revoir" ? $0.status == .unchecked : filter=="Corrigées" ? $0.status == .success : $0.status == .falseAlarm}
        let rows=Dictionary(grouping:matching,by:\.wordID).values.compactMap {group->LearningPersonalError? in
            guard var row=group.first(where:{$0.status == .unchecked}) ?? group.first else {return nil}
            row.dates=group.flatMap(\.dates).sorted();row.corrections=group.flatMap(\.corrections).sorted();return row
        }
        let values=rows
        return values.sorted {a,b in switch sort {case "Fréquence":return a.dates.count != b.dates.count ? a.dates.count>b.dates.count : a.wordID<b.wordID;case "Sourate":return (a.chapter,a.verse,a.wordID)<(b.chapter,b.verse,b.wordID);default:return (a.dates.max() ?? .distantPast)>(b.dates.max() ?? .distantPast)}}
    }
    var body:some View {
        ScrollView {VStack(spacing:16) {
            let groups=Dictionary(grouping:pending,by:\.wordID)
            HStack {
                VStack(alignment:.leading,spacing:9) {
                    Text("\(groups.count) à revoir").font(.system(size:25,weight:.bold,design:.serif))
                    Text("\(groups.values.filter {$0.flatMap(\.dates).count>1}.count) récurrentes")
                }
                Spacer()
                Image(systemName:"book").font(.largeTitle).foregroundStyle(.orange)
            }.padding(20).foregroundStyle(.white).background(Palette.brand,in:RoundedRectangle(cornerRadius:18))
            WeeklyFaults(signals:signals)
            if !pending.isEmpty {
                Button("Séance ciblée · 5 min",systemImage:"play.fill") {
                    let refs=Dictionary(grouping:pending,by:\.reference).sorted {a,b in
                        let x=a.value.flatMap(\.dates).count,y=b.value.flatMap(\.dates).count
                        return x==y ? a.key<b.key : x>y
                    }.map(\.key)
                    let verses=Dictionary(grouping:store.words,by:{"\($0.chapter):\($0.verse)"})
                    targets=refs.flatMap {verses[$0] ?? []}
                    practice = !targets.isEmpty
                }.buttonStyle(StudyPrimaryButton())
            }
            HStack {Picker("État",selection:$filter) {ForEach(["À revoir","Corrigées","Fausses alertes"],id:\.self) {Text($0)}}.pickerStyle(.segmented)}
            HStack {Text(filter=="À revoir" ? "À travailler en priorité" : filter).font(.headline);Spacer();Menu {Picker("Trier",selection:$sort) {ForEach(["Plus récents","Fréquence","Sourate"],id:\.self) {Text($0)}}} label:{Label(sort,systemImage:"arrow.up.arrow.down").font(.caption)}}
            if filtered.isEmpty {ContentUnavailableView("Aucun signalement",systemImage:"checkmark.seal",description:Text("Les mots signalés pendant ta récitation apparaîtront ici."))}
            ForEach(filtered) {signal in NavigationLink {SignalDetailView(signalID:signal.id,open:open)} label:{SignalRow(signal:signal)}.buttonStyle(.plain)}

            NavigationLink {NotesView(reviewOnly:false,open:{open($0,nil)},openPosition:open,errorsOnly:true)} label:{Label("Mes annotations à revoir",systemImage:"pencil.line").frame(maxWidth:.infinity,alignment:.leading).studyCard()}
        }.padding(18)}.background(Palette.ivory).navigationTitle("Mes erreurs").navigationBarTitleDisplayMode(.inline)
        .task {await store.prepare()}
        .fullScreenCover(isPresented:$practice) {VersePracticeSession(words:targets,title:"Séance ciblée",timed:true)}
    }
    private var practiceWords:[LearningWord] {let refs=Set(signals.filter {$0.status == .unchecked}.map(\.reference));return store.words.filter {refs.contains("\($0.chapter):\($0.verse)")}}
}
@MainActor struct SignalRow:View {
    let signal:LearningPersonalError
    var body:some View {HStack(spacing:12) {VStack(alignment:.leading,spacing:6) {Text("\(ChapterNames.name(signal.chapter)) · verset \(signal.verse)").font(.subheadline.bold());Text(FrenchTranslation.word(signal.wordID) ?? signal.reference).font(.caption).foregroundStyle(.secondary);Text("\(signal.dates.count) signalement\(signal.dates.count==1 ? "" : "s")").font(.caption.bold()).padding(.horizontal,8).padding(.vertical,3).background(.orange.opacity(0.18),in:Capsule());Text(signal.category).font(.caption.bold());Text(signal.status.rawValue).font(.caption2).foregroundStyle(signal.status == .unchecked ? .orange : .secondary)};Spacer();TajwidWord(id:signal.wordID,size:35);Image(systemName:"chevron.right").font(.caption)}.foregroundStyle(Palette.burgundy).studyCard()}
}
@MainActor struct SignalDetailView:View {
    let signalID:UUID
    var open:(Int,String?)->Void
    @State private var store=LearningProgramStore.shared
    @StateObject private var playback=PersonalRecitationPlayback()
    @State private var practice=false
    private var signal:LearningPersonalError? {store.archive.errors.first {$0.id==signalID}}
    var body:some View {
        ScrollView {if let signal {VStack(alignment:.leading,spacing:16) {
            Text("\(ChapterNames.name(signal.chapter)) · \(signal.reference)").font(.subheadline).foregroundStyle(.secondary).frame(maxWidth:.infinity)
            VStack(spacing:12) {TajwidWord(id:signal.wordID,size:58);Text(FrenchTranslation.word(signal.wordID) ?? "").font(.title3);Text("Mot attendu").font(.caption).foregroundStyle(.secondary);Text(signal.status.rawValue).font(.caption.bold()).padding(8).background(.orange.opacity(0.15),in:Capsule())}.frame(maxWidth:.infinity).studyCard()
            VStack(alignment:.leading,spacing:8) {Label(signal.category,systemImage:"mic").font(.headline);if let date=signal.dates.max() {Text(date.formatted(date:.abbreviated,time:.shortened)).font(.subheadline).foregroundStyle(.secondary)};Text("\(signal.dates.count) signalement(s)").font(.caption)}.frame(maxWidth:.infinity,alignment:.leading).studyCard()
            if let file=signal.recordingFile {Button("Écouter ma récitation",systemImage:"play.circle.fill") {Task {await playback.play(file)}}.studyCard()}
            if let error=playback.error {Text(error).font(.caption).foregroundStyle(.red)}
            Button("Écouter le réciteur",systemImage:"headphones") {Task {await AudioPlayer.shared.playVerse(chapter:signal.chapter,verse:signal.verse)}}.studyCard()
            if let error=AudioPlayer.shared.error {Text(error).font(.caption).foregroundStyle(.red)}
            Button("Réciter le verset",systemImage:"mic.fill") {practice=true}.buttonStyle(StudyPrimaryButton())
            Button("Relire dans le Moushaf",systemImage:"book") {open(signal.page,signal.wordID)}.frame(maxWidth:.infinity).padding(14).overlay(RoundedRectangle(cornerRadius:15).stroke(Palette.burgundy))
            Button("Signaler une fausse alerte") {store.markFalseAlarm(signalID)}.frame(maxWidth:.infinity).padding(8)
            let related=store.archive.errors.filter {$0.profileID==signal.profileID && $0.wordID==signal.wordID && $0.id != signal.id}
            if !related.isEmpty {VStack(alignment:.leading,spacing:12) {Text("Autres signalements de ce mot").font(.headline);ForEach(related) {item in NavigationLink {SignalDetailView(signalID:item.id,open:open)} label:{VStack(alignment:.leading,spacing:4) {Text(item.category).font(.subheadline);Text(item.status.rawValue).font(.caption).foregroundStyle(.secondary)}}}}.studyCard()}
            if !signal.corrections.isEmpty {VStack(alignment:.leading,spacing:8) {Text("Historique des corrections").font(.headline);ForEach(Array(signal.corrections.enumerated()),id:\.offset) {_,date in Text(date.formatted(date:.abbreviated,time:.shortened)).font(.caption)};if signal.manualCorrection==true {Text("Auto-évaluation enregistrée").font(.caption).foregroundStyle(.secondary)}}.studyCard()}
        }.padding(18)}}.background(Palette.ivory).navigationTitle("Détail du signalement").navigationBarTitleDisplayMode(.inline)
        .onDisappear {playback.stop()}
        .fullScreenCover(isPresented:$practice) {if let signal {VersePracticeSession(words:store.words.filter {$0.chapter==signal.chapter && $0.verse==signal.verse},title:"Réciter le verset")}}
    }
}

/// The session never declares a correction from a button press: verification uses
/// the recorded take's observed canonical words and faults, then advances explicitly.
@MainActor struct VersePracticeSession:View {
    let words:[LearningWord]
    let title:String
    var block:LearningBlock?=nil
    var timed=false
    @State private var deadline=Date().addingTimeInterval(300)
    @State private var finished=false
    @Environment(\.dismiss) private var dismiss
    @State private var store=LearningProgramStore.shared
    @State private var voice=RecitationController()
    @State private var index=0
    @State private var verseText=""
    @State private var assessment:ManualAssessment = .fluent
    @State private var message:String?
    @State private var saving=false
    @State private var validationID=UUID()
    @State private var priorTakeID:String?
    @State private var countedTakes:Set<String>=[]
    @State private var practiceSeconds:Double=0
    private var references:[String] {var seen:Set<String>=[];return words.map {"\($0.chapter):\($0.verse)"}.filter {seen.insert($0).inserted}}
    private var current:[LearningWord] {guard references.indices.contains(index) else {return []};return words.filter {"\($0.chapter):\($0.verse)"==references[index]}}
    private var passage:RecitationPassage? {guard let first=current.first else {return nil};return .init(chapter:first.chapter,firstVerse:first.verse,lastVerse:first.verse)}
    private func countTake() {if let take=voice.lastTake,countedTakes.insert(take.id).inserted {practiceSeconds+=take.seconds}}
    private var verified:Bool {guard let take=voice.lastTake,!current.isEmpty else {return false};let ids=Set(current.map(\.id));return ids.isSubset(of:take.words) && !take.faults.contains {ids.contains($0.location.wordID)}}
    var body:some View {
        NavigationStack {ScrollView {VStack(alignment:.leading,spacing:20) {
            if timed && !finished {Text(deadline,style:.timer).font(.headline.monospacedDigit())}
            if finished {Text("Séance terminée").studyHeading();Button("Fermer") {dismiss()}.buttonStyle(StudyPrimaryButton())}
            else if let first=current.first {
                Text("\(ChapterNames.name(first.chapter)) · verset \(first.verse)").studyHeading()
                Text("\(index+1) / \(references.count) · p. \(first.page)").font(.caption).foregroundStyle(.secondary)
                ProgressView(value:Double(index+1),total:Double(max(1,references.count))).tint(Palette.burgundy)
                ArabicExcerpt(reference:"\(first.chapter):\(first.verse)",selected:[],size:34).studyCard()
                Button("1. Écouter le verset",systemImage:"headphones") {Task {await AudioPlayer.shared.playVerse(chapter:first.chapter,verse:first.verse)}}.buttonStyle(.bordered)
                Text("2. Réciter au microphone").font(.headline)
                VoiceDock(voice:voice,passage:passage,allowedWordIDs:Set(current.map(\.id)))
                Button("Terminer et vérifier") {Task {await voice.stop()}}.buttonStyle(StudyPrimaryButton()).disabled(!voice.active)
                if let take=voice.lastTake,take.id != priorTakeID {Label(verified ? "Verset récité à nouveau avec succès" : "Passage à reprendre ou à vérifier",systemImage:verified ? "checkmark.circle" : "exclamationmark.circle").foregroundStyle(verified ? .green : .orange);Text("La vérification automatique reste une aide. Les signalements et leur historique sont conservés.").font(.caption).foregroundStyle(.secondary)}
                if let error=AudioPlayer.shared.error {Text(error).font(.caption).foregroundStyle(.red)}
                if index+1<references.count {Button("Passer au verset suivant",systemImage:"arrow.right") {Task {await voice.stop();priorTakeID=voice.lastTake?.id;index+=1}}.buttonStyle(.bordered).disabled(voice.active)}
                if index+1==references.count,let block {
                    Text("Évaluer la séance entière").font(.headline)
                    Picker("Évaluation",selection:$assessment) {ForEach(ManualAssessment.allCases) {Text($0.rawValue).tag($0)}}
                    Button("Valider \(block == .sabaq ? "mon apprentissage" : "ma révision")") {Task {await voice.stop();countTake();do {try store.validateManual(wordIDs:Set(words.map(\.id)),block:block,assessment:assessment,activeSeconds:practiceSeconds,id:validationID);saving=true;message="Validation enregistrée dans ton bilan."} catch {message=error.localizedDescription}}}.buttonStyle(StudyPrimaryButton()).disabled(saving)
                    Text("La validation est aussi possible sans microphone, selon ton auto-évaluation.").font(.caption).foregroundStyle(.secondary)
                }
                if let message {Text(message).font(.subheadline)}
            } else {ContentUnavailableView("Séance terminée",systemImage:"checkmark.circle")}
        }.padding(18)}.background(Palette.ivory).navigationTitle(title).navigationBarTitleDisplayMode(.inline).toolbar {Button("Fermer") {dismiss()}}
        .task(id:timed) {
            guard timed else {return}
            do {try await Task.sleep(for:.seconds(300))} catch {return}
            await voice.stop()
            AudioPlayer.shared.pause()
            finished=true
        }
        .onChange(of:voice.lastTake?.id) {_,_ in countTake()}
        .task(id:index) {verseText="";if let word=current.first,let verse=try? await OfflineLibrary.shared.verse(chapter:word.chapter,verse:word.verse) {verseText=verse.text}}
        .keepReading().onDisappear {AudioPlayer.shared.pause();Task {await voice.dispose()}}
        }
    }
}

private struct WeeklyFaults:View {
    let signals:[LearningPersonalError]
    var body:some View {
        let start=Calendar.current.dateInterval(of:.weekOfYear,for:Date())?.start ?? Date()
        let recent=signals.filter{$0.recognitionError != true}
        let groups=Dictionary(grouping:recent,by:\.category)
        let corrected=recent.filter{$0.corrected && ($0.corrections.max() ?? .distantPast)>=start}.count
        VStack(alignment:.leading,spacing:9){
            Text("Cette semaine").font(.headline)
            ForEach(groups.keys.sorted(),id:\.self){key in
                let n=groups[key]?.flatMap(\.dates).filter{$0>=start}.count ?? 0
                if n>0 {HStack{Text(key);Spacer();Text(String(n)).bold()}}
            }
            HStack{Text("Corrigées");Spacer();Text(String(corrected))}.foregroundStyle(.green)
        }.font(.caption).studyCard()
    }
}
