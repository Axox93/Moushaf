import Foundation
import AVFoundation

struct RecordedTake:Codable,Sendable {
    let filename:String
    let created:Date
    let seconds:Double
    var alignment:[VoiceAnchor]?=nil
    var annotationEvents:[String:String]?=nil
}
enum RecitationFiles {
    static var directory:URL {URL.applicationSupportDirectory.appending(path:"Tilawa/Recitations",directoryHint:.isDirectory)}
    static func url(_ filename:String)->URL? {
        guard filename.hasSuffix(".m4a"),UUID(uuidString:String(filename.dropLast(4))) != nil else {return nil}
        return directory.appending(path:filename)
    }
}
private struct RecordedBuffer:@unchecked Sendable {let value:AVAudioPCMBuffer}
/// Opt-in, local-only AAC. Copy on the tap, write on a separate serial queue.
final class RecitationRecordingWriter:@unchecked Sendable {
    private let queue=DispatchQueue(label:"org.moushaf.recitation-file")
    private let filename=UUID().uuidString+".m4a"
    private let created=Date()
    private var file:AVAudioFile?
    private var seconds:Double=0
    private var failed=false
    private var closed=false
    func append(_ source:AVAudioPCMBuffer) {
        guard let copy=AVAudioPCMBuffer(pcmFormat:source.format,frameCapacity:source.frameLength) else {return}
        copy.frameLength=source.frameLength
        let input=UnsafeMutableAudioBufferListPointer(source.mutableAudioBufferList),output=UnsafeMutableAudioBufferListPointer(copy.mutableAudioBufferList)
        for i in 0..<min(input.count,output.count) {if let src=input[i].mData,let dst=output[i].mData {memcpy(dst,src,Int(input[i].mDataByteSize))}}
        let buffer=RecordedBuffer(value:copy)
        queue.async { [self] in
            guard !failed,!closed,seconds<600 else {return}
            do {
                if file==nil {
                    try FileManager.default.createDirectory(at:RecitationFiles.directory,withIntermediateDirectories:true)
                    file=try AVAudioFile(forWriting:RecitationFiles.url(filename)!,settings:[AVFormatIDKey:kAudioFormatMPEG4AAC,AVSampleRateKey:buffer.value.format.sampleRate,AVNumberOfChannelsKey:buffer.value.format.channelCount,AVEncoderBitRateKey:64000],commonFormat:buffer.value.format.commonFormat,interleaved:buffer.value.format.isInterleaved)
                }
                try file?.write(from:buffer.value)
                seconds+=Double(buffer.value.frameLength)/buffer.value.format.sampleRate
            } catch {failed=true;file=nil}
        }
    }
    func finish()->RecordedTake? {queue.sync {
        closed=true;file=nil
        guard !failed,seconds>0,let url=RecitationFiles.url(filename),FileManager.default.fileExists(atPath:url.path) else {return nil}
        return .init(filename:filename,created:created,seconds:seconds)
    }}
}

@MainActor final class PersonalRecitationPlayback:ObservableObject {
    private var player:AVAudioPlayer?
    @Published var error:String?
    func play(_ filename:String)async {
        await AudioSessionCoordinator.shared.stopForPlayback();AudioPlayer.shared.pause()
        guard let url=RecitationFiles.url(filename),FileManager.default.fileExists(atPath:url.path) else {error="Cet enregistrement n’est pas disponible sur cet iPhone.";return}
        do {try AVAudioSession.sharedInstance().setCategory(.playback,mode:.spokenAudio);try AVAudioSession.sharedInstance().setActive(true);player=try AVAudioPlayer(contentsOf:url);player?.play();error=nil} catch {self.error=error.localizedDescription}
    }
    func stop() {player?.stop()}
}
