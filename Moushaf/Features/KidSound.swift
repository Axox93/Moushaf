import SwiftUI
import AVFoundation

@MainActor @Observable final class KidSound {
    let speech=AVSpeechSynthesizer()
    var job:Task<Void,Never>?
    var player:AVAudioPlayer?
    var loading=false
    var playing=false
    var paused=false
    var message=""
    var tracking:String?
    var duration=0.0
    var source=""
    func stop(){
        job?.cancel();speech.stopSpeaking(at:.immediate);player?.stop();player=nil
        playing=false;loading=false;paused=false;tracking=nil;source=""
    }
    func say(_ text:String,arabic:Bool=false){
        stop()
        try? AVAudioSession.sharedInstance().setCategory(.playback,mode:.spokenAudio)
        let u=AVSpeechUtterance(string:text)
        u.voice=AVSpeechSynthesisVoice(language:arabic ? "ar-SA":"fr-FR");u.rate=0.43;speech.speak(u)
    }
    func instruction(_ text:String,for child:ChildProfile,automatic:Bool=false){
        guard child.guidance != 2,(!automatic || child.guidance==0) else{return}
        if let file=Self.file(child.id,text),FileManager.default.fileExists(atPath:file.path){
            stop()
            do {
                try AVAudioSession.sharedInstance().setCategory(.playback,mode:.spokenAudio)
                player=try AVAudioPlayer(contentsOf:file)
                if player?.play()==true{return}
            }catch{}
        }
        say(text)
    }
    static let lines=[
        ["On commence ensemble ? Touche le casque rose.","On reprend là où tu en étais ? Touche le casque."],
        ["À toi maintenant. Prends ton temps.","Écoute, puis répète à ton rythme."],
        ["Essaie de mémoire. Le nuage peut t’aider.","Tu peux demander un indice ou revoir le verset."],
        ["Tu peux réciter tout seul ou demander à un parent.","Quand tu es prêt, touche le micro."],
        ["On révise ensemble ?","Tu veux réécouter ce verset ?"],
        ["Bravo, tu as fini ta mission ! On arrose ta fleur ?","Tu as terminé ta mission ! Tu peux faire une pause."],
        ["Je ne t’ai pas bien entendu. Tu veux réessayer ?","On réécoute le début ensemble ?"]]
    static func file(_ id:UUID,_ text:String)->URL? {
        guard let n=lines.flatMap({$0}).firstIndex(of:text) else{return nil}
        return URL.applicationSupportDirectory.appending(path:"guide-\(id.uuidString)-\(n).m4a")
    }
    func toggle(){
        guard let player else{return}
        if paused {paused = !player.play()} else {player.pause();paused=true}
    }
    func play(_ c:Int,_ v:Int,word:Int?=nil,done:(()->Void)?=nil){
        stop();loading=true;message="";source="\(c):\(v)"
        job=Task {
            do {
                let reciter=AudioPlayer.shared.reciter
                let cues=reciter.timings(chapter:c,verse:v)
                let file=try await AudioPlayer.shared.referenceFile(c,v)
                try Task.checkCancellation()
                let p=try AVAudioPlayer(contentsOf:file)
                var end=p.duration
                if let word {
                    guard let cue=cues.first(where:{$0.count==3 && $0[0]==word && $0[2]>$0[1]}) else {throw CocoaError(.fileReadUnknown)}
                    p.currentTime=Double(cue[1])/1000;end=Double(cue[2])/1000
                }
                try AVAudioSession.sharedInstance().setCategory(.playback,mode:.spokenAudio)
                try AVAudioSession.sharedInstance().setActive(true)
                player=p;loading=false;playing=true;duration=end-p.currentTime
                guard p.play() else{throw CocoaError(.fileReadUnknown)}
                while paused || (p.isPlaying && p.currentTime<end) {
                    tracking=Reciter.position(at:Int(p.currentTime*1000),in:cues).map{"\(c):\(v):\($0)"}
                    try await Task.sleep(for:.milliseconds(40))
                }
                try Task.checkCancellation()
                p.stop();playing=false;tracking=nil;player=nil;done?()
            }catch{if !Task.isCancelled {stop();message="Audio indisponible. Réessaie ou choisis un autre jeu."}}
        }
    }
}
struct GuideCapture:View {
    let id:UUID
    @State private var audio=AnnotationAudio()
    @State private var sound=KidSound()
    @State private var text=""
    @State private var status=""
    var body:some View {
        List{
            Text("Enregistre chaque phrase en laissant des pauses. La voix de l’iPhone prend le relais pour les phrases non enregistrées.")
            ForEach(KidSound.lines.flatMap{$0},id:\.self){line in
                VStack(alignment:.leading){
                    Text(line)
                    HStack{
                        Button(text==line && audio.recorder != nil ? "Arrêter":"Enregistrer"){
                            if audio.recorder != nil {
                                audio.stop()
                                if let src=audio.draft,let dest=KidSound.file(id,text){
                                    do{try Data(contentsOf:src).write(to:dest,options:[.atomic,.completeFileProtection]);status="Consigne enregistrée"}catch{status=error.localizedDescription}
                                }
                                audio.close();text=""
                            }else{sound.stop();text=line;audio.record()}
                        }.disabled(audio.recorder != nil && text != line)
                        Button("Tester"){sound.instruction(line,for:ChildProfile(id:id))}.disabled(audio.recorder != nil)
                    }.buttonStyle(.bordered)
                    if text==line {Text(audio.message).font(.caption)}
                }
            }
        }.navigationTitle("Voix du guide").safeAreaInset(edge:.bottom){Text(status).font(.caption)}.onDisappear{sound.stop();audio.close()}
    }
}
extension ChildProfile {
    var guidance:Int {guideMode ?? (spoken ? 0:2)}
    var skill:Int {readingLevel ?? (level==0 ? 0:2)}
    func knownVerses(_ c:Int)->Int{
        guard let p=paths[c] else{return 0}
        if p.learned {return Self.catalog.first{$0.id==c}?.verseCount ?? 0}
        return max(0,p.verse-1)
    }
    func gamesAvailable()->[Int] {
        let known=chapters.filter{knownVerses($0)>0}
        return games.sorted().filter{i in
            switch i{
            case 4,5:return true
            case 0:return !known.isEmpty
            case 2:return skill>0 && known.count>=2
            case 1:return skill>0 && known.contains{knownVerses($0)>=2}
            case 3:return skill>0 && known.contains{knownVerses($0)>=3}
            default:return false
            }
        }
    }
}
