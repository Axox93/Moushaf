import SwiftUI

@MainActor struct TasmiExam:View {
    let store:LearningProgramStore
    @State private var voice=RecitationController(notifyError:{})
    @State private var scope="Page"
    @State private var number=1
    @State private var learnedOnly=true
    @State private var segments=[[LearningWord]]()
    @State private var index=0
    @State private var tick=0
    @State private var busy=false
    @State private var closed=false
    @State private var accepted=Set<String>()
    @State private var faults=[RecitationAlert]()
    @State private var message=""
    @State private var history=[String]()
    private var key:String{"tasmi.results."+store.archive.profileID.uuidString}
    private var limit:Int{scope=="Sourate" ? 114 : scope=="Juz" ? 30 : 604}
    private var finished:Bool{!segments.isEmpty && index>=segments.count}
    var body:some View {
        Form{
            if segments.isEmpty {
                Section("Passage"){
                    Picker("Sélection",selection:$scope){ForEach(["Page","Sourate","Juz","Page aléatoire"],id:\.self){Text($0)}}
                    if scope != "Page aléatoire" {Picker(scope,selection:$number){ForEach(1...limit,id:\.self){i in Text(scope=="Sourate" ? ChapterNames.name(i):String(i)).tag(i)}}}
                    Toggle("Mes acquis uniquement",isOn:$learnedOnly)
                    Button("Commencer l’examen"){prepare()}.disabled(store.words.isEmpty)
                    Text(message).font(.caption)
                }
                Section("Derniers examens"){ForEach(history.indices,id:\.self){Text(history[$0]).font(.caption)}}
            } else if finished {
                Section("Bilan"){
                    Text(message)
                    ForEach(faults){f in Text("\(ChapterNames.name(f.location.chapter)) · verset \(f.location.verse) · mot \(f.location.word)")}
                    Button("Nouvel examen"){segments=[];message=""}
                }
            } else if let first=segments[index].first {
                Section("Récitation sans aide"){
                    Text("\(ChapterNames.name(first.chapter)) · v. \(first.verse) à \(segments[index].last?.verse ?? first.verse)")
                    Text(tick>0 ? "\(tick)" : voice.state.rawValue).font(.largeTitle).frame(maxWidth:.infinity)
                    if let error=voice.error {Text(error).foregroundStyle(.red)}
                    if voice.active {Button("Terminer le passage"){Task{await finish()}}.disabled(busy)}
                    else if !busy {Button("Relancer le micro"){Task{await listen()}}}
                }
            }
        }.navigationTitle("Examen").tint(Palette.burgundy)
        .onChange(of:scope){_,_ in number=1}
        .onChange(of:voice.location){_,v in
            guard index<segments.count,let v,v.wordID==segments[index].last?.id else{return}
            Task{let current=index;try? await Task.sleep(for:.milliseconds(850));if index==current && voice.active && !closed{await finish()}}
        }
        .task{closed=false;history=UserDefaults.standard.stringArray(forKey:key) ?? [];await store.prepare()}
        .onDisappear{closed=true;Task{await voice.stop()}}
    }
    func prepare(){
        let known=store.learned
        let pool=store.words.filter{!learnedOnly || known.contains($0.id)}
        let page=scope=="Page aléatoire" ? pool.randomElement()?.page ?? 0 : number
        let juz=scope=="Juz" ? PageMasteryStatistics(words:store.words,archive:store.archive,calendar:store.clock.calendar).juzPages[number] ?? [] : Set<Int>()
        var groups=[[LearningWord]]()
        var prior:LearningWord?
        for w in store.words {
            let include=scope=="Sourate" ? w.chapter==number : scope=="Juz" ? juz.contains(w.page) : w.page==page
            guard include && (!learnedOnly || known.contains(w.id)) else{prior=nil;continue}
            if prior?.chapter != w.chapter {groups.append([])}
            groups[groups.count-1].append(w);prior=w
        }
        guard !groups.isEmpty else{message="Aucun mot dans cette sélection.";return}
        segments=groups;index=0;faults=[];accepted=[]
        Task{await listen()}
    }
    func listen() async {
        guard !busy,!closed,index<segments.count,let a=segments[index].first,let b=segments[index].last else{return}
        busy=true;defer{busy=false;tick=0}
        for i in [3,2,1]{tick=i;try? await Task.sleep(for:.seconds(1));if closed{return}}
        tick=0;voice.allowedWordIDs=Set(segments[index].map(\.id))
        await voice.start(passage:.init(chapter:a.chapter,firstVerse:a.verse,lastVerse:b.verse,firstWord:a.position,lastWord:b.position))
    }
    func finish() async {
        guard !busy,!closed,voice.active,index<segments.count else{return}
        busy=true;await voice.stop();busy=false
        guard !closed,let take=voice.lastTake else{return}
        accepted.formUnion(take.words);faults+=take.faults;index+=1
        if !finished {await listen();return}
        let ids=Set(segments.flatMap{$0.map(\.id)})
        let count=ids.intersection(accepted).count
        message="\(count)/\(ids.count) mots reconnus · \(faults.count) signalements"
        if count<ids.count {message+=" · couverture incomplète"}
        history.insert("\(Date().formatted()) · p. \(segments.first?.first?.page ?? 0) · "+message,at:0)
        UserDefaults.standard.set(history,forKey:key)
    }
}

@MainActor struct FindByVoice:View {
    let store:LearningProgramStore
    let open:(Int,String?)->Void
    @Environment(\.dismiss) var dismiss
    @State private var voice=RecitationController(notifyError:{})
    var body:some View {
        VStack(spacing:18){
            Image(systemName:"waveform").font(.largeTitle)
            Text("Récite quelques mots").font(.headline)
            Text(voice.error ?? voice.state.rawValue)
            if let p=voice.location,let w=store.words.first(where:{$0.id==p.wordID}){
                Button("Ouvrir \(ChapterNames.name(w.chapter)) · v. \(w.verse) · p. \(w.page)"){
                    Task{await voice.stop();dismiss();open(w.page,w.id)}
                }.buttonStyle(.borderedProminent)
            }
        }.padding().navigationTitle("Recherche vocale")
        .task{voice.privatePractice=true;await store.prepare();if !Task.isCancelled{await voice.start()}}
        .onDisappear{Task{await voice.stop()}}
    }
}
