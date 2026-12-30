import SwiftUI

// Verse keys from Library/quran-data.xml, hizbs/quarter, independent of page layout.
enum ExamDivision {
    static let starts=[1001, 2026, 2044, 2060, 2075, 2092, 2106, 2124, 2142, 2158, 2177, 2189, 2203, 2219, 2233, 2243, 2253, 2263, 2272, 2283, 3015, 3033, 3052, 3075, 3093, 3113, 3133, 3153, 3171, 3186, 4001, 4012, 4024, 4036, 4058, 4074, 4088, 4100, 4114, 4135, 4148, 4163, 5001, 5012, 5027, 5041, 5051, 5067, 5082, 5097, 5109, 6013, 6036, 6059, 6074, 6095, 6111, 6127, 6141, 6151, 7001, 7031, 7047, 7065, 7088, 7117, 7142, 7156, 7171, 7189, 8001, 8022, 8041, 8061, 9001, 9019, 9034, 9046, 9060, 9075, 9093, 9111, 9122, 10011, 10026, 10053, 10071, 10090, 11006, 11024, 11041, 11061, 11084, 11108, 12007, 12030, 12053, 12077, 12101, 13005, 13019, 13035, 14010, 14028, 15001, 15050, 16001, 16030, 16051, 16075, 16090, 16111, 17001, 17023, 17050, 17070, 17099, 18017, 18032, 18051, 18075, 18099, 19022, 19059, 20001, 20055, 20083, 20111, 21001, 21029, 21051, 21083, 22001, 22019, 22038, 22060, 23001, 23036, 23075, 24001, 24021, 24035, 24053, 25001, 25021, 25053, 26001, 26052, 26111, 26181, 27001, 27027, 27056, 27082, 28012, 28029, 28051, 28076, 29001, 29026, 29046, 30001, 30031, 30054, 31022, 32011, 33001, 33018, 33031, 33051, 33060, 34010, 34024, 34046, 35015, 35041, 36028, 36060, 37022, 37083, 37145, 38021, 38052, 39008, 39032, 39053, 40001, 40021, 40041, 40066, 41009, 41025, 41047, 42013, 42027, 42051, 43024, 43057, 44017, 45012, 46001, 46021, 47010, 47033, 48018, 49001, 49014, 50027, 51031, 52024, 53026, 54009, 55001, 56001, 56075, 57016, 58001, 58014, 59011, 60007, 62001, 63004, 65001, 66001, 67001, 68001, 69001, 70019, 72001, 73020, 75001, 76019, 78001, 80001, 82001, 84001, 87001, 90001, 94001, 100009]
    static func range(_ number:Int,quarters:Int)->Range<Int> {
        let start=(number-1)*quarters,end=start+quarters
        guard start>=0,start<starts.count,end<=starts.count else{return 0..<0}
        return starts[start]..<(end==starts.count ? 115000 : starts[end])
    }
}
@MainActor struct TasmiExam:View {
    let store:LearningProgramStore
    @State private var voice=RecitationController(notifyError:{})
    @State private var scope="Page"
    @State private var number=1
    @State private var learnedOnly=false
    @State private var reader=ReaderModel()
    @State private var hint:String?
    @State private var hints=0
    @State private var cursor=0
    @State private var activePage=1
    @AppStorage("tajweed") private var tajweed=true
    @AppStorage("readingTheme") private var theme="Blanc"
    private var quarters:Int{["Roubou’":1,"Nisf":2,"Hizb":4,"Juz":8][scope] ?? 0}
    private var paper:Color {
        switch theme {case "Nuit":Color(red:0.10,green:0.075,blue:0.10);case "OLED":.black;case "Papier":Color(red:0.97,green:0.94,blue:0.85);case "Sépia":Color(red:0.95,green:0.88,blue:0.76);case "Crème":Color(red:1,green:0.98,blue:0.93);default:.white}
    }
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
    private var limit:Int{scope=="Sourate" ? 114 : quarters>0 ? 240/quarters : 604}
    private var finished:Bool{!segments.isEmpty && index>=segments.count}
    var body:some View {
        Group {
        if !segments.isEmpty && !finished {examPage}
        else {Form{
            if segments.isEmpty {
                Section("Passage"){
                    Picker("Sélection",selection:$scope){ForEach(["Page","Sourate","Roubou’","Nisf","Hizb","Juz","Page aléatoire"],id:\.self){Text($0)}}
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
            }
        }}
        }.navigationTitle("Examen").tint(Palette.burgundy)
        .onChange(of:scope){_,_ in number=1}
        .onChange(of:voice.location){_,v in
            guard !closed,voice.active,index<segments.count,let v,
                  let pos=segments[index].firstIndex(where:{$0.id==v.wordID}) else{return}
            let words=segments[index]
            cursor=min(words.count-1,pos+(voice.verifiedWordIDs.contains(v.wordID) ? 1:0))
            if hint != words[cursor].id {hint=nil}
            activePage=words[pos].page
            guard pos==words.count-1 else{return}
            Task{let current=index;try? await Task.sleep(for:.milliseconds(850));if index==current && voice.active && !closed{await finish()}}
        }
        .task{closed=false;history=UserDefaults.standard.stringArray(forKey:key) ?? [];await store.prepare()}
        .onDisappear{closed=true;Task{await voice.stop()}}
    }
    private var examPage:some View {
        let words=segments[index]
        return VStack(spacing:6){
            Text("Page \(activePage) · \(voice.error ?? voice.state.rawValue)").font(.caption)
            if let page=reader.page,page.id==activePage {
                let markers=Set(page.words.filter{$0.isMarker}.map(\.id))
                let shown=markers.union(hint.map{[$0]} ?? [])
                MushafBookView(page:page,requestedPage:activePage,pages:reader.bookPages,bismillah:[],bismillahVectors:nil,headings:Dictionary(uniqueKeysWithValues:(reader.navigation?.chapters ?? []).map {($0.id,$0.arabicName)}),selectedID:nil,maskedIDs:[],visibleWordIDs:shown,errorWordIDs:[],annotations:[:],monochrome:!tajweed,dark:theme=="Nuit" || theme=="OLED",sepia:theme=="Sépia",mode:.vector,onWord:{_,_ in},onBlank:{},onPage:{_ in},allowedPages:[activePage],paper:paper).background(paper).id(activePage)
            } else if reader.error != nil {Button("Recharger la page"){Task{await reader.load(activePage,neighbors:[])}}}
            else {ProgressView().frame(maxHeight:.infinity)}
            HStack{
                Button(hint == nil ? "Indice":"Masquer",systemImage:"lightbulb"){
                    if hint != nil {hint=nil}
                    else if words.indices.contains(cursor) {hint=words[cursor].id;activePage=words[cursor].page;hints+=1}
                }.disabled(busy)
                Spacer()
                if tick>0 {Text("\(tick)").font(.title)}
                else if voice.active {Button("Terminer le passage"){Task{await finish()}}.disabled(busy)}
                else if !busy {Button("Relancer le micro"){Task{await listen()}}}
            }.padding(.horizontal).font(.subheadline)
        }.task(id:activePage){await reader.load(activePage,neighbors:[])}
    }
    func prepare(){
        let known=store.learned
        let pool=store.words.filter{!learnedOnly || known.contains($0.id)}
        let page=scope=="Page aléatoire" ? pool.randomElement()?.page ?? 0 : number
        let bounds=ExamDivision.range(number,quarters:quarters)
        var groups=[[LearningWord]]()
        var prior:LearningWord?
        for w in store.words {
            let include=scope=="Sourate" ? w.chapter==number : quarters>0 ? bounds.contains(w.chapter*1000+w.verse) : w.page==page
            guard include && (!learnedOnly || known.contains(w.id)) else{prior=nil;continue}
            if prior?.chapter != w.chapter {groups.append([])}
            groups[groups.count-1].append(w);prior=w
        }
        guard !groups.isEmpty else{message="Aucun mot dans cette sélection.";return}
        hints=0;activePage=groups[0][0].page;segments=groups;index=0;faults=[];accepted=[]
        Task{await listen()}
    }
    func listen() async {
        guard !busy,!closed,index<segments.count,let a=segments[index].first,let b=segments[index].last else{return}
        cursor=0;hint=nil;activePage=a.page;voice.location=nil;busy=true;defer{busy=false;tick=0}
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
        message="\(count)/\(ids.count) mots reconnus · \(faults.count) signalements · \(hints) indice(s)"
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
