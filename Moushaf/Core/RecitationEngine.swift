import Foundation
import AVFoundation
import Observation
import Tilawa

struct RecitationLocation:Equatable,Sendable {
    let chapter:Int
    let verse:Int
    let word:Int
    var reference:String { "\(chapter):\(verse)" }
    var wordID:String { "\(reference):\(word)" }
}
struct RecitationAlert:Identifiable,Equatable,Sendable {
    let id:String
    let location:RecitationLocation
    let rule:String
    let label:String
}
enum RecitationSignal:Sendable {
    case position(RecitationLocation,stable:Bool)
    case uncertain
    case alert(RecitationAlert)
    case withdrawn(String)
}
struct RecitationPassage:Equatable,Sendable { let chapter:Int;let firstVerse:Int;let lastVerse:Int }

/// SDK-independent boundary; deterministic event fixtures belong only in the test target.
@MainActor protocol RecitationEngine:AnyObject {
    func prepare(progress:@escaping @Sendable (Double)->Void) async throws
    func start(passage:RecitationPassage?,pronunciation:Bool) async throws -> AsyncThrowingStream<RecitationSignal,Error>
    func stop() async
}

@MainActor final class OfficialRecitationEngine:RecitationEngine {
    static let revision="dd54b48e923428b26e937e6808cf79f616ecd205"
    private var sdk:Tilawa?
    private var session:TilawaSession?
    private var microphone:Microphone?
    private var eventTask:Task<Void,Never>?
    private var savedCategory:AVAudioSession.Category?
    private var savedMode:AVAudioSession.Mode?
    private var savedOptions:AVAudioSession.CategoryOptions=[]
    func prepare(progress:@escaping @Sendable (Double)->Void) async throws {
        guard sdk==nil else { return }
        var options=TilawaOptions(tier:.lite,telemetry:false,onProgress:{ progress($0.fraction) })
        options.models="v3";options.recordEvidence=false
        sdk=try await Tilawa.create(options)
    }
    func start(passage:RecitationPassage?,pronunciation:Bool) async throws -> AsyncThrowingStream<RecitationSignal,Error> {
        await stop()
        guard let sdk else { throw CorpusError.database("Le moteur vocal n’est pas prêt.") }
        let policy=SessionPolicy(confirm:.nextWord,countSelfCorrections:false,pronunciation:pronunciation ? .all : nil)
        let current:TilawaSession
        if let passage { current=try await sdk.startMemorization(Passage(surah:passage.chapter,fromAyah:passage.firstVerse,toAyah:passage.lastVerse),policy:policy) }
        else { current=try await sdk.startFreeRecitation(policy:policy) }
        session=current
        let audio=AVAudioSession.sharedInstance()
        savedCategory=audio.category;savedMode=audio.mode;savedOptions=audio.categoryOptions
        let pair=AsyncThrowingStream<RecitationSignal,Error>.makeStream()
        // Subscribe before capture; no audio recording or report API is ever enabled.
        let events=current.events
        eventTask=Task {
            do {
                for try await event in events {
                    guard !Task.isCancelled else { break }
                    switch event {
                    case .position(let p):
                        if p.state == .locked,p.observed.count==1,let first=p.observed.first {
                            pair.continuation.yield(.position(Self.location(first.word),stable:true))
                        } else { pair.continuation.yield(.uncertain) }
                    case .checker(let m):
                        if m.state == .resolved || m.state == .uncertain { pair.continuation.yield(.withdrawn(m.id)) }
                        else if m.state == .confirmed || (m.state == .suspected && m.due == true) {
                            pair.continuation.yield(.alert(.init(id:m.id,location:Self.location(m.location),rule:m.errorClass.rawValue,label:Self.ruleLabel(m.errorClass.rawValue))))
                        }
                    default:break
                    }
                }
                pair.continuation.finish()
            } catch { pair.continuation.finish(throwing:error) }
        }
        do { microphone=try await sdk.listen(current) }
        catch { await stop();throw error }
        return pair.stream
    }
    private static func location(_ word:WordRef)->RecitationLocation { .init(chapter:word.surah,verse:word.ayah,word:word.word) }
    private static func ruleLabel(_ rule:String)->String {
        switch rule {
        case "wrong_word":"Substitution possible"
        case "omitted_word":"Oubli possible"
        case "added_word":"Ajout possible"
        case "skipped_passage":"Saut de passage possible"
        default:"Prononciation à vérifier"
        }
    }
    func stop() async {
        eventTask?.cancel();eventTask=nil
        let mic=microphone;microphone=nil
        let old=session;session=nil
        if let mic { _ = try? await mic.stop() } else if let old { _ = try? await old.end() }
        old?.dispose()
        if let category=savedCategory,let mode=savedMode {
            try? AVAudioSession.sharedInstance().setCategory(category,mode:mode,options:savedOptions)
        }
        savedCategory=nil;savedMode=nil
    }
}

@MainActor @Observable final class RecitationController {
    enum State:String { case idle="Arrêt",preparing="Préparation",searching="Recherche du passage",listening="En écoute",paused="Pause",uncertain="Position incertaine",failed="Indisponible" }
    var state:State = .idle
    var progress:Double=0
    var location:RecitationLocation?
    var alerts:[RecitationAlert]=[]
    var error:String?
    var denied=false
    var pronunciationRequested=false
    private var generation=UUID()
    private let engine:any RecitationEngine
    private var task:Task<Void,Never>?
    private var passage:RecitationPassage?
    init(engine:(any RecitationEngine)? = nil) { self.engine=engine ?? OfficialRecitationEngine() }
    var active:Bool { [.preparing,.searching,.listening,.uncertain].contains(state) }
    func start(passage:RecitationPassage?=nil) async {
        guard !active else { return }
        self.passage=passage
        denied=false;error=nil
        let allowed=await withCheckedContinuation { continuation in AVAudioSession.sharedInstance().requestRecordPermission { continuation.resume(returning:$0) } }
        guard allowed else { denied=true;state = .failed;error="Le microphone est désactivé. La lecture manuelle reste disponible.";return }
        AudioPlayer.shared.pause()
        SpeechPlayback.shared.stop()
        let token=UUID();generation=token;state = .preparing
        let defaults=UserDefaults.standard
        if defaults.object(forKey:"voicePronunciation.v1")==nil { defaults.set(true,forKey:"voicePronunciation.v1") }
        pronunciationRequested=defaults.bool(forKey:"voicePronunciation.v1") && !defaults.bool(forKey:"voiceManualProfile.v1")
        do {
            try await engine.prepare { [weak self] value in Task { @MainActor in guard self?.generation==token else { return };self?.progress=value } }
            guard generation==token,!Task.isCancelled else { return }
            let events=try await engine.start(passage:passage,pronunciation:pronunciationRequested)
            guard generation==token else { await engine.stop();return }
            state = .searching
            task=Task {
                do {
                    for try await signal in events {
                        guard generation==token,!Task.isCancelled else { return }
                        consume(signal)
                    }
                    if generation==token { await stop() }
                } catch {
                    guard generation==token else { return }
                    await engine.stop();state = .failed;self.error=error.localizedDescription
                }
            }
        } catch { if generation==token { await engine.stop();state = .failed;self.error=error.localizedDescription } }
    }
    func consume(_ signal:RecitationSignal) {
        switch signal {
        case .position(let value,let stable):if stable { location=value;state = .listening }
        case .uncertain:state = .uncertain
        case .alert(let value):if let index=alerts.firstIndex(where:{$0.id==value.id}) { alerts[index]=value } else { alerts.append(value) }
        case .withdrawn(let id):alerts.removeAll { $0.id==id }
        }
    }
    func pause() async { await stop();state = .paused }
    func resume() async { await start(passage:passage) }
    func stop() async { generation=UUID();task?.cancel();task=nil;await engine.stop();state = .idle }
    func ignore(_ id:String) { alerts.removeAll { $0.id==id } }
}

/// A shared owner also lets microphone entry stop French text-to-speech.
@MainActor final class SpeechPlayback {
    static let shared=SpeechPlayback()
    let synthesizer=AVSpeechSynthesizer()
    func stop() { synthesizer.stopSpeaking(at:.immediate) }
}
