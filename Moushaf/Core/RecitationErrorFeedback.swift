import UIKit
import AudioToolbox

@MainActor enum RecitationErrorFeedback {
    static let soundKey="voiceErrorSound.v1"
    static let vibrationKey="voiceErrorVibration.v1"
    static func enabled(_ key:String,defaults:UserDefaults = .standard)->Bool {defaults.object(forKey:key) as? Bool ?? true}
    private static let haptic=UINotificationFeedbackGenerator()
    private static let sound:SystemSoundID? = {
        guard let url=Bundle.main.url(forResource:"recitation-error",withExtension:"wav",subdirectory:"Library") else {return nil}
        var id:SystemSoundID=0
        guard AudioServicesCreateSystemSoundID(url as CFURL,&id)==kAudioServicesNoError else {return nil}
        return id
    }()
    static func play() {
        guard UIApplication.shared.applicationState == .active else {return}
        if enabled(vibrationKey) {haptic.notificationOccurred(.error)}
        if enabled(soundKey),let sound {AudioServicesPlaySystemSound(sound)}
    }
}
