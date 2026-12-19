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
    // Word timings deliberately absent until verified against the same recording.
}

@MainActor @Observable final class AudioPlayer: NSObject {
    static let shared = AudioPlayer()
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
        player=nil;current=nil;progress=0;duration=0
        let url=directory.appending(path:track.filename)
        guard Self.validFilename(track.filename),FileManager.default.fileExists(atPath:url.path) else { error="Enregistrement absent : importez le fichier autorisé.";return }
        current=track;progress=0;duration=0;error=nil
        let item=AVPlayerItem(url:url);player=AVPlayer(playerItem:item)
        observer=player?.addPeriodicTimeObserver(forInterval:CMTime(seconds:0.25,preferredTimescale:600),queue:.main) { [weak self] time in
            Task { @MainActor in
                guard let self else { return }
                self.progress=max(0,time.seconds)
                let seconds=self.player?.currentItem?.duration.seconds ?? 0
                self.duration=seconds.isFinite ? seconds : 0
                self.nowPlaying()
                if self.player?.currentItem?.status == .failed { self.error="Impossible de lire cet enregistrement.";self.pause() }
            }
        }
        endObserver=NotificationCenter.default.addObserver(forName:.AVPlayerItemDidPlayToEndTime,object:item,queue:.main) { [weak self] _ in Task { @MainActor in self?.finished() } }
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
        playing=true;player?.playImmediately(atRate:rate);nowPlaying()
    }
    func pause() { continuation?.cancel();continuation=nil;player?.pause();playing=false;nowPlaying() }
    func setRate(_ value:Float) { rate=value;if playing { player?.rate=value } }
    func seek(_ seconds:Double) { player?.seek(to:CMTime(seconds:max(0,min(seconds,duration)),preferredTimescale:600)) }
    func next(_ offset:Int) {
        guard let current else { return }
        let sequence=tracks.filter { $0.reciter==current.reciter && (allowedReferenceRange?.contains($0.chapter*1000+$0.verse) ?? true) }
        guard let index=sequence.firstIndex(of:current),sequence.indices.contains(index+offset) else { pause();return }
        load(sequence[index+offset]);play()
    }
    private func finished() {
        completed+=1;playing=false
        continuation=Task { [weak self] in
            guard let self else { return }
            do { try await Task.sleep(for:.seconds(self.silence)) } catch { return }
            guard !Task.isCancelled else { return }
            if self.loop || self.completed < self.repeatCount { self.seek(0);self.play() } else { self.next(1) }
        }
    }
    private func nowPlaying() {
        guard let current else { return }
        MPNowPlayingInfoCenter.default().nowPlayingInfo=[MPMediaItemPropertyTitle:"\(ChapterNames.name(current.chapter)) • \(current.verse)",MPMediaItemPropertyArtist:current.reciter,MPMediaItemPropertyPlaybackDuration:duration,MPNowPlayingInfoPropertyElapsedPlaybackTime:progress,MPNowPlayingInfoPropertyPlaybackRate:playing ? rate : 0]
    }
}
