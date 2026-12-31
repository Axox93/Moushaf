import SwiftUI
import SwiftData
import AudioToolbox

struct TestFeedbackSettings:View {
    @AppStorage("testBuzz") private var buzz=true
    @AppStorage("testTone") private var tone=1104
    @AppStorage("testDelay") private var delay=2
    @AppStorage("testLimit") private var limit=1
    var body:some View {
        Form {
            Toggle("Vibration légère",isOn:$buzz)
            Picker("Son",selection:$tone) {Text("Aucun").tag(0);Text("Clic").tag(1104);Text("Note").tag(1057)}
            Stepper("Durée du résultat · \(delay) s",value:$delay,in:1...8)
            Stepper("Fautes autorisées · \(limit)",value:$limit,in:0...5)
        }.navigationTitle("Test de mémorisation").navigationBarTitleDisplayMode(.inline)
    }
}

/// Uses the same local acoustic engine as the Moushaf. Missing evidence is never a pass.
@MainActor struct MemoryTestRunner:View {
    let store:LearningProgramStore
    let questions:[MemoryTestQuestion]
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var hintContext
    @State private var voice=RecitationController()
    @State private var countdown=true
    @State private var index=0
    @State private var answers:[MemoryTestAnswer]=[]
    @AppStorage("testBuzz") private var buzz=true
    @AppStorage("testTone") private var tone=1104
    @AppStorage("testDelay") private var delay=2
    @AppStorage("testLimit") private var limit=1
    @State private var pending:MemoryTestAnswer?
    @State private var choices=false
    @State private var retried=false
    @State private var result:MemoryTestResult?
    @State private var pageModel=ReaderModel()
    @State private var activePage=1
    @State private var wordPages:[String:Int]=[:]
    @State private var ready=false
    @AppStorage("tajweed") private var tajweed=true
    @AppStorage("readingTheme") private var theme="Blanc"
    @State private var correct:Set<String>=[]
    @State private var visible:Set<String>=[]
    @State private var hinted:Set<String>=[]
    @State private var faults:[String:RecitationAlert]=[:]
    @State private var revealAll=false
    @State private var hint=false
    @State private var earlierFault=false
    @State private var unavailable=false
    @State private var busy=false
    @State private var closing=false
    @State private var message:String?
    @State private var segment=0
    @State private var autoAdvance:Task<Void,Never>?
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
                if countdown {
                    TestCountdown {dismiss()}
                } else if let result {MemoryTestResultView(result:result,store:store,finish:{dismiss()})}
                else {exercise.disabled(pending != nil).overlay {if let pending {feedback(pending)}}}
            }.background(Palette.ivory).navigationTitle(result == nil ? "Test de mémorisation" : "Résultat du test").navigationBarTitleDisplayMode(.inline)
            .toolbar(result == nil ? .hidden : .visible,for:.navigationBar)
            .toolbar {ToolbarItem(placement:.topBarTrailing) {if result != nil {Button("Fermer") {dismiss()}.font(.caption)}}}
        }.tint(Palette.burgundy).preferredColorScheme(theme=="Nuit" || theme=="OLED" ? .dark : .light)
        .confirmationDialog("Terminer ce test ?",isPresented:$closing,titleVisibility:.visible) {
            Button("Enregistrer et terminer") {Task {await finishTest(finished:false)}}
            Button("Continuer",role:.cancel) {updateEvidence()}
        }
        .task(id:index) {
            if countdown {
                async let warm:Void=voice.prepareAhead()
                do {try await Task.sleep(for:.seconds(3))} catch {return}
                guard !Task.isCancelled else {return}
                countdown=false
                await warm
            }
            guard !Task.isCancelled else {return}
            await loadQuestion()
        }
        .onChange(of:voice.verifiedWordIDs) {_,_ in updateEvidence()}
        .onChange(of:voice.readableWords) {_,_ in updateEvidence()}
        .onChange(of:voice.location) {_,_ in updateEvidence()}
        .onChange(of:voice.alerts) {_,_ in updateEvidence()}
        .onChange(of:voice.state) {_,state in if state == .failed {unavailable=true;message=voice.error ?? "Le moteur vocal est indisponible. Cette réponse ne sera pas notée."}}
        .keepReading().onDisappear {autoAdvance?.cancel();endTask?.cancel();generation=UUID();Task {await voice.dispose();AudioPlayer.shared.close()}}
    }
    private var paper:Color {
        switch theme {case "Nuit":Color(red:0.10,green:0.075,blue:0.10);case "OLED":.black;case "Papier":Color(red:0.97,green:0.94,blue:0.85);case "Sépia":Color(red:0.95,green:0.88,blue:0.76);case "Crème":Color(red:1,green:0.98,blue:0.93);default:.white}
    }
    private var exercise:some View {
        VStack(spacing:0) {
            HStack {
                Image(systemName:"graduationcap").font(.subheadline)
                Spacer()
                VStack(spacing:3) {
                    Text(ChapterNames.name(voice.location?.chapter ?? question?.prompt.first?.chapter ?? 1)).font(.system(size:22,weight:.bold,design:.serif))
                    Text("Page \(activePage) · \(division)").font(.system(size:11)).foregroundStyle(.secondary)
                }
                Spacer();Button("Fermer") {closing=true}.font(.caption)
            }.padding(.horizontal,16).padding(.top,8)
            Text("Test · Question \(min(index+1,questions.count))/\(questions.count)").font(.system(size:11,weight:.medium)).padding(.horizontal,10).padding(.vertical,4).background(Palette.burgundy.opacity(0.06),in:Capsule()).padding(.top,7)
            Text("Continue après le verset \(question?.prompt.first?.verse ?? 1)").font(.system(size:12,weight:.semibold)).padding(.vertical,7)
            if ready,let page=pageModel.page,let vectors=pageModel.vectors,let question {
                let shown=MemoryPageVisibility.ids(page:page,question:question,revealed:visible,hinted:revealAll ? question.wordIDs : hinted)
                let bad=Set(faults.values.map {$0.location.wordID}).intersection(question.wordIDs)
                MushafBookView(page:page,requestedPage:activePage,pages:pageModel.bookPages,bismillah:[],bismillahVectors:nil,headings:Dictionary(uniqueKeysWithValues:(pageModel.navigation?.chapters ?? []).map {($0.id,$0.arabicName)}),selectedID:nil,maskedIDs:bad.subtracting(shown),visibleWordIDs:allShownIDs.union(bad),errorWordIDs:bad,annotations:pageHighlights(page),monochrome:!tajweed,dark:theme=="Nuit" || theme=="OLED",sepia:theme=="Sépia",mode:.vector,onWord:{_,_ in},onBlank:{},onPage:turnPage,allowedPages:Set(pageModel.bookPages.keys),paper:paper)
                    .background(paper).accessibilityIdentifier("memory-mushaf-page")
            } else {ProgressView("Chargement du Moushaf…").font(.caption).frame(maxWidth:.infinity,maxHeight:.infinity)}
            if let message {Text(message).font(.system(size:11)).foregroundStyle(.secondary).multilineTextAlignment(.center).padding(.horizontal,14).padding(.vertical,5)}
            else if let fault=faults.values.sorted(by:{$0.id<$1.id}).last {Text(fault.label+" · "+fault.location.reference).font(.system(size:11)).foregroundStyle(.red).padding(5)}
            else if voice.active {Text(voice.state.rawValue).font(.system(size:10)).foregroundStyle(.secondary).padding(4)}
            HStack(spacing:0) {
                control("Écouter","book",id:"memory-listen") {Task {await listen()}}
                control("Indice","lightbulb",id:"memory-hint",action:showHint)
                control("Passer","forward.end",id:"memory-skip") {Task {await finishQuestion(skipped:true)}}
                control(revealAll ? "Masquer la suite" : "Révéler la suite",revealAll ? "eye" : "eye.slash",id:"memory-reveal") {hint=true;revealAll.toggle();if !revealAll {hinted=[]}}
                control("Terminer et vérifier","checkmark.circle",id:"memory-finish") {Task {await finishQuestion(skipped:false)}}
                Button {Task {await toggleMicrophone()}} label:{Image(systemName:voice.active ? "waveform" : "mic.fill").font(.system(size:23)).foregroundStyle(.white).frame(width:48,height:48).background(voice.active ? Palette.brand : Color.orange,in:Circle())}.accessibilityLabel(voice.active ? "Mettre la récitation en pause" : "Réciter la suite").accessibilityIdentifier("memory-microphone")
            }.disabled(busy || !ready).padding(.horizontal,12).padding(.vertical,10)
        }.background(paper)
    }
    private var division:String {
        guard let word=voice.location ?? question?.prompt.first.map({RecitationLocation(chapter:$0.chapter,verse:$0.verse,word:$0.position)}),let value=pageModel.navigation?.divisions(chapter:word.chapter,verse:word.verse) else {return ""}
        return "Juz \(value.juz) · Hizb \(value.hizb)"
    }
    private var allShownIDs:Set<String> {
        guard let question else {return []}
        return pageModel.bookPages.values.reduce(into:Set<String>()) {$0.formUnion(MemoryPageVisibility.ids(page:$1.page,question:question,revealed:visible,hinted:revealAll ? question.wordIDs : hinted))}
    }
    private func pageHighlights(_ page:QuranPage)->[String:WordHighlight] {
        guard let question else {return [:]}
        let promptIDs=Set(question.prompt.map(\.id))
        var result:[String:WordHighlight]=[:]
        for word in page.words where !word.isMarker {
            if promptIDs.contains(word.id) {result[word.id] = .init(category:5,opacity:0.08,selectionID:"prompt")}
            else if hinted.contains(word.id) {result[word.id] = .hesitation}
            else if visible.contains(word.id) {result[word.id] = .init(category:3,opacity:0.16,selectionID:"recognized")}

        }
        return result
    }
    private func control(_ title:String,_ symbol:String,id:String,action:@escaping ()->Void)->some View {
        Button(action:action) {Image(systemName:symbol).font(.system(size:18)).frame(maxWidth:.infinity,minHeight:44)}.accessibilityLabel(title).accessibilityIdentifier(id)
    }
    private func turnPage(_ number:Int) {guard pageModel.bookPages[number] != nil else {return};activePage=number;pageModel.adoptPreparedPage(number)}
    private func loadQuestion()async {
        generation=UUID();autoAdvance?.cancel();autoAdvance=nil;endTask?.cancel();endTask=nil
        correct=[];visible=[];hinted=[];revealAll=false;faults=[:];hint=false;earlierFault=false;unavailable=false;segment=0;message=nil;ready=false;wordPages=[:]
        voice.location=nil;voice.alerts=[];voice.visiblePageStart=nil
        guard let question,let start=question.prompt.first else {return}
        let token=generation
        do {
            let catalogue=try await CorpusRepository.shared.learningWords()
            guard token==generation,!Task.isCancelled else {return}
            let needed=question.wordIDs.union(question.prompt.map(\.id))
            wordPages=Dictionary(uniqueKeysWithValues:catalogue.filter {needed.contains($0.id)}.map {($0.id,$0.page)})
            guard wordPages.count==needed.count else {throw CorpusError.missing}
            guard let page=wordPages[start.id] else {throw CorpusError.missing}
            activePage=page
            await pageModel.load(page,neighbors:Array(Set(wordPages.values)).sorted())
            guard token==generation,!Task.isCancelled else {return}
            guard pageModel.page != nil else {throw CorpusError.missing}
            voice.allowedWordIDs=question.wordIDs
            AudioPlayer.shared.close()
            ready=true
            await startSegment(token)
        } catch {unavailable=true;message="Le passage n’a pas pu être chargé : \(error.localizedDescription)"}
    }
    private func currentPassage()->RecitationPassage? {
        guard segments.indices.contains(segment),let first=segments[segment].first,let last=segments[segment].last else {return nil}
        return .init(chapter:first.chapter,firstVerse:first.verse,lastVerse:last.verse,firstWord:first.position,lastWord:last.position)
    }
    private func startSegment(_ token:UUID)async {
        guard token==generation,!Task.isCancelled,result==nil,pending==nil,let passage=currentPassage() else {busy=false;return}
        busy=true
        await voice.start(passage:passage)
        guard token==generation,!Task.isCancelled else {return}
        busy=false
        unavailable = !voice.active
        message=voice.error
        updateEvidence()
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
        guard let question,!revealAll,let next=question.target.first(where:{!visible.contains($0.id) && !hinted.contains($0.id)}) else{return}
        hint=true
        hinted.insert(next.id)
        if activePage != next.page {turnPage(next.page)}
        do {try AnnotationService.recordHint(next.id,page:next.page,context:hintContext)}
        catch {message=error.localizedDescription}
    }
    private func updateEvidence() {
        guard voice.active,let question,result==nil else {return}
        let recognized=voice.verifiedWordIDs.intersection(question.wordIDs)
        correct.formUnion(recognized);visible.formUnion(voice.readableWords.intersection(question.wordIDs))
        if let location=voice.location,question.wordIDs.contains(location.wordID),let page=wordPages[location.wordID],page != activePage {turnPage(page)}
        for alert in voice.alerts where question.wordIDs.contains(alert.location.wordID) {faults[alert.id]=alert;earlierFault=true}
        let activeIDs=Set(voice.alerts.map(\.id))
        faults=faults.filter {activeIDs.contains($0.key) || !recognized.contains($0.value.location.wordID)}
        let bad=Set(faults.values.map {$0.location.wordID});correct.subtract(bad);visible.subtract(bad)
        guard !busy,voice.active,segments.indices.contains(segment),let last=segments[segment].last else {return}
        let lastFault=voice.alerts.contains {$0.location.wordID==last.id && !$0.provisional}
        guard MemoryTestBoundary.reached(last:last.id,verified:recognized,readable:voice.readableWords,confirmedFault:lastFault) else {
            endTask?.cancel();endTask=nil;return
        }
        guard endTask==nil else {return}
        let token=generation
        endTask=Task {
            try? await Task.sleep(for:.milliseconds(segment+1<segments.count ? 180 : 850))
            guard !Task.isCancelled,token==generation else {return}
            endTask=nil
            guard !busy,voice.active,pending==nil,!closing else {return}
            if segment+1<segments.count {
                busy=true;await stopAndCollect()
                guard token==generation,!Task.isCancelled else {return}
                segment+=1
                await startSegment(token)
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
        let initialGeneration=generation
        await stopAndCollect();AudioPlayer.shared.close()
        guard initialGeneration==generation else {return}
        let answer=MemoryTestAnswer.assess(question:question,correct:correct,faults:Array(faults.values),hint:hint,earlierFault:earlierFault,skipped:skipped,unavailable:unavailable)
        if skipped {await advance(answer);return}
        let confirmed=answer.faults.filter {!$0.provisional}
        let covered=correct.union(confirmed.map(\.wordID))
        let complete=question.wordIDs.isSubset(of:covered) && !answer.faults.contains(where:{$0.provisional})
        var evaluated=answer
        if !unavailable && complete && confirmed.count<=limit && (!confirmed.isEmpty || retried) {
            evaluated=MemoryTestAnswer(question:question,grade:.aided,usedHint:hint,selfCorrected:answer.selfCorrected,skipped:false,faults:answer.faults)
        }
        if buzz {UIImpactFeedbackGenerator(style:.light).impactOccurred()}
        if tone>0 {AudioServicesPlaySystemSound(SystemSoundID(tone))}
        let token=generation
        withAnimation(.spring(duration:0.32)) {pending=evaluated}
        try? await Task.sleep(for:.seconds(max(1,min(8,delay))))
        guard generation==token,result==nil else {return}
        if evaluated.grade == .failed || evaluated.grade == .unverified {
            choices=true
            let saved=evaluated
            autoAdvance=Task {
                try? await Task.sleep(for:.seconds(6))
                guard !Task.isCancelled,token==generation,choices,!closing else {return}
                await advance(saved)
            }
            return
        }
        await advance(evaluated)
    }
    private func feedback(_ answer:MemoryTestAnswer)->some View {
        let count=answer.faults.filter {!$0.provisional}.count
        let uncertain=answer.grade == .unverified
        let retry=answer.grade == .failed || uncertain
        let title=uncertain ? "À vérifier" : retry ? "À retravailler" : answer.grade == .clean ? "Excellent" : "Test réussi"
        return ZStack {
            Color.black.opacity(0.25).ignoresSafeArea()
            VStack(spacing:16) {
                Image(systemName:retry ? "arrow.clockwise.circle.fill" : "checkmark.circle.fill").font(.system(size:46)).foregroundStyle(retry ? Color.orange : Color.green)
                Text(title).font(.title2.bold())
                Text(uncertain ? "Récitation non confirmée" : "\(count) faute\(count>1 ? "s" : "")").font(.subheadline)
                if choices {
                    Button("Réessayer") {choices=false;pending=nil;retried=true;Task {await loadQuestion();busy=false}}.buttonStyle(StudyPrimaryButton())
                    Button("Continuer") {choices=false;Task {await advance(answer)}}
                }
            }.padding(24).background(Palette.surface,in:RoundedRectangle(cornerRadius:22)).padding(32)
        }.transition(.scale(scale:0.93).combined(with:.opacity))
    }
    private func advance(_ answer:MemoryTestAnswer)async {
        guard result==nil,question?.id==answer.question.id else {return}
        autoAdvance=nil;pending=nil;choices=false;retried=false
        answers.append(answer)
        if index+1<questions.count {correct=[];visible=[];hinted=[];revealAll=false;faults=[:];ready=false;index+=1;busy=false}
        else {await finishTest(finished:true);busy=false}
    }
    private func finishTest(finished:Bool)async {
        autoAdvance?.cancel();endTask?.cancel();endTask=nil;generation=UUID();await voice.stop();AudioPlayer.shared.close()
        guard result==nil else {dismiss();return}
        guard !answers.isEmpty else {dismiss();return}
        let value=MemoryTestResult(id:UUID(),profileID:store.archive.profileID,completed:store.clock.now(),requested:questions.count,finished:finished,answers:answers)
        do {try store.saveMemoryTest(value);result=value}
        catch {message="Enregistrement impossible : \(error.localizedDescription)";busy=false}
    }
}

private struct TestCountdown:View {
    let close:()->Void
    @State private var start=Date()
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body:some View {
        VStack(spacing:18) {
            Text("Test de mémorisation").font(.headline)
                .frame(maxWidth:.infinity).overlay(alignment:.trailing) {
                    Button("Fermer",action:close).font(.caption)
                }
            TimelineView(.animation(minimumInterval:1.0/30)) {tick in
                let elapsed=min(3,max(0,tick.date.timeIntervalSince(start)))
                let count=max(1,3-Int(elapsed))
                VStack(spacing:14) {
                    Text("Prêt à réciter ?").font(.headline)
                    ZStack {
                        Circle().stroke(Color.orange.opacity(0.23),lineWidth:9)
                        Circle().trim(from:0,to:reduceMotion ? 1 : CGFloat(1-elapsed/3))
                            .stroke(LinearGradient(colors:[.pink,.orange,Palette.burgundy],startPoint:.topLeading,endPoint:.bottomTrailing),style:StrokeStyle(lineWidth:9,lineCap:.round))
                            .rotationEffect(.degrees(-90))
                        Text(String(count)).font(.system(size:72,weight:.semibold,design:.rounded))
                            .monospacedDigit().contentTransition(.numericText(countsDown:true))
                            .animation(reduceMotion ? nil : .easeOut(duration:0.16),value:count)
                    }.frame(width:154,height:154)
                }.frame(maxWidth:.infinity,maxHeight:.infinity)
                .background(LinearGradient(colors:[Color.orange.opacity(0.21),Palette.ivory,Color.pink.opacity(scheme == .dark ? 0.22 : 0.16)],startPoint:.topLeading,endPoint:.bottomTrailing),in:RoundedRectangle(cornerRadius:30))
            }
        }.padding(16).background(Palette.ivory)
    }
}
