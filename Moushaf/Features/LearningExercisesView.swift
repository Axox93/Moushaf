import SwiftUI

@MainActor struct LearningExercisesView:View {
    @Bindable var store:LearningProgramStore
    @State private var kind:LearningExerciseKind = .next
    @State private var question:LearningExercise?
    @State private var cue=""
    @State private var session=false
    @State private var presentedDraft:LearningDraft?
    var body:some View {
        ScrollView {
            VStack(alignment:.leading,spacing:22) {
                Picker("Exercice",selection:$kind) { ForEach(LearningExerciseKind.allCases) { Text($0.rawValue).tag($0) } }
                Text("Les exercices portent sur les versets entièrement acquis. Les indices et l’autoévaluation sont conservés comme une révision, sans ajouter de nouveaux acquis.").font(.subheadline).foregroundStyle(.secondary)
                if let question {
                    Text(instruction).font(.title2.bold())
                    if !cue.isEmpty { Text(cue).font(.system(size:27)).frame(maxWidth:.infinity,alignment:.trailing).environment(\.layoutDirection,.rightToLeft) }
                    if question.cueReference==nil { Text(question.passage.label) }
                    Button("Réciter ma réponse",systemImage:"mic") {
                        store.begin(.sabqi,passage:question.passage)
                        if var draft=store.archive.draft { draft.stage=2;draft.mask=question.mask;store.update(draft) }
                        presentedDraft=store.archive.draft;session=presentedDraft != nil
                    }.buttonStyle(.borderedProminent).tint(Palette.brand)
                    Button("Autre passage") { choose() }
                } else {
                    ContentUnavailableView("Pas encore de passage éligible",systemImage:"book",description:Text("Apprenez ou déclarez vos acquis, puis revenez ici. L’enchaînement demande deux versets consécutifs acquis."))
                }
            }.padding(20)
        }.background(Palette.ivory).navigationTitle("Mes exercices")
        .task { await store.prepare();choose() }
        .onChange(of:kind) { _,_ in choose() }
        .fullScreenCover(isPresented:$session) { if let draft=presentedDraft { LearningSessionView(draft:draft) } }
    }
    private var instruction:String {
        switch kind { case .next:"Quel verset vient ensuite ?";case .previous:"Quel verset précède celui-ci ?";case .complete:"Complétez les mots masqués";case .random:"Récitez ce passage de mémoire";case .chain:"Enchaînez ces deux versets" }
    }
    private func choose() {
        question=LearningExercise.choices(kind:kind,words:store.words,learned:store.learned).randomElement();cue=""
        guard let reference=question?.cueReference else { return }
        let parts=reference.split(separator:":").compactMap { Int($0) }
        Task {
            let text=(try? await OfflineLibrary.shared.verse(chapter:parts[0],verse:parts[1]))?.text ?? ""
            if question?.cueReference==reference { cue=text }
        }
    }
}
