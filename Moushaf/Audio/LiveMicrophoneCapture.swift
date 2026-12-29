import AVFoundation
import AudioToolbox
import UIKit

@MainActor private func microphoneCue(_ count:Int)async {
    guard UserDefaults.standard.object(forKey:"microSignals") as? Bool != false else {return}
    for _ in 0..<count {
        UIImpactFeedbackGenerator(style:.light).impactOccurred()
        await withCheckedContinuation { (done:CheckedContinuation<Void,Never>) in
            AudioServicesPlaySystemSoundWithCompletion(1104){done.resume()}
        }
        try? await Task.sleep(for:.milliseconds(75))
    }
}


/// PCM remains ephemeral unless local recording is explicitly enabled.
final class LiveMicrophoneCapture:@unchecked Sendable {
    private let queue=DispatchQueue(label:"org.moushaf.microphone")
    private let audioEngine=AVAudioEngine()
    private var installed=false
    private var lastLevel=TimeInterval.zero
    private var savedFeedback:Bool?
    private var recorder:RecitationRecordingWriter?
    private(set) var recording:RecordedTake?
    func start(push:@escaping @Sendable (AVAudioPCMBuffer)->Void,level:@escaping @Sendable (Double)->Void) async throws {
        await microphoneCue(1)
        try Task.checkCancellation()
        try await withCheckedThrowingContinuation { (continuation:CheckedContinuation<Void,Error>) in
            queue.async { [self] in
                do {
                    let session=AVAudioSession.sharedInstance()
                    savedFeedback=session.allowHapticsAndSystemSoundsDuringRecording
                    try session.setCategory(.playAndRecord,mode:.measurement,options:[.defaultToSpeaker])
                    try session.setAllowHapticsAndSystemSoundsDuringRecording(true)
                    try session.setActive(true)
                    recorder=UserDefaults.standard.bool(forKey:"voiceSaveTakes.v1") ? RecitationRecordingWriter() : nil
                    recording=nil
                    let input=audioEngine.inputNode,format=input.outputFormat(forBus:0)
                    guard format.sampleRate>0,format.channelCount>0 else { throw CorpusError.database("Aucune entrée microphone disponible.") }
                    input.installTap(onBus:0,bufferSize:2048,format:format) { [weak self] buffer,_ in
                        push(buffer)
                        self?.recorder?.append(buffer)
                        guard let self,let samples=buffer.floatChannelData?[0],buffer.frameLength>0 else { return }
                        let time=ProcessInfo.processInfo.systemUptime
                        guard time-lastLevel>0.08 else { return };lastLevel=time
                        var sum:Float=0
                        for i in 0..<Int(buffer.frameLength) { sum+=samples[i]*samples[i] }
                        let rms=sqrt(Double(sum)/Double(buffer.frameLength))
                        level(min(1,max(0,(20*log10(max(rms,0.00001))+60)/60)))
                    }
                    installed=true;audioEngine.prepare();try audioEngine.start();continuation.resume()
                } catch { close();continuation.resume(throwing:error) }
            }
        }
    }
    func stop() { let active=queue.sync {let wasActive=installed;close();return wasActive};if active {Task {await microphoneCue(2)}} }
    private func close() {
        audioEngine.stop()
        if installed { audioEngine.inputNode.removeTap(onBus:0);installed=false }
        recording=recorder?.finish();recorder=nil
        if let savedFeedback {try? AVAudioSession.sharedInstance().setAllowHapticsAndSystemSoundsDuringRecording(savedFeedback);self.savedFeedback=nil}
        try? AVAudioSession.sharedInstance().setActive(false,options:.notifyOthersOnDeactivation)
    }
}

@MainActor final class AudioSessionCoordinator {
    static let shared=AudioSessionCoordinator()
    private var owner:UUID?
    private var stopMicrophone:(()async->Void)?
    var microphoneActive:Bool { owner != nil }
    func claim(_ id:UUID,stop:@escaping ()async->Void) async {
        if owner != id,let previous=stopMicrophone { await previous() }
        owner=id;stopMicrophone=stop
    }
    func release(_ id:UUID) { if owner==id { owner=nil;stopMicrophone=nil } }
    func stopForPlayback() async { if let stopMicrophone { await stopMicrophone() } }
}
