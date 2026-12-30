import SwiftUI
import Charts
import SwiftData

@MainActor struct MemoryTestEntry:View {
    let store:LearningProgramStore
    var body:some View {
        NavigationLink {MemoryTestSetup(store:store)} label:{
            HStack(spacing:12) {
                Image(systemName:"graduationcap.fill").font(.system(size:20))
                VStack(alignment:.leading,spacing:3) {
                    Text("Tester ma mémorisation").font(.system(size:14,weight:.semibold))
                    Text("Sur mes passages appris").font(.system(size:11)).foregroundStyle(.secondary)
                }
                Spacer();Image(systemName:"chevron.right").font(.caption)
            }.padding(13).background(Palette.surface,in:RoundedRectangle(cornerRadius:15))
        }.buttonStyle(.plain).foregroundStyle(Palette.burgundy).accessibilityIdentifier("memory-test-entry")
    }
}
@MainActor struct MemoryTestSetup:View {
    @Bindable var store:LearningProgramStore
    @Query private var annotations:[Annotation]
    private var revisionKey:String {
        guard scope == .microphone else{return ""}
        return annotations.map{$0.id.uuidString+String($0.modified.timeIntervalSince1970)+String($0.corrected)+String($0.highlighted)}.joined()
    }
    static func manualErrors(_ items:[Annotation],words:[LearningWord])->Set<String>{
        let notes=items.filter{$0.category==0 && $0.highlighted && !$0.corrected}
        guard !notes.isEmpty else{return []}
        let positions=Dictionary(words.enumerated().map{($0.element.id,$0.offset)},uniquingKeysWith:min)
        var ids=Set<String>()
        for note in notes {
            guard let start=positions[note.startID],let end=positions[note.endID] else{continue}
            let excluded=Set(note.excludedWordIDs)
            for w in words[min(start,end)...max(start,end)] where !excluded.contains(w.id){ids.insert(w.id)}
        }
        return ids
    }
    @State private var scope:MemoryTestScope = .all
    @State private var length:MemoryTestLength = .three
    @State private var count=10
    @State private var custom:Set<String>=[]
    @State private var pool=MemoryQuestionPool(words:[],archive:LearningArchive(),scope:.all,length:.three)
    @State private var session:MemoryTestSession?
    private var fingerprint:String {revisionKey+"\(store.revision)-\(store.words.count)-\(scope.rawValue)-\(length.rawValue)-\(custom.sorted().joined(separator:","))"}
    var body:some View {
        ScrollView {VStack(alignment:.leading,spacing:16) {
            HStack {Text("Configure ton test").font(.headline);Spacer();NavigationLink {TestFeedbackSettings()} label:{Image(systemName:"slider.horizontal.3")}.accessibilityLabel("Réglages du test")}
            VStack(alignment:.leading,spacing:10) {
                Text("Parties à tester").font(.subheadline.bold())
                ForEach(MemoryTestScope.allCases) {value in
                    Button {scope=value} label:{HStack {
                        Image(systemName:scope==value ? "checkmark.circle.fill" : "circle")
                        Text(value.rawValue).font(.system(size:13));Spacer()
                    }.padding(9).background(scope==value ? Palette.burgundy.opacity(0.06) : .clear,in:RoundedRectangle(cornerRadius:10))}
                }
                if scope == .microphone {
                    let pages=Set(pool.candidates.flatMap{$0.target.map(\.page)})
                    Text("\(pages.count) page(s) disponible(s) · Deux erreurs au micro, un oubli ou un surlignage « Erreur » encore à corriger.").font(.caption).foregroundStyle(.secondary)
                }
                if scope == .custom {NavigationLink("Choisir mes versets") {MemoryCustomSelection(store:store,selected:$custom)}.font(.subheadline)}
            }.studyCard()
            VStack(alignment:.leading,spacing:12) {
                Text("Nombre de questions").font(.subheadline.bold())
                Picker("Questions",selection:$count) {ForEach([5,10,20],id:\.self) {Text("\($0)").tag($0)}}.pickerStyle(.segmented).accessibilityIdentifier("memory-question-count")
            }.studyCard()
            VStack(alignment:.leading,spacing:8) {
                Text("Suite à réciter").font(.subheadline.bold())
                ForEach(MemoryTestLength.allCases) {value in
                    Button {length=value} label:{HStack {Image(systemName:length==value ? "checkmark.circle.fill" : "circle");Text(value.title).font(.system(size:13));Spacer()}.padding(8)}
                }
                Text("Après le verset proposé. Seuls tes versets entièrement appris sont utilisés.").font(.caption).foregroundStyle(.secondary)
            }.studyCard()
            if pool.candidates.isEmpty {Text("Aucun départ disponible pour ces réglages. Choisis une autre sélection ou une suite plus courte.").font(.caption).foregroundStyle(.secondary)}
            else if pool.candidates.count<count {Text("Certains départs seront répétés, car ta sélection contient \(pool.candidates.count) départ(s).").font(.caption).foregroundStyle(.secondary)}
            Button("Commencer le test",systemImage:"play.fill") {session = .init(questions:pool.questions(count:count))}.buttonStyle(StudyPrimaryButton()).disabled(pool.candidates.isEmpty).accessibilityIdentifier("memory-test-start")
        }.padding(18)}.background(Palette.ivory).navigationTitle("Test de mémorisation").navigationBarTitleDisplayMode(.inline).tint(Palette.burgundy)
        .task(id:fingerprint) {
            await store.prepare()
            let catalogue=(try? await CorpusRepository.shared.learningWords()) ?? store.words
            guard !Task.isCancelled else {return}
            pool=MemoryQuestionPool(words:catalogue,archive:store.archive,scope:scope,length:length,custom:custom,manual:scope == .microphone ? Self.manualErrors(annotations,words:catalogue) : [],now:store.clock.now(),calendar:store.clock.calendar)
        }
        .fullScreenCover(item:$session) {target in MemoryTestRunner(store:store,questions:target.questions)}
    }
}
struct MemoryTestSession:Identifiable {let id=UUID();let questions:[MemoryTestQuestion]}

@MainActor private struct MemoryCustomSelection:View {
    let store:LearningProgramStore
    @Binding var selected:Set<String>
    private var verses:[Int:[String]] {
        let known=StudyWordIndex(store.archive).known
        let groups=Dictionary(grouping:store.words,by:{"\($0.chapter):\($0.verse)"})
        let keys=groups.filter {$0.value.allSatisfy {known.contains($0.id)}}.keys
        return Dictionary(grouping:keys,by:{Int($0.split(separator:":")[0]) ?? 1})
    }
    var body:some View {
        List {ForEach(verses.keys.sorted(),id:\.self) {chapter in
            let refs=(verses[chapter] ?? []).sorted {(Int($0.split(separator:":")[1]) ?? 0) < (Int($1.split(separator:":")[1]) ?? 0)}
            DisclosureGroup {
                Button("Toute cette sourate apprise") {
                    if Set(refs).isSubset(of:selected) {selected.subtract(refs)} else {selected.formUnion(refs)}
                }
                ForEach(refs,id:\.self) {ref in Button {
                    if selected.contains(ref) {selected.remove(ref)} else {selected.insert(ref)}
                } label:{HStack {Text("Verset \(ref.split(separator:":")[1])");Spacer();Image(systemName:selected.contains(ref) ? "checkmark.circle.fill" : "circle")}}}
            } label:{Text(ChapterNames.name(chapter)).font(.subheadline)}
        }}.navigationTitle("Mes versets appris").navigationBarTitleDisplayMode(.inline).tint(Palette.burgundy)
    }
}

@MainActor struct MemoryTestResultView:View {
    let result:MemoryTestResult
    let store:LearningProgramStore
    var finish:(()->Void)?=nil
    @State private var retry:MemoryTestSession?
    var body:some View {
        ScrollView {VStack(alignment:.leading,spacing:16) {
            VStack(spacing:5) {
                Text(result.percent.map {"\($0) %"} ?? "—").font(.system(size:36,weight:.semibold)).foregroundStyle(Palette.gold)
                Text("Sans faute").font(.subheadline)
                Text(result.finished ? "Test terminé" : "Test interrompu").font(.caption)
            }.frame(maxWidth:.infinity).padding(18).background(Palette.brand,in:RoundedRectangle(cornerRadius:18)).foregroundStyle(.white)
            HStack {
                metric(result.clean,"Sans faute",.green)
                metric(result.aided,"Avec aide ou tolérance",.orange)
                metric(result.failed,"À retravailler",.red)
            }
            Text("\(result.answers.flatMap(\.faults).filter {!$0.provisional}.count) fautes confirmées · \(result.answers.filter(\.usedHint).count) avec indice · \(result.answers.filter(\.skipped).count) passées").font(.caption)
            if result.uncertain>0 {Text("\(result.uncertain) question(s) à vérifier, exclue(s) du score.").font(.caption).foregroundStyle(.orange)}
            if let percent=result.assistedPercent {Text("\(percent) % avec les réponses aidées · \(result.assessed) question(s) évaluée(s).").font(.caption).foregroundStyle(.secondary)}
            Text("Détail des questions").font(.headline)
            ForEach(Array(result.answers.enumerated()),id:\.element.id) {index,answer in
                NavigationLink {
                    MemoryAnswerDetail(answer:answer,store:store)
                } label:{
                    HStack {Image(systemName:answer.grade == .clean ? "checkmark.circle.fill" : "exclamationmark.circle");VStack(alignment:.leading,spacing:3) {Text("Q\(index+1) · \(answer.question.title)").font(.system(size:13,weight:.semibold));Text(answer.grade.rawValue).font(.caption).foregroundStyle(.secondary)};Spacer();Image(systemName:"chevron.right").font(.caption)}.padding(10).background(Palette.surface,in:RoundedRectangle(cornerRadius:12))
                }.buttonStyle(.plain)
            }
            if result.answers.contains(where:{$0.grade != .clean}) {
                Button("Retravailler mes erreurs",systemImage:"book") {
                    retry = .init(questions:result.answers.filter {$0.grade != .clean}.map {MemoryTestQuestion(prompt:$0.question.prompt,target:$0.question.target)})
                }.buttonStyle(StudyPrimaryButton())
            }
            if let finish {Button("Terminer",action:finish).buttonStyle(.bordered).frame(maxWidth:.infinity)}
        }.padding(18)}.background(Palette.ivory).navigationTitle("Résultat du test").navigationBarTitleDisplayMode(.inline)
        .fullScreenCover(item:$retry) {session in MemoryTestRunner(store:store,questions:session.questions)}
    }
    private func metric(_ value:Int,_ label:String,_ color:Color)->some View {
        VStack(spacing:5) {Text("\(value)").font(.title3.bold()).foregroundStyle(color);Text(label).font(.system(size:10)).multilineTextAlignment(.center)}.frame(maxWidth:.infinity,minHeight:65).background(Palette.surface,in:RoundedRectangle(cornerRadius:12))
    }
}
@MainActor private struct MemoryAnswerDetail:View {
    let answer:MemoryTestAnswer
    let store:LearningProgramStore
    @State private var retry:MemoryTestSession?
    var body:some View {
        List {
            Section {Text(answer.question.title);Text(answer.grade.rawValue);if answer.usedHint {Text("Indice utilisé")};if answer.selfCorrected {Text("Reprise après un signalement")};if answer.skipped {Text("Question passée")}}
            Section("Signalements") {
                if answer.faults.isEmpty {Text(answer.grade == .unverified ? "Le moteur n’a pas confirmé toute la récitation." : "Aucun signalement enregistré.")}
                ForEach(answer.faults) {fault in VStack(alignment:.leading,spacing:4) {Text(fault.label);Text(fault.wordID).font(.caption).foregroundStyle(.secondary)}}
            }
            Button("Réciter à nouveau") {retry = .init(questions:[.init(prompt:answer.question.prompt,target:answer.question.target)])}
        }.navigationTitle("Détail de la question").navigationBarTitleDisplayMode(.inline)
        .fullScreenCover(item:$retry) {session in MemoryTestRunner(store:store,questions:session.questions)}
    }
}
@MainActor struct MemoryTestHistoryView:View {
    @Bindable var store:LearningProgramStore
    private var tests:[MemoryTestResult] {(store.archive.memoryTests ?? []).filter {$0.profileID==store.archive.profileID}.sorted {$0.completed>$1.completed}}
    var body:some View {
        ScrollView {VStack(alignment:.leading,spacing:16) {
            if tests.isEmpty {ContentUnavailableView("Aucun test enregistré",systemImage:"graduationcap",description:Text("Commence un test depuis Programme."))}
            else {
                Text("Évolution").font(.headline)
                Chart(tests.reversed().suffix(20).filter {$0.percent != nil}) {test in
                    LineMark(x:.value("Date",test.completed),y:.value("Sans faute",test.percent ?? 0)).foregroundStyle(Palette.burgundy)
                    PointMark(x:.value("Date",test.completed),y:.value("Sans faute",test.percent ?? 0)).foregroundStyle(Palette.gold)
                }.chartYScale(domain:0...100).frame(height:130).padding(12).background(Palette.surface,in:RoundedRectangle(cornerRadius:15))
                Text("Historique").font(.headline)
                ForEach(tests) {test in NavigationLink {MemoryTestResultView(result:test,store:store)} label:{
                    HStack {VStack(alignment:.leading,spacing:3) {Text(test.completed,format:.dateTime.day().month().hour().minute());Text("\(test.answers.count) / \(test.requested) questions\(test.finished ? "" : " · interrompu")").font(.caption).foregroundStyle(.secondary)};Spacer();Text(test.percent.map {"\($0) %"} ?? "À vérifier").font(.subheadline.bold());Image(systemName:"chevron.right").font(.caption)}.padding(12).background(Palette.surface,in:RoundedRectangle(cornerRadius:12))
                }.buttonStyle(.plain)}
            }
        }.padding(18)}.background(Palette.ivory).navigationTitle("Tests de mémorisation").navigationBarTitleDisplayMode(.inline)
    }
}
