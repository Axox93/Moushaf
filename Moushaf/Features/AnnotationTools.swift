import SwiftUI
import AVFoundation

private struct WordRects:PreferenceKey {
    static let defaultValue=[String:CGRect]()
    static func reduce(value:inout [String:CGRect],nextValue:()->[String:CGRect]){value.merge(nextValue()){_,new in new}}
}
struct AnnotationSelection:View {
    let words:[QuranWord]
    @Binding var selected:Set<String>
    let tint:Color
    @State private var rects=[String:CGRect]()
    @State private var base:Set<String>?
    @State private var anchor:Int?
    static func drag(_ ids:[String],from:Int,to:Int,base:Set<String>)->Set<String>{
        guard ids.indices.contains(from),ids.indices.contains(to) else{return base}
        let span=Set(ids[min(from,to)...max(from,to)])
        return base.contains(ids[from]) ? base.subtracting(span):base.union(span)
    }
    private func index(_ p:CGPoint)->Int?{words.firstIndex{rects[$0.id]?.contains(p)==true}}
    var body:some View {
        VStack(alignment:.leading,spacing:9){
            ArabicWordFlow(spacing:4){
                ForEach(words){w in
                    ArabicWordLabel(word:w,size:26).padding(.horizontal,3)
                        .background(selected.contains(w.id) ? tint:.clear,in:RoundedRectangle(cornerRadius:7))
                        .background(GeometryReader{g in Color.clear.preference(key:WordRects.self,value:[w.id:g.frame(in:.named("verse"))])})
                        .accessibilityAddTraits(.isButton).accessibilityAction{if selected.contains(w.id){selected.remove(w.id)}else{selected.insert(w.id)}}
                }
            }.coordinateSpace(name:"verse").onPreferenceChange(WordRects.self){rects=$0}
            .contentShape(Rectangle()).gesture(DragGesture(minimumDistance:0,coordinateSpace:.named("verse")).onChanged{event in
                if base==nil {base=selected;anchor=index(event.startLocation)}
                guard let a=anchor,let b=index(event.location),let base else{return}
                selected=Self.drag(words.map(\.id),from:a,to:b,base:base)
            }.onEnded{_ in base=nil;anchor=nil})
            Label("Touchez les mots à annoter",systemImage:"hand.tap").font(.caption)
            Divider()
            HStack{
                Text(selected.count==1 ? "1 mot sélectionné":"\(selected.count) mots sélectionnés").accessibilityIdentifier("annotation-selected-count")
                Spacer();Button("Tout sélectionner"){selected=Set(words.map(\.id))};Divider().frame(height:15);Button("Effacer"){selected=[]}
            }.font(.caption)
        }.sensoryFeedback(.impact(weight:.light),trigger:selected).studyCard()
    }
}
@MainActor @Observable final class AnnotationAudio {
    let deck=ClipDeck()
    var job:Task<Void,Never>?
    var recorder:AVAudioRecorder?
    var draft:URL?
    var memo:URL?
    var player:AVAudioPlayer?
    var message=""
    var loading=false
    var loops=3
    var tagSet=Set<String>()
    func url(_ id:UUID)->URL {URL.applicationSupportDirectory.appending(path:"annotation-\(id.uuidString).m4a")}
    func load(_ id:UUID){
        tagSet=Set(UserDefaults.standard.stringArray(forKey:"labels."+id.uuidString) ?? [])
        if FileManager.default.fileExists(atPath:url(id).path){memo=url(id)}
    }
    func commit(_ id:UUID)throws{
        stop()
        if let draft {try Data(contentsOf:draft).write(to:url(id),options:[.atomic,.completeFileProtection]);memo=url(id)}
        UserDefaults.standard.set(Array(tagSet),forKey:"labels."+id.uuidString)
    }
    func stop(){job?.cancel();loading=false;deck.stop();recorder?.stop();recorder=nil;player?.stop()}
    func close(){stop();if let draft {try? FileManager.default.removeItem(at:draft)}}
    func hear(){
        stop()
        guard let file=draft ?? memo else{return}
        job=Task {
            await AudioSessionCoordinator.shared.stopForPlayback()
            guard !Task.isCancelled else{return}
            do {
                try AVAudioSession.sharedInstance().setCategory(.playback)
                player=try AVAudioPlayer(contentsOf:file);player?.play()
            }catch{message=error.localizedDescription}
        }
    }
    func record(){
        if recorder != nil {stop();return}
        stop()
        job=Task {
            guard await AVAudioApplication.requestRecordPermission() else {message="Autorise le microphone dans Réglages.";return}
            await AudioSessionCoordinator.shared.stopForPlayback();AudioPlayer.shared.pause()
            guard !Task.isCancelled else{return}
            do {
                let s=AVAudioSession.sharedInstance()
                try s.setCategory(.playAndRecord,mode:.default,options:[.defaultToSpeaker]);try s.setActive(true)
                let file=FileManager.default.temporaryDirectory.appending(path:UUID().uuidString+".m4a")
                let r=try AVAudioRecorder(url:file,settings:[AVFormatIDKey:kAudioFormatMPEG4AAC,AVSampleRateKey:44100,AVNumberOfChannelsKey:1])
                guard r.record() else {throw CocoaError(.fileWriteUnknown)}
                if let draft {try? FileManager.default.removeItem(at:draft)}
                draft=file;recorder=r
            }catch{message=error.localizedDescription}
        }
    }
    static func ranges(_ words:[QuranWord])->[Range<Double>]?{
        guard let first=words.first else{return nil}
        let cues=AudioPlayer.shared.reciter.timings(chapter:first.chapter,verse:first.verse)
        var groups=[Range<Double>](),prev = -2
        for w in words {
            guard let cue=cues.first(where:{$0.count==3 && $0[0]==w.position}),cue[1]>=0,cue[2]>cue[1] else{return nil}
            let start=Double(cue[1])/1000,end=Double(cue[2])/1000
            if prev+1==w.position,let old=groups.last,end>old.upperBound {groups[groups.count-1]=old.lowerBound..<end}
            else {groups.append(start..<end)}
            prev=w.position
        }
        return groups
    }
    func play(_ word:QuranWord,ranges:[Range<Double>]?,count:Int){
        stop();loading=true;message=""
        job=Task {
            do {
                AudioPlayer.shared.pause()
                let url=try await AudioPlayer.shared.referenceFile(word.chapter,word.verse)
                var clips=[(Int,WaveClip)]()
                for r in ranges ?? [] {try Task.checkCancellation();clips.append((1,try await WaveClip.read(url,range:r)))}
                if clips.isEmpty {clips.append((1,try await WaveClip.read(url)))}
                try Task.checkCancellation();loading=false
                deck.play(Array(repeating:clips,count:count).flatMap{$0})
            }catch{if !Task.isCancelled {loading=false;message=error.localizedDescription}}
        }
    }
}
