import Foundation
import AVFoundation
import MediaPlayer
import SwiftUI

struct AudioTrack: Codable, Identifiable, Hashable {
    let id: String
    let reciter: String
    let chapter: Int
    let verse: Int
    let page: Int
    let filename: String
    let source: String
    let license: String

}

@MainActor @Observable final class AudioPlayer: NSObject {
    static let shared = AudioPlayer()
    var reciter=Reciter.all.first {$0.id==UserDefaults.standard.string(forKey:"audioReciter")} ?? Reciter.all[0] {
        didSet {UserDefaults.standard.set(reciter.id,forKey:"audioReciter")}
    }
    private(set) var wordID:String?
    private(set) var timed=false
    var stopRule:ListeningStop = .book
    var continuous:Bool {
        get {stopRule == .chapter}
        set {stopRule=newValue ? .chapter : .verse}
    }
    var batchStatus=""
    var batchTask:Task<Void,Never>?
    var tracks:[AudioTrack]=[]
    var current:AudioTrack?
    var playing=false
    var progress:Double=0
    var duration:Double=0
    var rate:Float=1
    var repeatCount=1
    var loop=false
    var silence:Double=0
    var error:String?
    var downloading=false
    private var downloadGeneration=UUID()
    var onVerse:((AudioTrack)->Void)?
    var allowedReferenceRange:ClosedRange<Int>?
    private var player:AVPlayer?
    private var observer:Any?
    private var completed=0
    private var endObserver:NSObjectProtocol?
    private var interruptionObserver:NSObjectProtocol?
    private var resumeAfterInterruption=false
    private var continuation:Task<Void,Never>?
    private var directory:URL {
        URL.documentsDirectory.appending(path:"Audio",directoryHint:.isDirectory)
    }
    override init() {
        super.init()
        reload()
        let commands=MPRemoteCommandCenter.shared()
        commands.playCommand.addTarget { [weak self] _ in Task { @MainActor in self?.play() }; return .success }
        commands.pauseCommand.addTarget { [weak self] _ in Task { @MainActor in self?.pause() }; return .success }
        commands.nextTrackCommand.addTarget { [weak self] _ in Task { @MainActor in self?.next(1) }; return .success }
        commands.previousTrackCommand.addTarget { [weak self] _ in Task { @MainActor in self?.next(-1) }; return .success }
        interruptionObserver=NotificationCenter.default.addObserver(forName:AVAudioSession.interruptionNotification,object:nil,queue:.main) { [weak self] note in
            let type=(note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt) ?? 0
            let options=(note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt) ?? 0
            Task { @MainActor in
                guard let self else { return }
                if type == AVAudioSession.InterruptionType.began.rawValue { self.resumeAfterInterruption=self.playing;self.pause() }
                else if self.resumeAfterInterruption && AVAudioSession.InterruptionOptions(rawValue:options).contains(.shouldResume) { self.play() }
            }
        }
    }
    func reload() {
        do {
            let url=directory.appending(path:"manifest.json")
            guard FileManager.default.fileExists(atPath:url.path) else { tracks=[];return }
            let decoded=try JSONDecoder().decode([AudioTrack].self,from:Data(contentsOf:url))
            guard decoded.allSatisfy({ Self.validFilename($0.filename) && !$0.source.isEmpty && !$0.license.isEmpty && (1...114).contains($0.chapter) && $0.verse>0 && (1...604).contains($0.page) }) else { throw CocoaError(.fileReadCorruptFile) }
            tracks=decoded.sorted { ($0.reciter,$0.chapter,$0.verse)<($1.reciter,$1.chapter,$1.verse) };error=nil
        } catch { self.error=error.localizedDescription }
    }
    static func validFilename(_ name:String)->Bool { !name.isEmpty && name == (name as NSString).lastPathComponent && !name.contains("..") && !name.contains(":") && !name.contains("\\") }
    func load(_ track:AudioTrack) {
        pause();completed=0
        if let observer { player?.removeTimeObserver(observer);self.observer=nil }
        if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
        wordID=nil;timed=false;player=nil;current=nil;progress=0;duration=0
        let url=directory.appending(path:track.filename)
        guard Self.validFilename(track.filename),FileManager.default.fileExists(atPath:url.path) else { error="Enregistrement absent : importez le fichier autorisé.";return }
        current=track;progress=0;duration=0;error=nil
        let cues=Reciter.all.first {$0.source(track.chapter,track.verse)==track.source && track.filename==$0.prefix+"-"+String(format:"%03d%03d.mp3",track.chapter,track.verse)}?.timings(chapter:track.chapter,verse:track.verse) ?? []
        timed = !cues.isEmpty
        let item=AVPlayerItem(url:url);player=AVPlayer(playerItem:item)
        observer=player?.addPeriodicTimeObserver(forInterval:CMTime(seconds:0.02,preferredTimescale:600),queue:.main) { [weak self] time in
            Task { @MainActor in
                guard let self,self.player?.currentItem === item,time.seconds.isFinite else { return }
                let ms=Int((time.seconds*1000).rounded())
                let id=Reciter.position(at:ms,in:cues).map {"\(track.chapter):\(track.verse):\($0)"}
                if self.wordID != id {self.wordID=id}
                let previous=Int(self.progress)
                self.progress=max(0,time.seconds)
                let seconds=self.player?.currentItem?.duration.seconds ?? 0
                self.duration=seconds.isFinite ? seconds : 0
                if previous != Int(self.progress) {self.nowPlaying()}
                if self.player?.currentItem?.status == .failed { self.error="Impossible de lire cet enregistrement.";self.pause() }
            }
        }
        endObserver=NotificationCenter.default.addObserver(forName:.AVPlayerItemDidPlayToEndTime,object:item,queue:.main) { [weak self] _ in Task { @MainActor in if self?.player?.currentItem === item {self?.finished()} } }
        onVerse?(track)
    }
    func play() {
        if AudioSessionCoordinator.shared.microphoneActive {
            Task { await AudioSessionCoordinator.shared.stopForPlayback();self.play() }
            return
        }
        SpeechPlayback.shared.stop()
        guard player != nil else { error="Importez d’abord une récitation autorisée.";return }
        do { try AVAudioSession.sharedInstance().setCategory(.playback,mode:.spokenAudio);try AVAudioSession.sharedInstance().setActive(true) }
        catch { self.error=error.localizedDescription;return }
        if duration>0 && progress>=duration-0.06 {seek(0)}
        playing=true;player?.playImmediately(atRate:rate);nowPlaying()
    }
    func pause() {downloadGeneration=UUID();downloading=false;continuation?.cancel();continuation=nil;player?.pause();playing=false;nowPlaying() }
    func close() {
        pause()
        if let observer {player?.removeTimeObserver(observer);self.observer=nil}
        if let endObserver {NotificationCenter.default.removeObserver(endObserver);self.endObserver=nil}
        wordID=nil;timed=false;player=nil;current=nil;progress=0;duration=0
        MPNowPlayingInfoCenter.default().nowPlayingInfo=nil
    }
    func referenceFile(_ c:Int,_ v:Int,using override:Reciter?=nil) async throws ->URL {
        let nav=try QuranNavigation.bundled()
        let track=try await fetch(override ?? reciter,c,v,nav.pageForReference(chapter:c,verse:v) ?? 1)
        guard Self.validFilename(track.filename) else {throw CocoaError(.fileReadCorruptFile)}
        return directory.appending(path:track.filename)
    }
    private func fetch(_ q:Reciter,_ c:Int,_ v:Int,_ page:Int) async throws -> AudioTrack {
        let source=q.source(c,v)
        if let local=tracks.first(where:{$0.source==source && FileManager.default.fileExists(atPath:directory.appending(path:$0.filename).path)}) {return local}
        guard let url=URL(string:source) else {throw URLError(.badURL)}
        let (data,response)=try await URLSession.shared.data(from:url)
        try Task.checkCancellation()
        guard (response as? HTTPURLResponse)?.statusCode==200,data.count>128,data.count<20_000_000,
              data.starts(with:[0x49,0x44,0x33]) || (data[0]==0xff && data[1]&0xe0==0xe0) else {throw CocoaError(.fileReadCorruptFile)}
        try FileManager.default.createDirectory(at:directory,withIntermediateDirectories:true)
        let filename=q.prefix+"-"+String(format:"%03d%03d.mp3",c,v)
        try data.write(to:directory.appending(path:filename),options:.atomic)
        let track=AudioTrack(id:"\(q.prefix)-\(c)-\(v)",reciter:q.name,chapter:c,verse:v,page:page,filename:filename,source:source,license:"EveryAyah · téléchargement personnel")
        let merged=(tracks.filter {$0.id != track.id}+[track]).sorted {($0.reciter,$0.chapter,$0.verse)<($1.reciter,$1.chapter,$1.verse)}
        try JSONEncoder().encode(merged).write(to:directory.appending(path:"manifest.json"),options:.atomic)
        tracks=merged
        return track
    }

    func downloadChapter(_ chapter:Int) {
        guard batchTask==nil,let nav=try? QuranNavigation.bundled(),let count=nav.chapter(chapter)?.verseCount else {return}
        let q=reciter
        batchTask=Task {
            defer {batchTask=nil}
            do {
                for v in 1...count {
                    try Task.checkCancellation()
                    batchStatus="\(q.name) · \(v)/\(count)"
                    _=try await fetch(q,chapter,v,nav.pageForReference(chapter:chapter,verse:v) ?? 1)
                }
                batchStatus="\(ChapterNames.name(chapter)) · téléchargement terminé"
            } catch {batchStatus=Task.isCancelled ? "Téléchargement interrompu" : "Téléchargement incomplet. Relancer pour reprendre."}
        }
    }

    func playVerse(chapter:Int,verse:Int,through:Int?=nil)async {
        guard let nav=try? QuranNavigation.bundled(),let item=nav.chapter(chapter),(1...item.verseCount).contains(verse) else {error="Verset indisponible.";return}
        pause()
        let token=UUID(),q=reciter
        downloadGeneration=token;downloading=true;error=nil
        defer {if downloadGeneration==token {downloading=false}}
        await AudioSessionCoordinator.shared.stopForPlayback()
        let key=chapter*1000+verse
        do {
            let track=try await fetch(q,chapter,verse,nav.pageForReference(chapter:chapter,verse:verse) ?? 1)
            guard downloadGeneration==token,!Task.isCancelled else {return}
            allowedReferenceRange=key...max(key,through ?? key)
            load(track);play()
        } catch {if downloadGeneration==token {self.error="Téléchargement impossible : \(error.localizedDescription)"}}
    }
    func select(_ q:Reciter) {
        reciter=q
        if let track=current {
            let end=allowedReferenceRange?.upperBound
            Task {await playVerse(chapter:track.chapter,verse:track.verse,through:end)}
        } else {pause()}
    }
    func listen(_ chapter:Int,_ verse:Int) async {
        guard let nav=try? QuranNavigation.bundled() else {return}
        let end=stopRule.end(chapter,verse,in:nav)
        await playVerse(chapter:chapter,verse:verse,through:end)
    }
    func updateStop(_ rule:ListeningStop) {
        stopRule=rule
        guard let t=current,let nav=try? QuranNavigation.bundled() else {return}
        let key=t.chapter*1000+t.verse
        allowedReferenceRange=key...rule.end(t.chapter,t.verse,in:nav)
    }
    func setRate(_ value:Float) { rate=value;if playing { player?.rate=value } }
    func seek(_ seconds:Double) { player?.seek(to:CMTime(seconds:max(0,min(seconds,duration)),preferredTimescale:600)) }
    func next(_ offset:Int) {
        guard let current else { return }
        let sequence=tracks.filter { $0.reciter==current.reciter && (allowedReferenceRange?.contains($0.chapter*1000+$0.verse) ?? true) }
        guard let index=sequence.firstIndex(of:current),sequence.indices.contains(index+offset) else { pause();return }
        load(sequence[index+offset]);play()
    }
    private func finished() {
        wordID=nil;completed+=1;playing=false
        continuation=Task { [weak self] in
            guard let self else { return }
            do { try await Task.sleep(for:.seconds(self.silence)) } catch { return }
            guard !Task.isCancelled else { return }
            if self.loop || self.completed < self.repeatCount { self.seek(0);self.play() }
            else if let track=self.current,let end=self.allowedReferenceRange?.upperBound,
                    track.chapter*1000+track.verse<end,let nav=try? QuranNavigation.bundled(),let chapter=nav.chapter(track.chapter) {
                let more=track.verse<chapter.verseCount
                self.continuation=nil
                await self.playVerse(chapter:more ? track.chapter : track.chapter+1,verse:more ? track.verse+1 : 1,through:end)
            } else { self.next(1) }
        }
    }
    private func nowPlaying() {
        guard let current else { return }
        MPNowPlayingInfoCenter.default().nowPlayingInfo=[MPMediaItemPropertyTitle:"\(ChapterNames.name(current.chapter)) • \(current.verse)",MPMediaItemPropertyArtist:current.reciter,MPMediaItemPropertyPlaybackDuration:duration,MPNowPlayingInfoPropertyElapsedPlaybackTime:progress,MPNowPlayingInfoPropertyPlaybackRate:playing ? rate : 0]
    }
}
