import SwiftUI
import SwiftData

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
    @Environment(\.modelContext) private var hintContext
    @State private var voice=RecitationController(notifyError:{})
    @State private var scope="Page"
    @State private var number=1
    @State private var learnedOnly=false
    @State private var reader=ReaderModel()
    @State private var hint:String?
    @State private var hintedIDs=Set<String>()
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
    @State private var choosing=false
    @State private var expanded=false
    @State private var reveal=false
    @State private var choices=[ExamChoice]()
    @State private var generation=UUID()
    @State private var paused=false
    @State private var currentID:String?
    @State private var live=Set<String>()
    @State private var shownBeforePause=Set<String>()
    private var running:Bool{!segments.isEmpty && !finished}
    private var selection:ExamChoice?{choices.first{$0.id==number}}
    @State private var busy=false
    @State private var closed=false
    @State private var accepted=Set<String>()
    @State private var faults=[RecitationAlert]()
    @State private var message=""
    @State private var history=[String]()
    private var key:String{"tasmi.results."+store.archive.profileID.uuidString}
    private var finished:Bool{!segments.isEmpty && index>=segments.count}
    var body:some View {
        Group {
        if !segments.isEmpty && !finished {examPage}
        else {
            ScrollView {
                VStack(alignment:.leading,spacing:16){
                    if finished {resultPanel} else {setupPanel}
                }.padding(16)
            }.background(Palette.ivory)
        }
        }.navigationTitle(finished ? "Bilan de l’examen":"Examen").navigationBarTitleDisplayMode(.inline).tint(Palette.burgundy)
        .sheet(item:$detail){item in
            NavigationStack{
                ScrollView{
                    VStack(spacing:16){
                        faultLabel(item)
                        ComparisonPanel(location:item.location,rule:item.rule,take:store.recordedSession(takes[item.id]),deck:deck,retain:retain)
                        Button("Réessayer ce verset"){deck.stop();retry=true}.buttonStyle(StudyPrimaryButton())
                    }.padding()
                }.navigationTitle("À vérifier").navigationBarTitleDisplayMode(.inline)
                .toolbar{Button("Fermer"){detail=nil}}
                .fullScreenCover(isPresented:$retry){
                    VersePracticeSession(words:store.words.filter{$0.chapter==item.location.chapter && $0.verse==item.location.verse},title:"Réessayer ce verset")
                }
            }.onDisappear{deck.stop()}
        }
        .toolbar(running ? .hidden:.visible,for:.navigationBar)
        .toolbar(running ? .hidden:.visible,for:.tabBar)
        .sheet(isPresented:$choosing){ExamPicker(scope:scope,choices:choices,number:$number)}
        .onChange(of:scope){_,_ in number=1;expanded=false;message=""}
        .onChange(of:number){_,_ in expanded=false;message=""}
        .onChange(of:voice.location){_,_ in follow()}
        .onChange(of:voice.readableWords){_,_ in follow()}
        .onChange(of:voice.verifiedWordIDs){_,_ in follow()}
        .onChange(of:voice.alerts){_,_ in follow()}
        .task(id:scope){
            closed=false;history=UserDefaults.standard.stringArray(forKey:key) ?? []
            choices=[];await store.prepare()
            guard !Task.isCancelled else{return}
            choices=ExamChoice.build(store.words,scope:scope,quarters:quarters)
        }
        .onDisappear{closed=true;generation=UUID();Task{await voice.stop()}}
    }
    @State private var takes=[String:String]()
    @State private var detail:RecitationAlert?
    @State private var deck=ClipDeck()
    @State private var retry=false
    @State private var randomPage=false
    @AppStorage("voiceSaveTakes.v1") private var retain=false
    private var setupPanel:some View {
        VStack(alignment:.leading,spacing:12){
            SunsetMosque().frame(height:96).clipShape(RoundedRectangle(cornerRadius:18))
                .overlay(alignment:.leading){Text("Choisir le passage").studyHeading().padding(10).background(Palette.ivory.opacity(0.9),in:RoundedRectangle(cornerRadius:12)).padding(8)}
            LazyVGrid(columns:Array(repeating:GridItem(.flexible()),count:3),spacing:8){
                ForEach(["Page","Sourate","Juz","Hizb","Nisf","Roubou’"],id:\.self){name in
                    formatButton(name)
                }
            }
            VStack(alignment:.leading,spacing:10){
                if scope=="Page" {Toggle("Page aléatoire",isOn:$randomPage)}
                if scope != "Page" || !randomPage {passageSummary}
                Divider()
                Toggle("Mes acquis uniquement",isOn:$learnedOnly)
            }.font(.subheadline).studyCard()
            Button("Commencer l’examen",systemImage:"play.fill"){prepare()}.buttonStyle(StudyPrimaryButton()).disabled(store.words.isEmpty)
            if !message.isEmpty {Text(message).font(.caption)}
            Label("Derniers examens",systemImage:"clock.arrow.circlepath").studyHeading()
            if history.isEmpty {Text("Aucun examen pour le moment.").font(.caption).foregroundStyle(.secondary)}
            ForEach(history.indices,id:\.self){i in
                let fields=history[i].components(separatedBy:" · ")
                HStack{
                    Image(systemName:"doc.text").foregroundStyle(Palette.burgundy)
                    VStack(alignment:.leading,spacing:4){
                        Text(fields.count>1 ? fields[1].replacingOccurrences(of:"p. ",with:"Page "):history[i]).font(.subheadline.bold())
                        Text(([fields.first ?? ""]+Array(fields.dropFirst(2))).joined(separator:" · ")).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                }.studyCard()
            }
        }
    }
    private func formatButton(_ name:String)->some View {
        let icon=["Page":"doc.text","Sourate":"book","Juz":"square.stack.3d.up","Hizb":"square.grid.2x2","Nisf":"circle.lefthalf.filled","Roubou’":"chart.pie"][name] ?? "book"
        return Button{scope=name}label:{
            VStack(spacing:5){Image(systemName:icon);Text(name).font(.caption.bold())}
                .frame(maxWidth:.infinity,minHeight:58).foregroundStyle(scope==name ? Color.white:Palette.burgundy)
                .background(scope==name ? Palette.brand:Palette.surface,in:RoundedRectangle(cornerRadius:14))
        }.buttonStyle(.plain)
    }
    private var resultPanel:some View {
        let ids=Set(segments.flatMap{$0.map(\.id)})
        let count=ids.intersection(accepted).count
        let gold=Color(red:1,green:0.80,blue:0.46)
        return VStack(alignment:.leading,spacing:16){
            HStack(spacing:16){
                ZStack{
                    Circle().stroke(.white.opacity(0.15),lineWidth:9)
                    Circle().trim(from:0,to:CGFloat(count)/CGFloat(max(1,ids.count))).stroke(gold,lineWidth:9).rotationEffect(.degrees(-90))
                    VStack{Text("\(count) / \(ids.count)").font(.headline).foregroundStyle(gold);Text("mots reconnus").font(.caption2)}
                        .lineLimit(1).minimumScaleFactor(0.55).padding(10)
                }.frame(width:114,height:114)
                VStack(alignment:.leading,spacing:9){
                    if let first=segments.first?.first {Text("\(ChapterNames.name(first.chapter)) · p. \(first.page)").font(.subheadline.bold()).foregroundStyle(gold)}
                    Text("\(ids.count-count) mots non reconnus")
                    Label("\(faults.count) signalements",systemImage:"flag")
                    Label(hints==1 ? "1 indice":"\(hints) indices",systemImage:"lightbulb")
                }.font(.caption)
                Spacer(minLength:0)
            }.padding().foregroundStyle(.white).background(Palette.brand.gradient,in:RoundedRectangle(cornerRadius:20))
            if !faults.isEmpty {
                Text("À vérifier").studyHeading()
                ForEach(faults){item in
                    Button{detail=item}label:{faultLabel(item)}.buttonStyle(.plain)
                }
                Button("Revoir les signalements",systemImage:"flag"){detail=faults.first}.buttonStyle(StudyPrimaryButton())
            }
            Button("Nouvel examen",systemImage:"plus"){segments=[];message=""}.frame(maxWidth:.infinity,minHeight:48).overlay(RoundedRectangle(cornerRadius:14).stroke(Palette.burgundy))
        }
    }
    private func faultLabel(_ item:RecitationAlert)->some View {
        let loc=item.location
        return HStack{
            VStack(alignment:.leading){
                Text("\(ChapterNames.name(loc.chapter)) · Verset \(loc.verse)").font(.subheadline.bold())
                Text("Mot \(loc.word)").font(.caption)
            }
            Spacer()
            TajwidWord(id:loc.wordID,size:25).padding(4).background(.orange.opacity(0.15),in:RoundedRectangle(cornerRadius:7))
            Image(systemName:"waveform.circle.fill").font(.title2).foregroundStyle(Palette.burgundy)
        }.studyCard().overlay(alignment:.leading){Capsule().fill(.orange).frame(width:3).padding(.vertical,10)}
    }
    @ViewBuilder private var passageSummary:some View {
        Button{choosing=true}label:{
            HStack{
                VStack(alignment:.leading,spacing:4){
                    Text("\(scope) \(number)").font(.subheadline.bold())
                    if let selection {Text(selection.title).font(.caption)}
                }
                Spacer();Image(systemName:"chevron.up.chevron.down").font(.caption)
            }
        }.disabled(choices.isEmpty)
        if let selection {
            VStack(alignment:.leading,spacing:8){
                Text("Sourates du passage").font(.caption.bold()).foregroundStyle(.secondary)
                ForEach(Array(selection.parts.prefix(expanded ? selection.parts.count:3))){part in
                    HStack{Text(part.name).fontWeight(.medium);Spacer();Text(part.label).foregroundStyle(.secondary)}
                }
                if selection.parts.count>3 {Button(expanded ? "Réduire":"Voir toutes les sourates"){expanded.toggle()}.buttonStyle(.borderless)}
            }.font(.caption).padding(10).background(Palette.ivory,in:RoundedRectangle(cornerRadius:10))
        }
    }
    private func follow(){
        guard !closed,!busy,voice.active,index<segments.count,let v=voice.location,
              let pos=segments[index].firstIndex(where:{$0.id==v.wordID}) else{return}
        let words=segments[index]
        live=voice.readableWords
        currentID=v.wordID
        cursor=pos+(live.contains(v.wordID) ? 1:0)
        if !words.indices.contains(cursor) || hint != words[cursor].id {hint=nil}
        activePage=words[pos].page
        guard pos==words.count-1 else{return}
        let token=generation
        Task{
            try? await Task.sleep(for:.milliseconds(850))
            guard token==generation,voice.active,!closed,voice.location?.wordID==v.wordID else{return}
            await finish()
        }
    }
    @Environment(\.dismiss) private var dismiss
    private var examPage:some View {
        let words=segments[index]
        let current=words.first{$0.id==currentID} ?? words[0]
        let division=reader.navigation?.divisions(chapter:current.chapter,verse:current.verse)
        return VStack(spacing:6){
            ZStack{
                HStack{Image(systemName:"graduationcap");Spacer();Button("Fermer"){closed=true;generation=UUID();dismiss()}.font(.caption)}
                VStack(spacing:2){
                    Text(ChapterNames.name(current.chapter)).font(.system(size:20,weight:.bold,design:.serif))
                    Text("Page \(activePage) · Juz \(division?.juz ?? 1) · Hizb \(division?.hizb ?? 1)").font(.caption2)
                    Text("Examen").font(.caption2.bold()).padding(.horizontal,10).padding(.vertical,3).background(Palette.brand,in:Capsule()).foregroundStyle(.white)
                }
            }.foregroundStyle(Palette.burgundy).padding(.horizontal)
            if let page=reader.page,page.id==activePage {
                let markers=Set(page.words.filter{$0.isMarker}.map(\.id))
                let bad=Set((faults+voice.alerts).map{$0.location.wordID})
                let correct=accepted.union(shownBeforePause).union(live).subtracting(bad)
                let shown=markers.union(correct).union(bad).union(hint.map{[$0]} ?? [])
                MushafBookView(page:page,requestedPage:activePage,pages:reader.bookPages,bismillah:[],bismillahVectors:nil,headings:Dictionary(uniqueKeysWithValues:(reader.navigation?.chapters ?? []).map {($0.id,$0.arabicName)}),selectedID:nil,maskedIDs:[],visibleWordIDs:reveal ? nil:shown,errorWordIDs:bad,annotations:highlights(page,correct),monochrome:!tajweed,dark:theme=="Nuit" || theme=="OLED",sepia:theme=="Sépia",mode:.vector,onWord:{_,_ in},onBlank:{},onPage:{_ in},allowedPages:[activePage],paper:paper).background(paper).id(activePage)
            } else if reader.error != nil {Button("Recharger la page"){Task{await reader.load(activePage,neighbors:[])}}}
            else {ProgressView().frame(maxHeight:.infinity)}
            Text(voice.error ?? (voice.active ? voice.state.rawValue : paused ? "En pause":"Appuie sur le micro pour commencer")).font(.caption).foregroundStyle(.secondary)
            controls(words).padding(.top,8)
        }.task(id:activePage){await reader.load(activePage,neighbors:[])}
    }
    private func highlights(_ page:QuranPage,_ correct:Set<String>)->[String:WordHighlight]{
        var output=[String:WordHighlight]()
        for w in page.words where !w.isMarker {
            if hintedIDs.contains(w.id) && (hint==w.id || correct.contains(w.id) || reveal) {output[w.id] = .hesitation}
            else if w.id==currentID {output[w.id] = .init(category:1,opacity:0.23,selectionID:"current")}
            else if correct.contains(w.id){output[w.id] = .init(category:3,opacity:0.15,selectionID:"correct")}
        }
        return output
    }
    private func controls(_ words:[LearningWord])->some View{
        HStack{
            Button{reveal.toggle();hint=nil}label:{Image(systemName:reveal ? "eye":"eye.slash").frame(width:44,height:44)}.accessibilityLabel(reveal ? "Masquer":"Afficher")
            Spacer()
            Button{
                if hint != nil {hint=nil}
                else if !reveal,words.indices.contains(cursor) {
                    let word=words[cursor]
                    hint=word.id;activePage=word.page;hints+=1
                    hintedIDs.insert(word.id)
                    do {try AnnotationService.recordHint(word.id,page:word.page,context:hintContext)}
                    catch {message=error.localizedDescription}
                }
            }label:{Image(systemName:hint==nil ? "lightbulb":"lightbulb.fill").frame(width:44,height:44)}.disabled(busy || reveal).accessibilityLabel("Indice")
            Spacer()
            Button{Task{await finish(early:true)}}label:{Image(systemName:"checkmark.circle").frame(width:44,height:44)}.disabled(busy || (!voice.active && !paused && accepted.isEmpty)).accessibilityLabel("Terminer l’examen")
            Spacer()
            Button{Task{if voice.active {await pauseListening()} else {await listen()}}}label:{
                Image(systemName:voice.active ? "waveform":"mic.fill").foregroundStyle(.white).frame(width:44,height:44)
                    .background(LinearGradient(colors:voice.active ? [Palette.brand,Palette.brand]:[.orange,.red],startPoint:.topTrailing,endPoint:.bottomLeading),in:Circle())
            }.disabled(busy).accessibilityLabel(voice.active ? "Pause":"Activer le micro")
        }.font(.title3).foregroundStyle(Palette.burgundy).padding(.horizontal,22).padding(.vertical,7).background{DockOrnament().allowsHitTesting(false)}.padding(.horizontal,8)
    }
    func prepare(){
        let known=store.learned
        let pool=store.words.filter{!learnedOnly || known.contains($0.id)}
        let page=(scope=="Page" && randomPage) ? pool.randomElement()?.page ?? 0 : number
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
        takes=[:];hintedIDs=[];hints=0;activePage=groups[0][0].page;segments=groups;index=0;faults=[];accepted=[]
        cursor=0;hint=nil;reveal=false;paused=false;shownBeforePause=[];live=[];currentID=nil;voice.location=nil;voice.alerts=[]
    }
    func listen() async {
        guard !busy,!closed,index<segments.count,let a=segments[index].first,let b=segments[index].last else{return}
        generation=UUID();busy=true;defer{busy=false}
        voice.allowedWordIDs=Set(segments[index].map(\.id))
        if paused {await voice.resume()}
        else {await voice.start(passage:.init(chapter:a.chapter,firstVerse:a.verse,lastVerse:b.verse,firstWord:a.position,lastWord:b.position))}
        if voice.active {paused=false;busy=false;follow()}
    }
    func collect(){
        guard let take=voice.lastTake else{return}
        shownBeforePause.formUnion(live)
        accepted.formUnion(take.words)
        for fault in take.faults {takes[fault.id]=take.id}
        let previous=Set(faults.map(\.id))
        faults+=take.faults.filter{!previous.contains($0.id)}
        live=[]
    }
    func pauseListening() async {
        guard !busy,voice.active else{return}
        generation=UUID();busy=true;await voice.pause();collect();paused=true;busy=false
    }
    func finish(early:Bool=false) async {
        guard !busy,!closed,index<segments.count else{return}
        generation=UUID();busy=true
        if voice.active {await voice.stop();collect()}
        busy=false;paused=false
        guard !closed else{return}
        index=early ? segments.count:index+1
        if !finished {
            activePage=segments[index][0].page;reveal=false;cursor=0;hint=nil;currentID=nil;voice.location=nil
            await listen();return
        }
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

struct ExamChoice:Identifiable {
    struct Part:Identifiable{
        let id:Int
        let first:Int
        let last:Int
        var name:String {ChapterNames.name(id)}
        var label:String {first==last ? "Verset \(first)" : "Versets \(first) à \(last)"}
    }
    let id:Int
    let parts:[Part]
    var title:String {
        guard let a=parts.first,let b=parts.last else{return ""}
        return a.id==b.id ? a.name:"\(a.name) → \(b.name)"
    }
    var subtitle:String {
        guard let a=parts.first,let b=parts.last else{return ""}
        return "\(a.id):\(a.first) à \(b.id):\(b.last)"
    }
    static func build(_ words:[LearningWord],scope:String,quarters:Int)->[ExamChoice]{
        guard scope != "Page aléatoire" else{return []}
        var grouped=[Int:[Int:ClosedRange<Int>]]()
        var quarter=0
        for word in words {
            let code=word.chapter*1000+word.verse
            while quarter+1<ExamDivision.starts.count && code>=ExamDivision.starts[quarter+1]{quarter+=1}
            let key=quarters>0 ? quarter/quarters+1 : scope=="Page" ? word.page:word.chapter
            if let range=grouped[key]?[word.chapter],range.contains(word.verse){continue}
            let first=grouped[key]?[word.chapter]?.lowerBound ?? word.verse
            grouped[key,default:[:]][word.chapter]=first...word.verse
        }
        return grouped.keys.sorted().map{key in
            let ranges=grouped[key] ?? [:]
            let parts=ranges.keys.sorted().compactMap{chapter in
                ranges[chapter].map{Part(id:chapter,first:$0.lowerBound,last:$0.upperBound)}
            }
            return ExamChoice(id:key,parts:parts)
        }
    }
}

private struct ExamPicker:View {
    let scope:String
    let choices:[ExamChoice]
    @Binding var number:Int
    @Environment(\.dismiss) private var dismiss
    @State private var search=""
    private var filtered:[ExamChoice]{
        let q=search.trimmingCharacters(in:.whitespacesAndNewlines)
        if q.isEmpty{return choices}
        return choices.filter{choice in String(choice.id)==q || choice.parts.contains{$0.name.localizedStandardContains(q)}}
    }
    var body:some View {
        NavigationStack{
            List(filtered){choice in
                Button{number=choice.id;dismiss()}label:{
                    HStack(spacing:12){
                        Text(String(choice.id)).font(.subheadline.bold()).frame(width:38,height:36).background(Palette.ivory,in:RoundedRectangle(cornerRadius:10))
                        VStack(alignment:.leading,spacing:4){
                            Text(choice.title).font(.subheadline.bold())
                            Text(choice.subtitle).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        if number==choice.id {Image(systemName:"checkmark")}
                    }.foregroundStyle(Palette.burgundy)
                }.listRowBackground(choice.id==number ? Palette.burgundy.opacity(0.10):Palette.surface)
            }.listStyle(.plain)
            .navigationTitle("Choisir · "+scope).navigationBarTitleDisplayMode(.inline)
            .searchable(text:$search,placement:.navigationBarDrawer(displayMode:.always),prompt:"Sourate ou numéro")
            .toolbar{Button("Fermer"){dismiss()}}
        }.presentationDragIndicator(.visible)
    }
}
