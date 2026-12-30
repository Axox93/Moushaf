import SwiftUI
import AVFoundation

extension ChildProfile {
    mutating func water(_ c:Int){
        guard let d=drops,d>0 else{return}
        drops=d-1
        var values=watering ?? [:];values[c,default:0]+=1;watering=values
    }
}
struct Petals:View {
    let child:ChildProfile
    let c:Int
    var body:some View {
        let n=ChildProfile.catalog.first{$0.id==c}?.verseCount ?? 1
        let done=child.knownVerses(c)
        HStack(spacing:4){
            ForEach(0..<min(n,10),id:\.self){i in Image(systemName:"camera.macro").foregroundStyle(done*min(n,10)>i*n ? Color.pink:Color.gray.opacity(0.3))}
            Text("\(done)/\(n)").font(.caption)
        }.accessibilityElement(children:.combine)
    }
}
struct ChildChapters:View {
    @Binding var child:ChildProfile
    let solo:Bool
    @State private var sound=KidSound()
    var body:some View {
        List {
            ForEach([1,0,2],id:\.self){group in
                Section(["À découvrir","En cours","Apprises"][group]){
                    ForEach(child.chapters,id:\.self){id in
                        let status=child.paths[id].map{$0.learned ? 2:1} ?? 0
                        if group==status {
                            HStack{
                                NavigationLink{ChildLesson(child:$child,c:id,solo:solo)}label:{VStack(alignment:.leading){Text(ChapterNames.name(id)).bold();Petals(child:child,c:id)}}
                                Button{sound.say(ChapterNames.name(id))}label:{Image(systemName:"speaker.wave.2.fill").frame(width:56,height:56)}.buttonStyle(.borderless).accessibilityLabel("Écouter le nom")
                            }
                        }
                    }
                }
            }
        }.navigationTitle(solo ? "Je récite":"Mes sourates").onDisappear{sound.stop()}
    }
}
struct ChildLesson:View {
    @Binding var child:ChildProfile
    let c:Int
    let solo:Bool
    @State private var sound=KidSound()
    @State private var memo=AnnotationAudio()
    @State private var voice=RecitationController(notifyError:{})
    @State private var message=""
    @State private var busy=false
    @State private var ended=false
    @State private var freeVerse=1
    @State private var visible=false
    @State private var hint=false
    @State private var plays=0
    @State private var tries=0
    @State private var retry=0
    @State private var earned=false
    @State private var watered=false
    @State private var start=Date()
    @State private var variant=0
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduced
    private var path:ChildPath {child.paths[c] ?? ChildPath()}
    private var free:Bool {solo || (path.due ?? .distantPast)>Date()}
    private var stage:Int {solo ? 3:path.stage}
    private var v:Int {free ? freeVerse:path.verse}
    private var ref:String {"\(c):\(v)"}
    private var count:Int {ChildProfile.catalog.first{$0.id==c}?.verseCount ?? 0}
    private var line:String {KidSound.lines[ended ? 5:stage][variant]}
    private var words:[QuranWord]{VerseCorpus.words(ref)}
    private var recording:Bool {memo.recorder != nil || voice.active}
    private func quiet(){sound.stop();memo.stop()}
    private func advance(parent:Bool=false){
        guard !ended,!words.isEmpty,!recording,count>0 else{return}
        quiet()
        if free {ended=true;return}
        var next=path
        let key=path.key
        next.advance(key:key,count:count,date:Date(),assisted:parent)
        guard next != path else {return}
        let finish=stage>=3
        let fresh=child.prizes.insert("\(c)-\(key)").inserted
        if finish && fresh {child.drops=(child.drops ?? 0)+1;earned=true}
        child.activity.append(Date());child.paths[c]=next
        visible=false;hint=false;message=""
        ended=finish
    }
    private func listen(){
        if sound.playing {sound.toggle();return}
        quiet()
        sound.play(c,v){plays+=1}
    }
    private func mic(){
        quiet();busy=true
        Task {
            defer {busy=false}
            if !voice.active {
                voice.privatePractice=true
                await voice.start(passage:.init(chapter:c,firstVerse:v,lastVerse:v))
                message=voice.error ?? ""
            }else{
                let ids=Set(words.map(\.id))
                await voice.stop();tries+=1
                if let take=voice.lastTake,!ids.isEmpty,ids.isSubset(of:take.words),take.faults.isEmpty {
                    advance()
                }else {
                    message="Essaie encore ou demande à un parent."
                    sound.instruction(KidSound.lines[6][0],for:child,automatic:true)
                }
            }
        }
    }
    private func main(_ text:String,_ icon:String,_ color:Color,action:@escaping ()->Void)->some View {
        Button(action:action){
            VStack(spacing:9){
                LittleIcon(icon=="mic.fill" ? 1:0,112)
                    .overlay{if icon=="pause.circle.fill"{Image(systemName:icon).font(.largeTitle).foregroundStyle(.pink).background(.white,in:Circle())}}
                    .scaleEffect(sound.playing && !sound.paused && !reduced && child.still != true ? 1.08:1)
                    .animation(reduced || child.still==true ? nil:.easeInOut(duration:0.4),value:sound.playing)
                Text(text).font(.title3.bold()).foregroundStyle(.white).frame(maxWidth:.infinity,minHeight:56).background(color.gradient,in:Capsule())
            }.frame(maxWidth:.infinity).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel(text)
    }
    private var verse:some View {
        VStack(spacing:10){
            Text(["J’écoute","Je répète","De mémoire","Je récite","Je révise"][stage]).font(.title.bold())
            if stage<2 || visible {
                ArabicExcerpt(reference:ref,selected:[],size:38,tracking:sound.tracking).padding(10).background(.white,in:RoundedRectangle(cornerRadius:20))
            }else{
                Button{visible=true}label:{
                    ZStack{LittleIcon(2,122)
                        if hint,let first=words.first {TajwidWord(id:first.id,size:34)}else{Text("?").font(.largeTitle.bold())}
                    }
                }.accessibilityLabel("Revoir le verset")
                Button("💡 Un indice"){hint=true;quiet();if !AudioPlayer.shared.reciter.timings(chapter:c,verse:v).isEmpty {sound.play(c,v,word:1)}}.frame(minHeight:56).disabled(recording)
            }
            if stage>=2 {Button(visible ? "Cacher le verset":"Revoir le verset"){visible.toggle()}.frame(minHeight:56)}
        }
    }
    @ViewBuilder private var actions:some View {
        if stage==0 {
            main(sound.loading ? "Chargement…":sound.playing ? (sound.paused ? "Reprendre":"Pause"):"Écouter le verset",sound.playing && !sound.paused ? "pause.circle.fill":"headphones",.pink,action:listen)
            if plays>0 {
                Button("Encore"){quiet();sound.play(c,v){plays+=1}}.frame(minHeight:56)
                if plays>=2 {Text("Tu as écouté le verset \(plays) fois !")}
                Button("Je continue"){advance()}.buttonStyle(.borderedProminent).controlSize(.large)
            }
        }else if stage==1 {
            main(memo.recorder==nil ? "À moi !":"Terminer","mic.fill",.purple){
                sound.stop();memo.record()
            }
            if memo.draft != nil && memo.recorder==nil {Button("Je réécoute"){sound.stop();memo.hear()}.frame(minHeight:56)}
            Text("Tu peux aussi répéter sans micro.").font(.caption)
            Button("Je continue"){advance()}.buttonStyle(.borderedProminent).controlSize(.large).disabled(recording)
        }else if stage==2 {
            main("Je récite","mic.fill",.purple){advance()}
        }else{
            main(voice.active ? "Terminer":"Je récite","mic.fill",.purple,action:mic)
            if !voice.active {
                Button("J’ai essayé sans micro"){
                    quiet();tries+=1;ended=true
                }.frame(minHeight:56)
                Button("Validation parentale",systemImage:"lock"){Task{if await FamilyShelf.authorize(){advance(parent:true)}}}
            }
        }
        if stage>0 && !recording {
            Button(sound.playing ? (sound.paused ? "Reprendre":"Pause"):"Réécouter",systemImage:"headphones",action:listen).frame(minHeight:56)
        }
        Text(message+sound.message+memo.message).font(.caption)
    }
    private var completion:some View {
        VStack(spacing:18){
            Text(earned ? "Bravo \(child.name) !":"Merci pour ton effort !").font(.title.bold())
            LittleIcon(watered ? 5:6,110)
            Text(earned ? "Tu as terminé ta mission !":"Tu as essayé. On pourra reprendre ensemble.")
            if earned && !watered {Button("💧 Arroser ma fleur"){child.water(c);watered=true}.buttonStyle(.borderedProminent)}
            Button("Terminer"){dismiss()}.frame(minHeight:56)
            if !free || freeVerse<count {
                Button("Continuer"){
                    if free {freeVerse+=1}
                    quiet();memo.close();memo=AnnotationAudio()
                    earned=false;watered=false;ended=false;plays=0;message="";start=Date()
                }.frame(minHeight:56)
            }
        }
    }
    var body:some View {
        ScrollViewReader{proxy in
            ScrollView {
                VStack(spacing:14){
                    Petals(child:child,c:c)
                    ChildBanner(child:child).frame(height:60,alignment:.bottom).clipped().clipShape(RoundedRectangle(cornerRadius:16))
                    if ended {completion}
                    else if words.isEmpty {
                        Button("Texte indisponible · Réessayer"){retry+=1}.id(retry)
                        NavigationLink("Sons des lettres"){ChildGame(child:$child,kind:4)}
                    }else{
                        verse
                        actions
                        if child.approved?.contains(c)==true {
                            NavigationLink("Je comprends"){ChildGame(child:$child,kind:6,chapter:c)}
                        }
                    }
                }.padding().disabled(busy)
            }.onChange(of:sound.tracking){if let id=sound.tracking,words.count>12 {proxy.scrollTo(id,anchor:.center)}}
        }.background(Color(red:1,green:0.97,blue:0.96))
        .navigationTitle("\(ChapterNames.name(c)) · \(v)/\(count)").navigationBarTitleDisplayMode(.inline)
        .toolbar{if child.guidance != 2 {Button{quiet();sound.instruction(line,for:child)}label:{LittleIcon(7,40).frame(width:56,height:56).contentShape(Rectangle())}.accessibilityLabel("Réécouter la consigne").disabled(recording)}}
        .keepReading()
        .onAppear{if !solo {child.current=c;if child.paths[c]==nil {child.paths[c]=ChildPath()}}}
        .task(id:"\(stage)-\(v)-\(ended)"){
            variant=Int.random(in:0...1)
            if !words.isEmpty {sound.instruction(ended && !earned ? "Merci pour ton effort.":line,for:child,automatic:true)}
        }
        .task(id:start){
            try? await Task.sleep(for:.seconds(child.minutes*60))
            if !Task.isCancelled && !ended {message="Tu peux faire une pause ou continuer à ton rythme."}
        }
        .onChange(of:phase){if phase == .background {quiet();Task{await voice.stop()}}}
        .onDisappear{sound.stop();memo.close();Task{await voice.dispose()}}
    }
}
