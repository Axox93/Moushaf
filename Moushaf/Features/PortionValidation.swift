import SwiftUI

enum PortionPlanner {
    static func select(_ words:[LearningWord],mode:Int,end:String?,done:Set<String>)->[LearningWord] {
        var seen=Set<String>()
        let refs=words.map(\.verseRef).filter {seen.insert($0).inserted}
        let count=mode==1 ? (refs.count+1)/2 : mode==2 ? (refs.firstIndex(of:end ?? "").map {$0+1} ?? 0):refs.count
        let permitted=Set(refs.prefix(count))
        return words.filter {permitted.contains($0.verseRef) && !done.contains($0.id)}
    }
}
@MainActor struct PortionValidation:View {
    let page:Int
    let assignment:StudySessionDestination?
    let seconds:Double
    let through:String?
    let review:Bool
    let saved:(LearningWord?)->Void
    @Environment(\.dismiss) private var dismiss
    @State private var store=LearningProgramStore.shared
    @State private var isReview=false
    @State private var portion=0
    @State private var rating:Int?
    @State private var end=""
    @State private var more=false
    @State private var error:String?
    @State private var token=UUID()
    @State private var busy=false
    private var scope:[LearningWord] {
        if let assignment,(assignment.block != .sabaq)==isReview,assignment.words.contains(where:{$0.page==page}) {return assignment.words}
        return store.words.filter {$0.page==page}
    }
    private var done:Set<String> {
        let ids=store.planningCompleted(on:store.clock.now(),review:isReview)
        return scope.allSatisfy {ids.contains($0.id)} ? [] : ids
    }
    private var words:[LearningWord] {scope.filter {$0.page==page}}
    private var selected:[LearningWord] {PortionPlanner.select(words,mode:portion,end:end,done:done)}
    private var verses:[LearningWord] {
        var seen=Set<String>()
        return words.filter {seen.insert($0.verseRef).inserted}
    }
    private var button:String {
        let list=selected
        guard let a=list.first,let b=list.last else {return "Portion déjà validée"}
        if a.chapter != b.chapter {return "Valider de \(a.verseRef) à \(b.verseRef)"}
        let numbers=Set(list.map(\.verse))
        if numbers.count != b.verse-a.verse+1 {return "Valider \(numbers.count) versets restants"}
        return a.verse==b.verse ? "Valider le verset \(a.verse)":"Valider les versets \(a.verse) à \(b.verse)"
    }
    var body:some View {
        NavigationStack {
            ScrollView {VStack(alignment:.leading,spacing:14) {
                Text("Valider la page \(page)").studyHeading()
                HStack {
                    ForEach([false,true],id:\.self) {v in
                        Button {isReview=v;if !verses.contains(where:{$0.verseRef==end}) {end=verses.last?.verseRef ?? ""}} label:{
                            Text(v ? "Révision":"Apprentissage").font(.subheadline.bold()).frame(maxWidth:.infinity,minHeight:38).background(v==isReview ? Palette.brand.opacity(0.16):Palette.surface,in:Capsule())
                        }.accessibilityIdentifier(v ? "validation-choose-review":"validation-choose-learning")
                    }
                }
                Text("Portion terminée").font(.caption.bold())
                VStack(spacing:4) {
                    ForEach(0..<3,id:\.self) {i in
                        Button {portion=i} label:{
                            HStack {
                                Label(["Page complète","Première moitié","Jusqu’au verset…"][i],systemImage:["doc","rectangle.tophalf.filled","text.line.last.and.arrowtriangle.forward"][i])
                                Spacer();Image(systemName:portion==i ? "checkmark":"circle")
                            }.font(.subheadline).padding(10).background(Palette.brand.opacity(portion==i ? 0.12:0),in:Capsule())
                        }
                    }
                    if portion==2 {
                        Picker("Dernier verset",selection:$end) {ForEach(verses,id:\.id){w in Text("\(ChapterNames.name(w.chapter)) · \(w.verse)").tag(w.verseRef)}}
                    }
                }.studyCard()
                Text("Maîtrise · facultative").font(.caption.bold())
                HStack {ForEach(0..<3,id:\.self) {i in
                    Button {rating=rating==i ? nil:i} label:{
                        Text(["À revoir","Assez bien","Fluide"][i]).font(.caption.bold()).frame(maxWidth:.infinity,minHeight:40).background(rating==i ? Palette.brand.opacity(0.18):Palette.surface,in:Capsule())
                    }
                }}
                if let error {Text(error).foregroundStyle(.red)}
                Button("Plusieurs pages ou sélection libre"){more=true}.font(.caption)
            }.padding()}
            .safeAreaInset(edge:.bottom) {
                Button(button,action:validate).buttonStyle(StudyPrimaryButton()).disabled(selected.isEmpty || busy).padding(.horizontal).accessibilityIdentifier("study-session-save")
            }.background(Palette.ivory)
            .sheet(isPresented:$more) {ManualValidationSheet(kind:isReview ? .review:.learning,page:page,reference:through,assignment:nil,activeSeconds:seconds,onSaved:{saved(nil)})}
        }.presentationDetents([.height(540),.large]).presentationDragIndicator(.visible).tint(Palette.burgundy)
        .task {
            await store.prepare()
            isReview=assignment.map {$0.block != .sabaq} ?? review
            end=through ?? verses.last?.verseRef ?? ""
            if through != nil {portion=2}
        }
    }
    private func validate() {
        guard !busy,!selected.isEmpty else {return}
        busy=true
        let ids=Set(selected.map(\.id)),allDone=done.union(ids)
        let block:LearningBlock=isReview ? (assignment?.block == .sabqi ? .sabqi:.manzil):.sabaq
        do {
            try store.validateManual(wordIDs:ids,block:block,assessment:rating==0 ? .hesitant : rating==2 ? .fluent:.good,activeSeconds:seconds,id:token,unrated:rating==nil,scheduled:assignment?.scheduledDate)
            let next=scope.first {$0.page>=page && !allDone.contains($0.id)} ?? scope.first {!allDone.contains($0.id)}
            saved(next)
        } catch {busy=false;self.error=error.localizedDescription}
    }
}
