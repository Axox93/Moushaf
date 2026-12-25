import SwiftUI

@MainActor struct ProgressQuizView:View {
    @Bindable var store:LearningProgramStore
    let challenge:Bool
    @Environment(\.dismiss) private var dismiss
    @State private var questions:[Question]=[]
    @State private var index=0
    @State private var answer:Int?
    @State private var score=0
    @State private var resultID=UUID()
    @State private var saved=false
    @State private var error:String?
    struct Question {let reference:String;let text:String;let chapter:Int;let options:[Int]}
    var body:some View {
        NavigationStack {
            ScrollView {VStack(alignment:.leading,spacing:22) {
                if let error {Text(error).foregroundStyle(.red)}
                else if questions.isEmpty {ProgressView("Préparation des questions…")}
                else if index>=questions.count {
                    Text("Quiz terminé").font(.system(size:28,weight:.bold,design:.serif))
                    Text("\(score) bonnes réponses sur \(questions.count)").font(.title2.bold()).accessibilityIdentifier("progress-quiz-result")
                    if challenge {Text("Défi personnel : ton score est comparé au meilleur score précédent.").foregroundStyle(.secondary)}
                    Text("Ce quiz de repérage ne valide pas automatiquement la mémorisation.").font(.subheadline)
                    if let error=store.error {Text(error).foregroundStyle(.red)}
                    Button("Terminer") {dismiss()}.buttonStyle(.borderedProminent).tint(Palette.brand)
                } else {
                    let question=questions[index]
                    Text("Question \(index+1) sur \(questions.count)").font(.headline)
                    Text("À quelle sourate appartient ce verset ?").font(.system(size:25,weight:.bold,design:.serif))
                    Text(question.text).font(.custom("AmiriQuran-Regular",size:28)).frame(maxWidth:.infinity,alignment:.trailing).environment(\.layoutDirection,.rightToLeft).dashboardCard()
                    ForEach(question.options,id:\.self) {chapter in
                        Button {answer=chapter;if chapter==question.chapter {score+=1}} label:{HStack {Text(ChapterNames.name(chapter));Spacer();if let answer,chapter==question.chapter {Image(systemName:"checkmark.circle.fill")} else if answer==chapter {Image(systemName:"xmark.circle")}}.frame(maxWidth:.infinity,alignment:.leading).padding(18).background(Palette.surface,in:RoundedRectangle(cornerRadius:16))}.disabled(answer != nil).accessibilityIdentifier("quiz-option-\(chapter)")
                    }
                    if let answer {
                        Text(answer==question.chapter ? "Bonne réponse" : "Réponse : \(ChapterNames.name(question.chapter))").font(.headline)
                        Text("Référence : \(question.reference)").font(.caption)
                        if let french=FrenchTranslation.verse(question.reference) {Text(french).font(.subheadline)}
                        Button(index==questions.count-1 ? "Voir mon résultat" : "Question suivante") {
                            index+=1;self.answer=nil
                            if index==questions.count,!saved {store.saveQuiz(correct:score,total:questions.count,challenge:challenge,id:resultID);saved=true}
                        }.buttonStyle(.borderedProminent).tint(Palette.brand).accessibilityIdentifier("quiz-next")
                    }
                }
            }.padding(20)}.background(Palette.ivory).navigationTitle(challenge ? "Défi personnel" : "Questions du jour").navigationBarTitleDisplayMode(.inline).toolbar {Button("Fermer") {dismiss()}}
                .task {await load()}
        }.tint(Palette.burgundy).foregroundStyle(Palette.burgundy)
    }
    private func load()async {
        guard questions.isEmpty else {return}
        do {
            let navigation=try QuranNavigation.bundled()
            let day=Calendar.current.ordinality(of:.day,in:.era,for:Date()) ?? 1
            let base=challenge ? Int.random(in:0..<114) : day%114
            var prepared:[Question]=[]
            for offset in 0..<5 {
                let chapter=(base+offset*23)%114+1
                let count=navigation.chapter(chapter)?.verseCount ?? 1
                let verse=(day+offset*7)%count+1
                guard let text=try await OfflineLibrary.shared.verse(chapter:chapter,verse:verse)?.text else {continue}
                var options=[chapter,(chapter+16)%114+1,(chapter+40)%114+1,(chapter+68)%114+1]
                options.shuffle()
                prepared.append(.init(reference:"\(chapter):\(verse)",text:text,chapter:chapter,options:options))
            }
            questions=prepared
            if prepared.isEmpty {error="Les ressources du quiz sont indisponibles."}
        } catch {self.error=error.localizedDescription}
    }
}
