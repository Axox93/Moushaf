import UIKit
import AudioToolbox
import AVFoundation

@MainActor enum RecitationErrorFeedback {
    static let soundKey="voiceErrorSound.v1"
    static let vibrationKey="voiceErrorVibration.v1"
    static func enabled(_ key:String,defaults:UserDefaults = .standard)->Bool {defaults.object(forKey:key) as? Bool ?? true}
    private static let haptic=UINotificationFeedbackGenerator()
    private static var player:AVAudioPlayer?
    private static let sound:SystemSoundID? = {
        guard let url=Bundle.main.url(forResource:"recitation-error",withExtension:"wav",subdirectory:"Library") else {return nil}
        var id:SystemSoundID=0
        guard AudioServicesCreateSystemSoundID(url as CFURL,&id)==kAudioServicesNoError else {return nil}
        return id
    }()
    static func play() {
        guard UIApplication.shared.applicationState == .active else {return}
        if AudioSessionCoordinator.shared.microphoneActive {try? AVAudioSession.sharedInstance().setAllowHapticsAndSystemSoundsDuringRecording(true)}
        if enabled(vibrationKey) {haptic.prepare();haptic.notificationOccurred(.error)}
        if enabled(soundKey) {
            if player==nil,let url=Bundle.main.url(forResource:"recitation-error",withExtension:"wav",subdirectory:"Library") {player=try? AVAudioPlayer(contentsOf:url);player?.prepareToPlay()}
            player?.currentTime=0
            if player?.play() != true,let sound {AudioServicesPlaySystemSound(sound)}
        }
    }
    static func test() {
        if !AudioSessionCoordinator.shared.microphoneActive,!AudioPlayer.shared.playing {try? AVAudioSession.sharedInstance().setCategory(.playback,mode:.default,options:[.mixWithOthers]);try? AVAudioSession.sharedInstance().setActive(true)}
        play()
    }
}
