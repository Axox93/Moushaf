import SwiftUI
import AVFoundation

@MainActor struct GardenLesson:View {
    @Binding var child:ChildProfile
    let c:Int
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scene
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var voice=RecitationController(notifyError:{})
    @State private var player:AVAudioPlayer?
    @State private var job:Task<Void,Never>?
    @State private var steps=[GardenProgress.Step]()
    @State private var position=0
    @State private var phase=0
    @State private var paused=false
    @State private var pulse=false
    @State private var tracking:String?
    @State private var message=""
    @State private var finished=false
    @State private var firstWin=false
    @State private var waiting=false
    @State private var retryTime:TimeInterval=0
    @State private var cycleID=UUID()
    @State private var transition=false
    @State private var hidden=false
    @State private var leaving=false
    @State private var turnLeft=0
    private var options:GardenProgress{child.journey}
    private var total:Int{ChildProfile.catalog.first{$0.id==c}?.verseCount ?? 0}
    private var v:Int{steps.indices.contains(position) ? steps[position].verse:options.start(c)}
    private var ref:String{"\(c):\(v)"}
    private var moving:Bool{!reduced && child.still != true}
    private var world:Int{(GardenProgress.route.firstIndex(of:c) ?? 0)/10%6}
    private var title:String{["J’écoute","Je répète avec les enfants","À mon tour !","Bravo !"][phase]}
    private var hue:Color{phase==1 ? Color(red:0.94,green:0.29,blue:0.36):.purple}
    private var ink:Color{Color(red:0.47,green:0.08,blue:0.30)}
    var body:some View {
        ZStack{
            GardenLandscape(world:world,moving:moving,slow:true).ignoresSafeArea()
            VStack(spacing:12){
                HStack{
                    Button{exit()}label:{Image(systemName:"chevron.left").frame(width:44,height:44)}.accessibilityLabel("Retour au jardin")
                    Spacer()
                    VStack{Text(ChapterNames.name(c)).font(.title2.bold());Text("\(v) / \(total)").font(.headline)}
                    Spacer()
                    Button{hidden.toggle()}label:{Image(systemName:hidden ? "eye.slash":"eye").frame(width:44,height:44)}.accessibilityLabel(hidden ? "Afficher":"Masquer")
                }.foregroundStyle(ink).padding(.horizontal,6).background(.white.opacity(0.91),in:Capsule())
                versePanel
                badge
                if !message.isEmpty {Text(message).font(.caption.bold()).multilineTextAlignment(.center).foregroundStyle(ink).padding(8).background(.white.opacity(0.93),in:RoundedRectangle(cornerRadius:12))}
                Spacer(minLength:0)
                Text(phase==3 ? "🌸":phase==0 ? "🌱":"🌷").font(.system(size:72)).scaleEffect(phase==3 ? 1.15:1).animation(moving ? .spring():nil,value:phase)
                if finished {Button("Retour au jardin"){exit()}.buttonStyle(.borderedProminent).tint(ink)}
                else {controls}
            }.padding(.horizontal,16).padding(.vertical,8)
            if firstWin && moving {GardenStars().allowsHitTesting(false)}
        }.task{
            guard steps.isEmpty else{return}
            hidden=options.hide
            steps=options.plan(from:options.start(c),total:total)
            guard !steps.isEmpty else{message="Passage indisponible";return}
            if moving {withAnimation(.easeInOut(duration:0.9).repeatForever()){pulse=true}}
            launch(0)
        }.onChange(of:scene){_,p in if p == .background || (p == .inactive && phase != 2) {halt()}}
        .onDisappear{if !leaving {halt()}}
        .interactiveDismissDisabled()
    }
    private var versePanel:some View {
        ScrollViewReader{proxy in
            ScrollView{
                if hidden {Text("•••").font(.largeTitle).foregroundStyle(ink).padding(30)}
                else {
                    ArabicWordFlow(spacing:6){
                        ForEach(VerseCorpus.words(ref),id:\.id){w in
                            TajwidWord(id:w.id,size:34,gardenColors:true).padding(2)
                                .background(tracking==w.id ? Color.orange.opacity(0.24):.clear,in:RoundedRectangle(cornerRadius:6)).id(w.id)
                        }
                    }.padding(14)
                }
            }.frame(maxWidth:.infinity,minHeight:112,maxHeight:300)
                .background(.white,in:RoundedRectangle(cornerRadius:24))
                .onChange(of:tracking){_,id in if let id {proxy.scrollTo(id,anchor:.center)}}
        }
    }
    private var badge:some View {
        VStack(spacing:6){
            Image(systemName:["speaker.wave.2.fill","waveform","mic.fill","sparkles"][phase])
                .font(.title).foregroundStyle(.white).frame(width:66,height:66)
                .background(hue.gradient,in:Circle())
                .background(Circle().fill(hue.opacity(0.28)).scaleEffect(pulse && !paused ? 1.25:1))
                .symbolEffect(.variableColor,isActive:moving && phase==1 && !paused)
            Text(paused ? "En pause":phase==2 ? "\(title) · \(turnLeft) s":title).font(.headline).foregroundStyle(ink)
                .padding(.horizontal,15).padding(.vertical,7).background(.white.opacity(0.95),in:Capsule())
        }
    }
    private var controls:some View{
        HStack{
            Button{launch(previous())}label:{Image(systemName:"backward.end.fill").frame(width:48,height:48)}.disabled(position==0).accessibilityLabel("Précédent")
            Spacer()
            Button{launch(position)}label:{Image(systemName:"arrow.counterclockwise").frame(width:48,height:48)}.accessibilityLabel("Réécouter")
            Spacer()
            Button{
                if waiting {advance()}
                else if paused {launch(position,resume:true)}
                else {halt()}
            }label:{Image(systemName:paused || waiting ? "play.fill":"pause.fill").frame(width:48,height:48)}.accessibilityLabel(paused || waiting ? "Lecture":"Pause")
            Spacer()
            Button{if waiting {advance()}else{skip()}}label:{Image(systemName:"forward.end.fill").frame(width:48,height:48)}.accessibilityLabel("Suivant")
        }.font(.title2).foregroundStyle(ink).padding(.horizontal,20).background(.white.opacity(0.95),in:Capsule()).disabled(transition)
    }
    func previous()->Int{
        var i=max(0,position-1)
        while i>0 && steps[i].verse==v {i-=1}
        return i
    }
    func skip(){
        guard let i=steps.indices.first(where:{$0>position && steps[$0].verse != v}) else{exit();return}
        launch(i)
    }
    func advance(){if position+1<steps.count {launch(position+1)}}
    func halt(){
        guard !paused,!finished,!waiting else{return}
        retryTime=player?.currentTime ?? 0
        cycleID=UUID();job?.cancel();player?.stop();player=nil;paused=true;tracking=nil
        if !transition {
            transition=true
            Task{await voice.stop();transition=false}
        }
    }
    func exit(){
        guard !leaving else{return}
        leaving=true;job?.cancel();player?.stop()
        Task{await voice.stop();dismiss()}
    }
    func launch(_ i:Int,resume:Bool=false){
        guard steps.indices.contains(i),!leaving else{return}
        if !resume {retryTime=0}
        let token=UUID();cycleID=token
        job?.cancel();player?.stop();player=nil;waiting=false;paused=false;transition=true
        job=Task{
            await voice.stop()
            transition=false
            guard !Task.isCancelled,!leaving else{return}
            position=i
            do{
                while !Task.isCancelled && !leaving {
                    let step=steps[position]
                    child.journey.chapter=c;child.journey.verse=step.verse;child.journey.resume=true
                    message="";phase=0;tracking=nil
                    try await playVerse(token)
                    try Task.checkCancellation()
                    if options.turn {try await myTurn()}
                    try Task.checkCancellation()
                    phase=3;tracking=nil
                    if step.credit {
                        let fresh=child.journey.record(c,step.verse,total:total)
                        if fresh {
                            firstWin=true
                            child.activity.append(Date())
                            child.prizes.insert("garden-\(c)")
                            if child.paths[c]?.learned != true {
                                var path=ChildPath();path.stage=4;path.due=Calendar.current.date(byAdding:.day,value:1,to:Date())
                                child.paths[c]=path
                            }
                        }
                    }
                    if position+1==steps.count {
                        finished=true
                        child.journey.resume=false
                        if !options.complete.contains(c) {
                            let next=options.start(c)
                            child.journey.verse=next;child.journey.resume=true
                        }
                        if firstWin {message="Une nouvelle fleur dans ton jardin !"}
                        else if !options.complete.contains(c) {message="Portion terminée · suite au verset \(child.journey.verse)"}
                        return
                    }
                    try await Task.sleep(for:.milliseconds(850))
                    if !options.automatic && steps[position+1].verse != step.verse {waiting=true;return}
                    position+=1
                }
            }catch{
                guard !Task.isCancelled else{return}
                player?.stop();tracking=nil;paused=true
                message="Lecture indisponible. Vérifie la connexion puis touche Lecture pour réessayer."
            }
        }
    }
    func playVerse(_ token:UUID)async throws{
        var cues=GardenAudio.times[ref] ?? []
        let suspect=ref=="37:130" || ref=="2:146" || cues.isEmpty || (cues.first?[0] ?? 0)<0
        let minshawi=Reciter("Minshawy_Murattal_128kbps","Al-Minshawi")
        let file:URL
        do{
            if suspect {throw CocoaError(.fileReadCorruptFile)}
            file=try await GardenAudio.fetch(c,v)
        }catch{
            try Task.checkCancellation()
            file=try await AudioPlayer.shared.referenceFile(c,v,using:minshawi)
            cues=minshawi.timings(chapter:c,verse:v)
        }
        try Task.checkCancellation()
        let audio=try AVAudioPlayer(contentsOf:file)
        let session=AVAudioSession.sharedInstance()
        try session.setCategory(.playback,mode:.spokenAudio);try session.setActive(true)
        player=audio;defer{audio.stop();if cycleID==token {player=nil;tracking=nil}}
        if retryTime>0 && retryTime<audio.duration {audio.currentTime=retryTime}
        retryTime=0
        let safe = !cues.isEmpty && cues.allSatisfy{$0.count==3 && Double($0[2])<=audio.duration*1000+120}
        if !options.voices && !safe && cues.contains(where:{$0[0]<0}) {throw CocoaError(.fileReadCorruptFile)}
        if options.voices && (!safe || !cues.contains(where:{$0[0]<0})) {message="Répétition guidée indisponible pour ce verset."}
        guard audio.play() else{throw CocoaError(.fileReadUnknown)}
        while audio.isPlaying {
            try Task.checkCancellation()
            let ms=Int(audio.currentTime*1000)
            if safe,let cue=cues.first(where:{$0[1]<=ms && ms<$0[2]}) {
                if cue[0]<0 && !options.voices {
                    if let next=cues.first(where:{$0[1]>ms && $0[0]>0}) {audio.currentTime=Double(next[1])/1000}
                    else {audio.stop();return}
                }else{phase=cue[0]<0 ? 1:0;tracking="\(ref):\(abs(cue[0]))"}
            }else{tracking=nil}
            try await Task.sleep(for:.milliseconds(32))
        }
        try Task.checkCancellation()
        guard audio.currentTime==0 || audio.currentTime+0.15>=audio.duration else{throw CocoaError(.fileReadUnknown)}
    }
    func myTurn()async throws{
        phase=2;turnLeft=options.seconds;message=""
        let permitted=await AVAudioApplication.requestRecordPermission()
        try Task.checkCancellation()
        var recorder:AVAudioEngine?
        defer{recorder?.stop()}
        if permitted && options.correction {
            voice.privatePractice=true
            voice.allowedWordIDs=Set(VerseCorpus.words(ref).map(\.id))
            await voice.start(passage:.init(chapter:c,firstVerse:v,lastVerse:v))
            try Task.checkCancellation()
        }else if permitted {
            do {
                let s=AVAudioSession.sharedInstance()
                try s.setCategory(.record,mode:.measurement);try s.setActive(true)
                let engine=AVAudioEngine()
                let node=engine.inputNode
                if node.outputFormat(forBus:0).sampleRate>0 {
                    node.installTap(onBus:0,bufferSize:1024,format:nil){_,_ in }
                    try engine.start();recorder=engine
                }
            }catch{message="Répète à voix haute, sans micro."}
        }
        if !voice.active && recorder==nil {message="Répète à voix haute, sans micro."}
        for t in (1...options.seconds).reversed(){
            turnLeft=t
            try await Task.sleep(for:.seconds(1))
        }
        recorder?.stop()
        if voice.active {
            await voice.stop()
            if let fault=voice.lastTake?.faults.first {
                tracking=fault.location.wordID
                message="À réécouter ensemble · mot \(fault.location.word)"
                try await Task.sleep(for:.seconds(2))
            }
        }
    }
}
private struct GardenStars:View {
    @State private var down=false
    var body:some View {
        GeometryReader{g in
            ForEach(0..<24,id:\.self){i in
                Image(systemName:"star.fill").foregroundStyle(.yellow).shadow(radius:1)
                    .position(x:g.size.width*CGFloat((i*37)%101)/100,y:down ? g.size.height+28 : -30)
                    .animation(.easeIn(duration:1.6).delay(Double(i%8)*0.1),value:down)
            }
        }.onAppear{down=true}
    }
}
