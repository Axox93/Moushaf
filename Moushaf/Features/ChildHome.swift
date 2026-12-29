import SwiftUI
import AVFoundation

struct ChildHome:View {
    @State private var shelf=FamilyShelf.shared
    @State private var warning=false
    var body:some View {
        NavigationStack {
            Group {
                if let i=shelf.profiles.firstIndex(where:{$0.id==shelf.active}){
                    ChildDashboard(child:$shelf.profiles[i])
                }else{Text("Profil indisponible")}
            }.navigationTitle("Tilawa").navigationBarTitleDisplayMode(.inline)
            .toolbar{Button("Parents",systemImage:"lock"){Task{
                if await FamilyShelf.authorize(){shelf.active=nil}else{warning=true}
            }}}
            .alert("Déverrouillage nécessaire",isPresented:$warning){Button("OK"){}}
        }.environment(\.colorScheme,.light).tint(Color(red:0.66,green:0.15,blue:0.39))
    }
}
struct ChildDashboard:View {
    @Binding var child:ChildProfile
    @State private var route:Int?
    var body:some View {
        ScrollView{
            VStack(alignment:.leading,spacing:16){
                ChildBanner(child:child)
                let c=child.mission
                VStack(alignment:.leading,spacing:10){
                    Text("🎯 Ma mission du jour").font(.title3.bold())
                    Text("\(ChapterNames.name(c)) · verset \(child.paths[c]?.verse ?? 1) · \(child.minutes) min")
                    Button {route=c} label:{Text("C’est parti !").frame(maxWidth:.infinity)}.buttonStyle(.borderedProminent)
                    ProgressView(value:Double(child.chapters.filter{child.paths[$0]?.learned==true}.count),total:Double(max(1,child.chapters.count)))
                }.padding().background(.white,in:RoundedRectangle(cornerRadius:20))
                LazyVGrid(columns:[GridItem(.flexible()),GridItem(.flexible())],spacing:12){
                    tile("📖","Mes sourates",0)
                    tile("🎮","Mes jeux",-1)
                    tile("🎙️","Je récite seul",-2)
                    tile(child.symbol,"Mon univers",-3)
                    tile("🏆","Mes réussites",-4)
                    tile("💡","Je comprends",-5)
                }
            }.padding()
        }.background(Color(red:1,green:0.975,blue:0.96))
        .navigationDestination(item:$route){n in
            if n>0 {ChildLesson(child:$child,c:n,solo:false)}
            else if n == -1 {
                List{
                    if child.games.isEmpty {Text("Tes parents peuvent activer les jeux.")}
                    ForEach(child.games.sorted(),id:\.self){i in NavigationLink(ChildProfile.gamesList[i]){ChildGame(child:$child,kind:i)}}
                }.navigationTitle("Mes jeux")
            } else if n == -3 {ChildGarden(child:$child)}
            else if n == -4 {
                List{
                    ChildBanner(child:child)
                    Text("⭐ \(child.prizes.count) étoiles · \(child.reviews) révisions")
                    if child.flowers>0 {Text("🏅 Première floraison")}
                    if child.reviews>=3 {Text("🏆 Champion des révisions")}
                    ForEach(child.paths.keys.sorted(),id:\.self){id in
                        if child.paths[id]?.learned==true {Text("📜 Diplôme de \(child.name) · \(ChapterNames.name(id))")}
                    }
                }.navigationTitle("Mes réussites")
            } else {
                List{
                    ForEach(0..<3,id:\.self){group in
                        Section(["À apprendre","En cours","Apprises"][group]){
                            ForEach(child.chapters,id:\.self){id in
                                let status=child.paths[id].map{$0.learned ? 2:1} ?? 0
                                if group==status {
                                    NavigationLink(ChapterNames.name(id)){
                                        if n == -5 {ChildGame(child:$child,kind:6,chapter:id)}
                                        else {ChildLesson(child:$child,c:id,solo:n == -2)}
                                    }
                                }
                            }
                        }
                    }
                }.navigationTitle(n == -5 ? "Je comprends":"Mes sourates")
            }
        }
    }
    private func tile(_ icon:String,_ title:String,_ n:Int)->some View {
        Button{route=n} label:{
            VStack{Text(icon).font(.largeTitle);Text(title).font(.headline).minimumScaleFactor(0.7).lineLimit(1)}
                .frame(maxWidth:.infinity,minHeight:104).background(n%2==0 ? Color.pink.opacity(0.09):Color.indigo.opacity(0.09),in:RoundedRectangle(cornerRadius:20))
        }
    }
}
struct ChildGarden:View {
    @Binding var child:ChildProfile
    var body:some View {
        ScrollView {
            VStack(spacing:18){
                Picker("Univers",selection:$child.world){ForEach(0..<4,id:\.self){i in Text(ChildProfile.worlds[i]).tag(i)}}.pickerStyle(.segmented)
                ChildBanner(child:child)
                HStack{
                    ForEach(-6...0,id:\.self){offset in
                        let date=Calendar.current.date(byAdding:.day,value:offset,to:Date()) ?? Date()
                        let active=child.activity.contains{Calendar.current.isDate($0,inSameDayAs:date)}
                        VStack{Text(date.formatted(.dateTime.weekday(.narrow)));Image(systemName:active ? "checkmark.circle.fill":"circle").foregroundStyle(active ? Color.green:Color.gray)}.frame(maxWidth:.infinity)
                    }
                }
                if child.reviews>0 {
                    GeometryReader {g in
                        ZStack {
                            RoundedRectangle(cornerRadius:20).fill(Color.mint.opacity(0.15))
                            ForEach(0..<min(8,child.reviews),id:\.self){i in
                                let point=child.placements[i] ?? CGPoint(x:0.15+CGFloat(i%4)*0.23,y:i<4 ? 0.3:0.7)
                                Text(["🦋","🌟","🐚","🍄"][child.world]).font(.largeTitle).position(x:point.x*g.size.width,y:point.y*g.size.height)
                                    .gesture(DragGesture(coordinateSpace:.named("bed")).onChanged{v in child.placements[i]=CGPoint(x:min(0.92,max(0.08,v.location.x/g.size.width)),y:min(0.86,max(0.14,v.location.y/g.size.height)))})
                            }
                        }.coordinateSpace(name:"bed")
                    }.frame(height:170)
                    Text("Déplace tes décorations avec le doigt.").font(.caption)
                }
                LazyVGrid(columns:[GridItem(.adaptive(minimum:110))]){
                    ForEach(child.chapters,id:\.self){id in
                        let path=child.paths[id]
                        NavigationLink {ChildLesson(child:$child,c:id,solo:false)} label:{
                            VStack{Text(path==nil ? "＋":path?.learned==true ? child.symbol:["🫘","🌱","🌿","🪴"][min(3,path?.stage ?? 0)]).font(.largeTitle);Text(ChapterNames.name(id)).font(.caption.bold())}.padding(8)
                        }
                    }
                }
            }.padding()
        }.navigationTitle("Mon univers")
    }
}
@MainActor final class KidSound {
    let speech=AVSpeechSynthesizer()
    let deck=ClipDeck()
    var job:Task<Void,Never>?
    func stop(){job?.cancel();speech.stopSpeaking(at:.immediate);deck.stop()}
    func say(_ text:String,arabic:Bool=false){
        stop()
        let u=AVSpeechUtterance(string:text)
        u.voice=AVSpeechSynthesisVoice(language:arabic ? "ar-SA":"fr-FR");u.rate=0.43;speech.speak(u)
    }
    func play(_ c:Int,_ v:Int){
        stop()
        job=Task {
            do {
                let url=try await AudioPlayer.shared.referenceFile(c,v)
                let clip=try await WaveClip.read(url)
                try Task.checkCancellation()
                deck.play([(1,clip)])
            }catch{if !Task.isCancelled {say("Audio indisponible. Vérifie la connexion.")}}
        }
    }
}
struct ChildLesson:View {
    @Binding var child:ChildProfile
    let c:Int
    let solo:Bool
    @State private var sound=KidSound()
    @State private var voice=RecitationController(notifyError:{})
    @State private var message=""
    @State private var busy=false
    @State private var ended=false
    @State private var freeVerse=1
    @State private var hidden=true
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    private var path:ChildPath {child.paths[c] ?? ChildPath()}
    private var stage:Int {solo ? 3:path.stage}
    private var v:Int {solo || (path.due ?? .distantPast)>Date() ? freeVerse:path.verse}
    private var count:Int {ChildProfile.catalog.first{$0.id==c}?.verseCount ?? 0}
    private var prompt:String {["Écoute le verset","Répète après le récitateur","Mémorise sans regarder","Récite tout seul","Révise ce verset"][stage]}
    private func advance(_ token:String,parent:Bool=false){
        guard token==path.key,!ended else{return}
        sound.stop()
        if solo || (path.due ?? .distantPast)>Date() {if freeVerse<count {freeVerse+=1}else{ended=true};return}
        var next=path
        next.advance(key:token,count:count,date:Date(),assisted:parent)
        if next==path {ended=true;return}
        child.prizes.insert("\(c)-\(token)")
        hidden=true
        child.activity.append(Date())
        child.paths[c]=next
        if next.learned && next.verse==1 {ended=true}
        message=""
    }
    var body:some View {
        ScrollView {
            VStack(spacing:18){
                ChildBanner(child:child)
                if ended {
                    Text("Bravo \(child.name) !").font(.title.bold())
                    Text("Ton parcours est enregistré.")
                    if path.learned {Text(child.symbol).font(.system(size:72));Text("Une réussite de plus !")}
                    else {Text("🌱").font(.system(size:72));Text("Ta plante grandit")}
                    Button("Retour"){dismiss()}
                } else {
                    Text("\(ChapterNames.name(c)) · \(v) / \(count)").font(.headline)
                    ProgressView(value:Double(v-1),total:Double(max(1,count)))
                    Button(prompt,systemImage:"speaker.wave.2"){sound.say(prompt)}.disabled(voice.active)
                    if stage<2 || (stage==2 && !hidden) {ArabicExcerpt(reference:"\(c):\(v)",selected:[])} else {Image(systemName:"eye.slash").font(.largeTitle).padding()}
                    Button("Écouter le verset",systemImage:"headphones"){sound.play(c,v)}.disabled(voice.active)
                    if stage==2 {Button(hidden ? "Un indice":"Masquer"){hidden.toggle()}}
                    let token=path.key
                    if stage<3 {
                        Button("J’ai terminé"){advance(token)}
                    }else{
                        Button(voice.active ? "Terminer":"À moi !",systemImage:"mic.fill"){
                            sound.stop();busy=true
                            Task{
                                defer{busy=false}
                                if !voice.active {
                                    voice.privatePractice=true
                                    await voice.start(passage:.init(chapter:c,firstVerse:v,lastVerse:v))
                                    message=voice.error ?? ""
                                }else{
                                    let expected=Set(ArabicExcerpt.words("\(c):\(v)").map{$0.0})
                                    await voice.stop()
                                    if let take=voice.lastTake,!expected.isEmpty,expected.isSubset(of:take.words),take.faults.isEmpty {advance(token)}
                                    else{message="On réessaie ensemble ? Un parent peut aussi valider."}
                                }
                            }
                        }
                        if !voice.active {
                            Button("Validation parentale",systemImage:"lock"){Task{if await FamilyShelf.authorize(){advance(token,parent:true)}}}
                        }
                        Text(message).font(.caption)
                    }
                    if let due=path.due {Text("Révision le \(due.formatted(date:.abbreviated,time:.omitted))").font(.caption)}
                }
            }.padding().buttonStyle(.borderedProminent).controlSize(.large).disabled(busy)
        }.keepReading().navigationTitle("Mon aventure").onAppear{
            if !solo {child.current=c;if child.paths[c]==nil {child.paths[c]=ChildPath()}}
        }.task(id:"\(stage)-\(v)"){if child.spoken && !ended {sound.say(prompt)}}
        .task{try? await Task.sleep(for:.seconds(child.minutes*60));if !Task.isCancelled {ended=true;sound.stop();await voice.stop()}}
        .onChange(of:phase){if phase == .background {sound.stop();Task{await voice.stop()}}}
        .onDisappear{sound.stop();Task{await voice.stop()}}
    }
}
