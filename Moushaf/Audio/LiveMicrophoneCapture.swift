import AVFoundation

/// Ephemeral PCM buffers only. No file, report or rolling recording is created.
final class LiveMicrophoneCapture:@unchecked Sendable {
    private let queue=DispatchQueue(label:"org.moushaf.microphone")
    private let audioEngine=AVAudioEngine()
    private var installed=false
    private var lastLevel=TimeInterval.zero
    func start(push:@escaping @Sendable (AVAudioPCMBuffer)->Void,level:@escaping @Sendable (Double)->Void) async throws {
        try await withCheckedThrowingContinuation { (continuation:CheckedContinuation<Void,Error>) in
            queue.async { [self] in
                do {
                    let session=AVAudioSession.sharedInstance()
                    try session.setCategory(.playAndRecord,mode:.measurement,options:[.defaultToSpeaker])
                    try session.setActive(true)
                    let input=audioEngine.inputNode,format=input.outputFormat(forBus:0)
                    guard format.sampleRate>0,format.channelCount>0 else { throw CorpusError.database("Aucune entrée microphone disponible.") }
                    input.installTap(onBus:0,bufferSize:2048,format:format) { [weak self] buffer,_ in
                        push(buffer)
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
    func stop() { queue.sync { close() } }
    private func close() {
        audioEngine.stop()
        if installed { audioEngine.inputNode.removeTap(onBus:0);installed=false }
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
