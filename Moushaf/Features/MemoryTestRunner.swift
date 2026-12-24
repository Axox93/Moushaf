import SwiftUI

/// Uses the same local acoustic engine as the Moushaf. Missing evidence is never a pass.
@MainActor struct MemoryTestRunner:View {
    let store:LearningProgramStore
    let questions:[MemoryTestQuestion]
    @Environment(\.dismiss) private var dismiss
    @State private var voice=RecitationController()
    @State private var index=0
    @State private var answers:[MemoryTestAnswer]=[]
    @State private var result:MemoryTestResult?
    @State private var prompt=""
    @State private var rendered:[String:QuranWord]=[:]
    @State private var correct:Set<String>=[]
    @State private var visible:Set<String>=[]
    @State private var hinted:Set<String>=[]
    @State private var faults:[String:RecitationAlert]=[:]
    @State private var hint=false
    @State private var earlierFault=false
    @State private var unavailable=false
    @State private var busy=false
    @State private var closing=false
    @State private var message:String?
    @State private var segment=0
    @State private var endTask:Task<Void,Never>?
    @State private var generation=UUID()
    private var question:MemoryTestQuestion? {questions.indices.contains(index) ? questions[index] : nil}
    private var segments:[[LearningWord]] {
        guard let question else {return []}
        var groups:[[LearningWord]]=[]
        for word in question.target {
            if groups.last?.last?.chapter==word.chapter {groups[groups.count-1].append(word)} else {groups.append([word])}
        }
        return groups
    }
    var body:some View {
        NavigationStack {
            Group {
                if let result {MemoryTestResultView(result:result,store:store,finish:{dismiss()})}
                else {exercise}
            }.background(Palette.ivory).navigationTitle(result == nil ? "Test de mémorisation" : "Résultat du test").navigationBarTitleDisplayMode(.inline)
            .toolbar {ToolbarItem(placement:.topBarTrailing) {Button("Fermer") {closing=true}.font(.caption)}}
        }.tint(Palette.burgundy)
        .confirmationDialog("Terminer ce test ?",isPresented:$closing,titleVisibility:.visible) {
            Button("Enregistrer et terminer") {Task {await finishTest(finished:false)}}
            Button("Continuer",role:.cancel) {}
        }
        .task(id:index) {await loadQuestion()}
        .onChange(of:voice.location) {_,_ in updateEvidence()}
        .onChange(of:voice.alerts) {_,_ in updateEvidence()}
        .onChange(of:voice.state) {_,state in if state == .failed {unavailable=true;message=voice.error ?? "Le moteur vocal est indisponible. Cette réponse ne sera pas notée."}}
        .onDisappear {endTask?.cancel();generation=UUID();Task {await voice.dispose();AudioPlayer.shared.close()}}
    }
    private var exercise:some View {
        ScrollView {VStack(spacing:18) {
            Text("Question \(min(index+1,questions.count)) sur \(questions.count)").font(.caption).foregroundStyle(.secondary)
            ProgressView(value:Double(index),total:Double(max(1,questions.count))).tint(Palette.burgundy)
            VStack(spacing:12) {
                Label("Continue la récitation",systemImage:"book").font(.subheadline.bold())
                Text(prompt.isEmpty ? "Chargement du verset…" : prompt).font(.system(size:29)).multilineTextAlignment(.center).environment(\.layoutDirection,.rightToLeft)
                Text(question?.title ?? "").font(.caption).foregroundStyle(.secondary)
                Button("Écouter le verset",systemImage:"speaker.wave.2") {Task {await listen()}}.font(.caption).buttonStyle(.bordered).disabled(busy)
            }.frame(maxWidth:.infinity).studyCard()
            if let question {
                MemoryWordFlow {
                    ForEach(question.target,id:\.id) {word in targetWord(word)}
                }.frame(minHeight:110).padding(10).background(.white,in:RoundedRectangle(cornerRadius:15)).accessibilityIdentifier("memory-hidden-continuation")
            }
            Button {Task {await toggleMicrophone()}} label:{
                Image(systemName:voice.active ? "stop.fill" : "mic.fill").font(.system(size:30)).foregroundStyle(.white).frame(width:76,height:76).background(Palette.burgundy,in:Circle()).overlay(Circle().stroke(Palette.burgundy.opacity(0.13),lineWidth:10))
            }.disabled(busy).accessibilityLabel(voice.active ? "Mettre la récitation en pause" : "Réciter la suite").accessibilityIdentifier("memory-microphone")
            Text(voice.active ? voice.state.rawValue : "Récite la suite sans regarder").font(.caption).foregroundStyle(.secondary)
            if let message {Text(message).font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)}
            HStack {
                Button("Indice",systemImage:"lightbulb") {showHint()}.buttonStyle(.bordered)
                Spacer()
                Button("Passer",systemImage:"forward.end") {Task {await finishQuestion(skipped:true)}}.buttonStyle(.bordered)
            }.font(.caption).disabled(busy)
            Button("Terminer et vérifier") {Task {await finishQuestion(skipped:false)}}.font(.caption).disabled(busy)
            VStack(alignment:.leading,spacing:7) {
                Label("Mots reconnus",systemImage:"checkmark.circle.fill").foregroundStyle(.green)
                Label("Oubli détecté",systemImage:"exclamationmark.circle.fill").foregroundStyle(.orange)
                Label("Erreur détectée",systemImage:"xmark.circle.fill").foregroundStyle(.red)
                Text("Un signalement incertain reste à vérifier. Tu peux reprendre le passage pour te corriger.").foregroundStyle(.secondary)
            }.font(.system(size:11)).frame(maxWidth:.infinity,alignment:.leading).studyCard()
        }.padding(18)}
    }
    @ViewBuilder private func targetWord(_ word:LearningWord)->some View {
        let fault=faults.values.first {$0.location.wordID==word.id}
        let shown=visible.contains(word.id) || hinted.contains(word.id)
        let color:Color = fault == nil ? (visible.contains(word.id) ? .green : Palette.burgundy) : (fault?.rule=="omitted_word" || fault?.rule=="skipped_passage" ? .orange : .red)
        if let source=rendered[word.id] {
            ArabicWordLabel(word:source,size:27).opacity(shown ? 1 : 0)
                .padding(.horizontal,2).background(fault == nil ? Color.clear : color.opacity(0.14),in:RoundedRectangle(cornerRadius:4))
                .overlay(alignment:.bottom) {if fault != nil {Rectangle().fill(color).frame(height:2)}}
                .foregroundStyle(color).accessibilityHidden(!shown)
        }
    }
    private func loadQuestion()async {
        generation=UUID();endTask?.cancel();endTask=nil
        correct=[];visible=[];hinted=[];faults=[:];hint=false;earlierFault=false;unavailable=false;segment=0;message=nil;rendered=[:];prompt=""
        voice.location=nil;voice.alerts=[];voice.visiblePageStart=nil
        guard let question,let start=question.prompt.first else {return}
        let token=generation
        do {
            let verse=try await OfflineLibrary.shared.verse(chapter:start.chapter,verse:start.verse)
            guard token==generation,!Task.isCancelled else {return}
            prompt=verse?.text ?? ""
            let words=try await question.displayWords()
            guard token==generation,!Task.isCancelled else {return}
            rendered=Dictionary(uniqueKeysWithValues:words.map {($0.id,$0)})
            voice.allowedWordIDs=question.wordIDs
            await voice.prepareAhead()
        } catch {unavailable=true;message="Le passage n’a pas pu être chargé : \(error.localizedDescription)"}
    }
    private func currentPassage()->RecitationPassage? {
        guard segments.indices.contains(segment),let first=segments[segment].first,let last=segments[segment].last else {return nil}
        return .init(chapter:first.chapter,firstVerse:first.verse,lastVerse:last.verse,firstWord:first.position,lastWord:last.position)
    }
    private func toggleMicrophone()async {
        guard !busy else {return};busy=true;defer {busy=false}
        endTask?.cancel();endTask=nil
        if voice.active {await stopAndCollect();message="En pause. Tu peux reprendre et te corriger."}
        else {AudioPlayer.shared.close();await voice.start(passage:currentPassage());if voice.state == .failed {unavailable=true} else {unavailable=false};message=voice.error}
    }
    private func listen()async {
        guard let first=question?.prompt.first,!busy else {return}
        busy=true;endTask?.cancel();endTask=nil;await stopAndCollect()
        await AudioPlayer.shared.playVerse(chapter:first.chapter,verse:first.verse);busy=false
    }
    private func showHint() {
        guard let question else {return};hint=true
        if let next=question.target.first(where:{!visible.contains($0.id) && !hinted.contains($0.id)}) {
            hinted.formUnion(question.target.filter {$0.chapter==next.chapter && $0.verse==next.verse}.map(\.id))
        }
    }
    private func updateEvidence() {
        guard voice.active,let question,result==nil else {return}
        let recognized=voice.verifiedWordIDs.intersection(question.wordIDs)
        correct.formUnion(recognized);visible.formUnion(voice.readableWords.intersection(question.wordIDs))
        for alert in voice.alerts where question.wordIDs.contains(alert.location.wordID) {faults[alert.id]=alert;earlierFault=true}
        let activeIDs=Set(voice.alerts.map(\.id))
        faults=faults.filter {activeIDs.contains($0.key) || !recognized.contains($0.value.location.wordID)}
        let bad=Set(faults.values.map {$0.location.wordID});correct.subtract(bad);visible.subtract(bad)
        guard !busy,voice.active,segments.indices.contains(segment),let last=segments[segment].last else {return}
        endTask?.cancel();endTask=nil
        guard recognized.contains(last.id),voice.location?.wordID==last.id else {return}
        let token=generation
        endTask=Task {
            try? await Task.sleep(for:.milliseconds(1200))
            guard !Task.isCancelled,token==generation,!busy else {return}
            endTask=nil
            if segment+1<segments.count {
                busy=true;await stopAndCollect();segment+=1
                await voice.start(passage:currentPassage());busy=false
            } else {await finishQuestion(skipped:false)}
        }
    }
    private func stopAndCollect()async {
        let wasActive=voice.active
        await voice.stop()
        guard wasActive,let take=voice.lastTake,let question else {return}
        let recognized=take.words.intersection(question.wordIDs)
        let bad=Set(take.faults.map {$0.location.wordID})
        correct.formUnion(recognized.subtracting(bad));visible.formUnion(recognized.subtracting(bad))
        faults=faults.filter {!recognized.contains($0.value.location.wordID) || bad.contains($0.value.location.wordID)}
        for alert in take.faults where question.wordIDs.contains(alert.location.wordID) {faults[alert.id]=alert;earlierFault=true}
        correct.subtract(bad);visible.subtract(bad)
    }
    private func finishQuestion(skipped:Bool)async {
        guard !busy,let question,result==nil else {return};busy=true
        if answers.contains(where:{$0.question.id==question.id}) {await finishTest(finished:index+1==questions.count);busy=false;return}
        endTask?.cancel();endTask=nil
        await stopAndCollect();AudioPlayer.shared.close()
        let answer=MemoryTestAnswer.assess(question:question,correct:correct,faults:Array(faults.values),hint:hint,earlierFault:earlierFault,skipped:skipped,unavailable:unavailable)
        answers.append(answer)
        if index+1<questions.count {correct=[];visible=[];hinted=[];faults=[:];rendered=[:];prompt="";index+=1;busy=false}
        else {await finishTest(finished:true);busy=false}
    }
    private func finishTest(finished:Bool)async {
        endTask?.cancel();endTask=nil;generation=UUID();await voice.stop();AudioPlayer.shared.close()
        guard result==nil else {dismiss();return}
        guard !answers.isEmpty else {dismiss();return}
        let value=MemoryTestResult(id:UUID(),profileID:store.archive.profileID,completed:store.clock.now(),requested:questions.count,finished:finished,answers:answers)
        do {try store.saveMemoryTest(value);result=value}
        catch {message="Enregistrement impossible : \(error.localizedDescription)";busy=false}
    }
}

/// Preserves real Arabic word widths, without drawing placeholders for hidden words.
private struct MemoryWordFlow:Layout {
    func sizeThatFits(proposal:ProposedViewSize,subviews:Subviews,cache:inout ())->CGSize {
        arrange(width:proposal.width ?? 320,subviews:subviews).size
    }
    func placeSubviews(in bounds:CGRect,proposal:ProposedViewSize,subviews:Subviews,cache:inout ()) {
        let layout=arrange(width:bounds.width,subviews:subviews)
        for (index,point) in layout.points.enumerated() {subviews[index].place(at:CGPoint(x:bounds.minX+point.x,y:bounds.minY+point.y),anchor:.topLeading,proposal:.unspecified)}
    }
    private func arrange(width:CGFloat,subviews:Subviews)->(size:CGSize,points:[CGPoint]) {
        var x=width,y:CGFloat=0,row:CGFloat=0,points:[CGPoint]=[]
        for view in subviews {
            let size=view.sizeThatFits(.unspecified)
            if x<size.width && x<width {y+=row+9;x=width;row=0}
            x-=size.width;points.append(CGPoint(x:max(0,x),y:y));x-=6;row=max(row,size.height)
        }
        return (CGSize(width:width,height:y+row),points)
    }
}
