import AVFoundation
import SwiftUI

struct VoiceAnchor:Codable,Sendable {
    let word:String
    let end:Double
    var ref:String {word.split(separator:":").prefix(2).joined(separator:":")}
}
struct VoiceSlice:Sendable {
    let url:URL
    let range:Range<Double>
    let word:Range<Double>?
    var marker:Double? {word.map {($0.lowerBound-range.lowerBound)/(range.upperBound-range.lowerBound)}}
}
extension RecordedTake {
    // Only observed boundaries. Never prorate a recording by word count.
    func slice(_ wordID:String)->VoiceSlice? {
        guard let url=RecitationFiles.url(filename),let alignment,seconds.isFinite,seconds>0 else {return nil}
        let ref=wordID.split(separator:":").prefix(2).joined(separator:":")
        var marks:[VoiceAnchor]=[]
        for mark in alignment where mark.end.isFinite && mark.end>0 && mark.end<=seconds+0.12 {
            if marks.last?.word==mark.word || mark.end <= (marks.last?.end ?? 0) {continue}
            marks.append(mark)
        }
        guard let i=marks.lastIndex(where:{$0.word==wordID}) ?? marks.lastIndex(where:{$0.ref==ref}) else {return nil}
        var first=i,last=i
        while first>0 && marks[first-1].ref==ref {first-=1}
        while last+1<marks.count && marks[last+1].ref==ref {last+=1}
        let start=first==0 ? 0 : marks[first-1].end
        let end=last==marks.count-1 ? seconds : min(seconds,marks[last].end)
        guard end-start>0.08 else {return nil}
        let a=i==first ? start : marks[i-1].end,b=min(end,marks[i].end)
        let n=Int(wordID.split(separator:":").last ?? "") ?? 0
        let adjacent=i==first ? n==1 : marks[i-1].word=="\(ref):\(n-1)"
        let exact=marks[i].word==wordID && adjacent && b-a>0.1 && b-a<6
        return VoiceSlice(url:url,range:start..<end,word:exact ? a..<b : nil)
    }
}
@MainActor extension LearningProgramStore {
    func recordedSession(_ take:String?,annotation:UUID?=nil)->RecordedTake? {
        (archive.recitationPractices ?? []).last {row in
            guard row.profileID==archive.profileID else {return false}
            if let annotation {return row.recording?.annotationEvents?[annotation.uuidString] != nil}
            return row.id==take
        }?.recording
    }
    func rejectOccurrence(_ item:RecitationAlert)throws {
        guard archive.confirmedVoiceEvents?.contains(item.id)==true,
              let i=archive.errors.firstIndex(where:{$0.profileID==archive.profileID && $0.wordID==item.location.wordID && $0.category==item.label}) else {return}
        var next=archive
        if next.errors[i].dates.count<=1 {
            next.errors[i].recognitionError=true
        } else {
            next.errors[i].dates.removeLast()
            if let date=next.errors[i].dates.last,let correction=next.errors[i].corrections.last,correction>=date {next.errors[i].corrected=true}
        }
        try commit(next)
    }
    func linkClip(_ id:UUID,take:String?,event:String)throws {
        var next=archive
        guard let i=next.recitationPractices?.firstIndex(where:{$0.id==take && $0.profileID==archive.profileID}),
              var recording=next.recitationPractices?[i].recording else {return}
        var links=recording.annotationEvents ?? [:]
        links[id.uuidString]=event
        recording.annotationEvents=links
        next.recitationPractices?[i].recording=recording
        try commit(next)
    }
}

struct WaveClip:Sendable {
    let data:Data
    let peaks:[CGFloat]
    let duration:Double
    static func read(_ url:URL,range:Range<Double>?=nil)async throws->Self {
        try await Task.detached(priority:.userInitiated) {
            let file=try AVAudioFile(forReading:url)
            let format=file.processingFormat,rate=format.sampleRate
            let length=Double(file.length)/rate
            let start=range?.lowerBound ?? 0,end=min(length,range?.upperBound ?? length)
            guard start>=0,end>start,end-start<=600 else {throw CocoaError(.fileReadCorruptFile)}
            let frames=Int((end-start)*rate)
            file.framePosition=AVAudioFramePosition(start*rate)
            let tmp=FileManager.default.temporaryDirectory.appending(path:UUID().uuidString+".caf")
            defer {try? FileManager.default.removeItem(at:tmp)}
            var peaks=[Float](repeating:0,count:52),offset=0
            do {
                let output=try AVAudioFile(forWriting:tmp,settings:format.settings)
                guard let buffer=AVAudioPCMBuffer(pcmFormat:format,frameCapacity:8192) else {throw CocoaError(.fileReadUnknown)}
                while offset<frames {
                    try file.read(into:buffer,frameCount:AVAudioFrameCount(min(frames-offset,8192)))
                    guard let ptr=buffer.floatChannelData?[0],buffer.frameLength>0 else {break}
                    for i in stride(from:0,to:Int(buffer.frameLength),by:8) {
                        let j=min(51,(offset+i)*52/frames)
                        peaks[j]=max(peaks[j],abs(ptr[i]))
                    }
                    try output.write(from:buffer)
                    offset+=Int(buffer.frameLength)
                }
            }
            guard offset>0 else {throw CocoaError(.fileReadUnknown)}
            let top=max(0.001,peaks.max() ?? 0)
            return WaveClip(data:try Data(contentsOf:tmp),peaks:peaks.map {CGFloat(sqrt($0/top))},duration:Double(offset)/rate)
        }.value
    }
}
@MainActor @Observable final class ClipDeck {
    var playing=0
    var time:Double=0
    var rate:Float=1 {didSet {player?.rate=rate}}
    var error:String?
    private var player:AVAudioPlayer?
    private var job:Task<Void,Never>?
    var paused=false
    var loop=false
    func seek(_ seconds:Double){
        guard let player else {return}
        player.currentTime=min(max(0,player.duration-0.05),max(0,seconds))
        time=player.currentTime
    }
    func togglePause(){
        guard let player else {return}
        paused.toggle()
        if paused {player.pause()} else if player.currentTime<player.duration && time<player.duration {_=player.play()}
    }
    func stop() {paused=false;job?.cancel();job=nil;player?.stop();player=nil;playing=0;time=0}
    func play(_ clips:[(Int,WaveClip)]) {
        let same=clips.count==1 && playing==clips.first?.0
        stop()
        guard !same else {return}
        error=nil
        job=Task {
            do {
                await AudioSessionCoordinator.shared.stopForPlayback()
                try Task.checkCancellation()
                try AVAudioSession.sharedInstance().setCategory(.playback,mode:.spokenAudio)
                try AVAudioSession.sharedInstance().setActive(true)
                repeat {
                for (offset,entry) in clips.enumerated() {
                    let (id,clip)=entry
                    if offset>0 {
                        for _ in 0..<20 {
                            while paused {try await Task.sleep(for:.milliseconds(50))}
                            try await Task.sleep(for:.milliseconds(50))
                        }
                    }
                    try Task.checkCancellation()
                    let p=try AVAudioPlayer(data:clip.data)
                    p.enableRate=true;p.rate=rate
                    player=p;playing=id;time=0
                    guard p.play() else {throw CocoaError(.fileReadUnknown)}
                    while p.isPlaying || paused {time=p.currentTime;try await Task.sleep(for:.milliseconds(50))}
                    time=p.duration
                }
                } while loop
                if !Task.isCancelled {stop()}
            } catch is CancellationError {} catch {self.error="Lecture impossible.";stop()}
        }
    }
}
struct WaveRow:View {
    let clip:WaveClip
    let id:Int
    let deck:ClipDeck
    var marker:Double?=nil
    private func duration(_ t:Double)->String {String(format:"%d:%02d",Int(t)/60,Int(t)%60)}
    var body:some View {
        let time=deck.playing==id ? deck.time : 0
        HStack(spacing:12) {
            Button {deck.play([(id,clip)])} label:{
                Image(systemName:deck.playing==id ? "stop.fill":"play.fill").frame(width:42,height:42).foregroundStyle(.white).background(Palette.brand,in:Circle())
            }.accessibilityLabel(deck.playing==id ? "Arrêter":"Écouter")
            VStack(spacing:3) {
                GeometryReader {g in
                    HStack(spacing:2) {
                        ForEach(clip.peaks.indices,id:\.self) {i in
                            Capsule().fill(Double(i)/52 < time/clip.duration ? Palette.burgundy : Color.secondary.opacity(0.35)).frame(height:max(3,clip.peaks[i]*32))
                        }
                    }.frame(height:40)
                    if let marker {Rectangle().fill(.orange).frame(width:2,height:38).overlay(alignment:.top){Circle().fill(.orange).frame(width:8,height:8)}.offset(x:g.size.width*marker)}
                }.frame(height:40)
                HStack {Text(duration(time));Spacer();Text(duration(clip.duration))}.font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            }
        }
    }
}
