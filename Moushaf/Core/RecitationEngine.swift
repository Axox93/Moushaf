import Foundation
import AVFoundation
import Observation
import Tilawa

private final class VoiceNotificationBag:@unchecked Sendable {
    private var tokens:[NSObjectProtocol]=[]
    func add(_ token:NSObjectProtocol) { tokens.append(token) }
    deinit { tokens.forEach(NotificationCenter.default.removeObserver) }
}

struct RecitationLocation:Codable,Equatable,Sendable {
    let chapter:Int
    let verse:Int
    let word:Int
    var reference:String { "\(chapter):\(verse)" }
    var wordID:String { "\(reference):\(word)" }
}
struct RecitationAlert:Codable,Identifiable,Equatable,Sendable {
    let id:String
    let location:RecitationLocation
    let rule:String
    let label:String
    var provisional=false
}
enum RecitationSignal:Sendable {
    case level(Double)
    case position(RecitationLocation,stable:Bool,start:RecitationLocation? = nil)
    case uncertain
    case alert(RecitationAlert)
    case withdrawn(String)
}
struct RecitationPassage:Equatable,Sendable {
    let chapter:Int;let firstVerse:Int;let lastVerse:Int
    var firstWord:Int?=nil
    var lastWord:Int?=nil
    func contains(chapter:Int,verse:Int,word:Int)->Bool {
        chapter==self.chapter && (firstVerse...lastVerse).contains(verse) && (verse != firstVerse || word>=(firstWord ?? 1)) && (verse != lastVerse || word<=(lastWord ?? Int.max))
    }
}

/// SDK-independent boundary; deterministic event fixtures belong only in the test target.
@MainActor protocol RecitationEngine:AnyObject {
    var recordedTake:RecordedTake? {get}
    var verifierAssetAvailable:Bool { get }
    func prepare(progress:@escaping @Sendable (Double)->Void) async throws
    func start(passage:RecitationPassage?,pronunciation:Bool) async throws -> AsyncThrowingStream<RecitationSignal,Error>
    func stop() async
    func finish() async -> [RecitationSignal]
    func dispose() async
}
extension RecitationEngine { var recordedTake:RecordedTake? {nil};var verifierAssetAvailable:Bool { false };func finish() async -> [RecitationSignal] { await stop();return [] };func dispose() async { await stop() } }

@MainActor final class OfficialRecitationEngine:RecitationEngine {
    static let revision="303064c98f3e0035a935f7eb7883effc75db336b"
    private var sdk:Tilawa?
    private static var warmSDK:(sdk:Tilawa,detailed:Bool,verifier:Bool)?
    private var preparationTask:Task<Void,Error>?
    private var preparationTaskID=UUID()
    private var session:TilawaSession?
    var privatePractice=false
    private var microphone:LiveMicrophoneCapture?
    private var eventTask:Task<Void,Never>?
    private var savedCategory:AVAudioSession.Category?
    private var savedMode:AVAudioSession.Mode?
    private var savedOptions:AVAudioSession.CategoryOptions=[]
    private var preparation=UUID()
    private var eventNamespace=""
    private var anchors:[VoiceAnchor]=[]
    private var observedCheckerIDs:Set<String>=[]
    private var retainedLexical:[String:RecitationAlert]=[:]
    private var activePassage:RecitationPassage?
    private var detailedModel:Bool?
    private(set) var verifierAssetAvailable=false
    private(set) var recordedTake:RecordedTake?
    func prepare(progress:@escaping @Sendable (Double)->Void) async throws {
        if let pending=preparationTask {try await pending.value;return}
        let id=UUID();preparationTaskID=id
        let pending=Task {try await self.loadSDK(progress:progress)}
        preparationTask=pending
        defer {if preparationTaskID==id {preparationTask=nil}}
        try await pending.value
    }
    private func loadSDK(progress:@escaping @Sendable (Double)->Void)async throws {
        let detailed=true // v6 has one streaming tier and a mandatory verifier.
        if sdk != nil,detailedModel != detailed {await sdk?.dispose();sdk=nil}
        guard sdk==nil else { return }
        if let warm=Self.warmSDK {
            Self.warmSDK=nil
            if warm.detailed==detailed {sdk=warm.sdk;detailedModel=detailed;verifierAssetAvailable=warm.verifier;progress(1);return}
            await warm.sdk.dispose()
        }
        let token=preparation
        var options=TilawaOptions(tier:.lite,telemetry:false,onProgress:{ progress($0.fraction) })
        options.recordEvidence=false
        let directory=options.cacheDirectory
        _=try await Task.detached { try VoiceAssets.verifyCache(root:directory,discardCorrupt:true) }.value
        let loaded=try await Tilawa.create(options)
        do {
            guard preparation==token,!Task.isCancelled else {throw CancellationError()}
            let verified=try await Task.detached { try VoiceAssets.verifyCache(root:directory,discardCorrupt:false) }.value
            guard preparation==token,!Task.isCancelled else {throw CancellationError()}
            sdk=loaded;detailedModel=detailed
            verifierAssetAvailable=verified.contains("tilawa-v6-verifier-int8@2/verifier.onnx")
        } catch {await loaded.dispose();throw error}
    }
    func start(passage:RecitationPassage?,pronunciation:Bool) async throws -> AsyncThrowingStream<RecitationSignal,Error> {
        await stop()
        recordedTake=nil
        guard let sdk else { throw CorpusError.database("Le moteur vocal n’est pas prêt.") }
        if pronunciation && !verifierAssetAvailable {throw CorpusError.database("Le contrôle de prononciation n’a pas pu charger sa ressource. Réessayez le téléchargement ou choisissez le suivi seul.")}
        activePassage=passage
        let policy=SessionPolicy(confirm:.delay(ms:750),countSelfCorrections:true,pronunciation:pronunciation ? RecitationCorrectionPolicy.load().pronunciation : nil)
        let current:TilawaSession
        if let passage { current=try await sdk.startMemorization(Passage(surah:passage.chapter,fromAyah:passage.firstVerse,toAyah:passage.lastVerse),policy:policy) }
        else { current=try await sdk.startFreeRecitation(policy:policy) }
        session=current
        let audio=AVAudioSession.sharedInstance()
        savedCategory=audio.category;savedMode=audio.mode;savedOptions=audio.categoryOptions
        let pair=AsyncThrowingStream<RecitationSignal,Error>.makeStream()
        let namespace=UUID().uuidString+":"
        anchors=[];eventNamespace=namespace
        observedCheckerIDs=[]
        retainedLexical=[:]
        // Subscribe before capture; no audio recording or report API is ever enabled.
        let events=current.events
        eventTask=Task {
            do {
                for try await event in events {
                    guard !Task.isCancelled else { break }
                    if eventNamespace==namespace,let mark=Self.anchor(event) {anchors.append(mark)}
                    if case .checker(let checker)=event,eventNamespace==namespace { observedCheckerIDs.insert(checker.id) }
                    if let signal=Self.normalized(event,namespace:namespace,passage:passage) {
                        if case .checker(let checker)=event,eventNamespace==namespace {
                            if case .alert(let alert)=signal,alert.provisional {retainedLexical[checker.id]=alert}
                            else {retainedLexical.removeValue(forKey:checker.id)}
                        }
                        pair.continuation.yield(signal)
                    }
                }
                pair.continuation.finish()
            } catch { pair.continuation.finish(throwing:error) }
        }
        do {
            let capture=LiveMicrophoneCapture();microphone=capture
            try await capture.start(privatePractice:privatePractice,push:{ current.pushAudio($0) },level:{ pair.continuation.yield(.level($0)) })
        }
        catch { await stop();throw error }
        return pair.stream
    }
    private static func anchor(_ event:TilawaEvent)->VoiceAnchor? {
        guard case .position(let p)=event,p.state == .locked,p.observed.count==1,let point=p.observed.first,p.timeMs.isFinite else {return nil}
        return .init(word:location(point.word).wordID,end:p.timeMs/1000)
    }
    static func normalized(_ event:TilawaEvent,namespace:String,passage:RecitationPassage?=nil)->RecitationSignal? {
        switch event {
        case .position(let p):
            if p.state == .locked,p.observed.count==1,let first=p.observed.first {
                let start = p.relocated == nil && p.spanHold != true
                    ? location(first.span.start) : nil
                return .position(location(first.word),stable:true,start:start)
            }
            return .uncertain
        case .checker(let m):
            if let passage,!passage.contains(chapter:m.location.surah,verse:m.location.ayah,word:m.location.word) {return nil}
            // A clear lexical alternative can be vetoed by the SDK's posterior
            // check in repeated phrases. Keep it as an unverified report,
            // without treating weak or missing acoustic evidence as a fault.
            let insertion=m.errorClass.rawValue=="added_word"
            let lexicalAlternative=m.confidence>=0.85 && m.observed?.isEmpty==false &&
                (insertion || (m.errorClass.rawValue=="wrong_word" && m.expected?.isEmpty==false && m.expected != m.observed))
            if lexicalAlternative && (m.state == .suspected || m.state == .uncertain) {
                return .alert(.init(id:namespace+m.id,location:location(m.location),rule:m.errorClass.rawValue,label:insertion ? "Ajout avant ce mot · à vérifier" : "Mot différent à vérifier",provisional:true))
            }
            if m.state == .resolved || m.state == .uncertain {return .withdrawn(namespace+m.id)}
            if m.state == .confirmed || (m.state == .suspected && m.due == true) {
                return .alert(.init(id:namespace+m.id,location:location(m.location),rule:m.errorClass.rawValue,label:ruleLabel(m.errorClass.rawValue)))
            }
            return nil
        default:return nil
        }
    }
    func finish() async -> [RecitationSignal] {
        preparation=UUID()
        // Detach the take before awaiting the decoder. A late stop must never
        // dispose a newer take that was started while this one was draining.
        let current=session,namespace=eventNamespace,bounds=activePassage,observed=observedCheckerIDs
        var retained=retainedLexical
        session=nil;activePassage=nil
        let listener=eventTask;eventTask=nil
        let capture=microphone;microphone=nil;await capture?.stop()
        recordedTake=capture?.recording
        let category=savedCategory,mode=savedMode,options=savedOptions
        savedCategory=nil;savedMode=nil
        var finalEvents:[TilawaEvent]=[]
        if let current { finalEvents=(try? await current.end()) ?? [] }
        if eventNamespace==namespace,recordedTake != nil {
            recordedTake?.alignment=(anchors+finalEvents.compactMap(Self.anchor)).sorted {$0.end<$1.end}
        }
        var signals=finalEvents.compactMap {Self.normalized($0,namespace:namespace,passage:bounds)}
        for event in finalEvents {
            guard case .checker(let checker)=event,let signal=Self.normalized(event,namespace:namespace,passage:bounds) else {continue}
            if case .alert(let alert)=signal,alert.provisional {retained[checker.id]=alert}
            else {retained.removeValue(forKey:checker.id)}
        }
        if let current,let confirmed=try? await current.mistakes() {
            let ids=Set(confirmed.map(\.id))
            signals += observed.subtracting(ids).subtracting(retained.keys).map { .withdrawn(namespace+$0) }
            signals += retained.filter {!ids.contains($0.key)}.values.map { .alert($0) }
            signals += confirmed.compactMap {Self.normalized(.checker($0),namespace:namespace,passage:bounds)}
        }
        listener?.cancel();current?.dispose()
        if session==nil,savedCategory==nil,let category,let mode {try? AVAudioSession.sharedInstance().setCategory(category,mode:mode,options:options)}
        return signals
    }
    private static func location(_ word:WordRef)->RecitationLocation { .init(chapter:word.surah,verse:word.ayah,word:word.word) }
    private static func ruleLabel(_ rule:String)->String {
        switch rule {
        case "wrong_word":"Substitution possible"
        case "omitted_word":"Oubli possible"
        case "added_word":"Ajout avant ce mot"
        case "skipped_passage":"Saut de passage possible"
        case "short_vowel":"Voyelle courte à vérifier"
        case "long_vowel":"Voyelle longue à vérifier"
        case "vowel_length":"Longueur de voyelle à vérifier"
        case "missing_shadda":"Chadda à vérifier"
        case "madd_natural":"Durée de prolongation à vérifier"
        case "tafkheem":"Emphase à vérifier"
        case "ghunna":"Nasalisation à vérifier"
        case "qalqalah":"Qalqala à vérifier"
        default:rule.hasPrefix("consonant_") ? "Articulation des lettres à vérifier" : "Prononciation à vérifier"
        }
    }
    func stop() async {
        preparation=UUID()
        _=await finish()
    }
    func dispose() async {
        await stop();preparationTask?.cancel()
        guard let loaded=sdk else {return}
        sdk=nil
        let old=Self.warmSDK
        Self.warmSDK=(loaded,detailedModel ?? true,verifierAssetAvailable)
        await old?.sdk.dispose()
    }
    static func releaseWarmCache()async {let old=warmSDK;warmSDK=nil;await old?.sdk.dispose()}
}

// Uses monotonic time. Quiet buffers are healthy input, not a stalled microphone.
struct ReaderVoiceHealth {
    var lastBuffer:TimeInterval
    var lastProgress:TimeInterval
    var spoken:TimeInterval=0
    var ended=false
    init(_ now:TimeInterval=ProcessInfo.processInfo.systemUptime) {
        lastBuffer=now;lastProgress=now
    }
    mutating func buffer(_ level:Double,at now:TimeInterval) {
        if level>0.22 {spoken+=max(0,min(0.25,now-lastBuffer))}
        lastBuffer=now
    }
    func stalled(at now:TimeInterval)->Bool {
        ended || now-lastBuffer>=6 || (now-lastProgress>=9 && spoken>=3)
    }
}

@MainActor @Observable final class RecitationController {
    @ObservationIgnored private var health=ReaderVoiceHealth()
    @ObservationIgnored private var watchdog:Task<Void,Never>?
    private var retries=0
    private var recovering=false
    private var sessionErrors=[String:String]()
    var sessionFaultWords:Set<String> {Set(sessionErrors.values)}
    private func monitorPage(_ token:UUID) {
        watchdog?.cancel()
        health=ReaderVoiceHealth()
        guard pageGate != nil else{return}
        watchdog=Task { [weak self] in
            while !Task.isCancelled {
                do{try await Task.sleep(for:.seconds(1))}catch{return}
                guard let self,self.generation==token,self.active,!self.leaving else{return}
                if self.health.stalled(at:ProcessInfo.processInfo.systemUptime) {
                    self.watchdog=nil
                    await self.restartReader()
                    return
                }
            }
        }
    }
    func restartReader()async {
        guard active,!recovering,!leaving,let gate=pageGate,!gate.ids.isEmpty else{return}
        recovering=true
        defer{recovering=false}
        let anchor=min((gate.last ?? -1)+1,gate.ids.count-1)
        let components=gate.ids[anchor].split(separator:":").compactMap{Int($0)}
        var next=passage
        if components.count==3 {
            let chapter=components[0],verse=components[1]
            let last=gate.ids.reversed().first{$0.hasPrefix("\(chapter):")}?.split(separator:":").compactMap{Int($0)}
            if let scope=passage,scope.chapter==chapter,scope.lastVerse>=verse {
                next = .init(chapter:chapter,firstVerse:verse,lastVerse:scope.lastVerse,firstWord:components[2],lastWord:scope.lastWord)
            } else if let chapterInfo=(try? QuranNavigation.bundled())?.chapter(chapter) {
                next = .init(chapter:chapter,firstVerse:verse,lastVerse:chapterInfo.verseCount,firstWord:components[2])
            } else if let last,last.count==3 {
                next = .init(chapter:chapter,firstVerse:verse,lastVerse:last[1],firstWord:components[2],lastWord:last[2])
            }
        }
        let token=UUID();generation=token
        await finishTake(token:token)
        guard generation==token,!leaving,!Task.isCancelled else{return}
        guard retries<3 else {
            retainPageAlerts()
            state = .failed;error="Suivi interrompu. Relance le micro pour reprendre ici."
            return
        }
        retries+=1
        await start(passage:originalPassage==nil && retries>1 ? nil:next,resuming:true)
    }
    var pageGate:PageVoiceGate?
    private func retainPageAlerts() {
        var seen=Set(deferred.map(\.id))
        for alert in alerts where seen.insert(alert.id).inserted {deferred.append(alert)}
        alerts=[]
    }
    private var priorTail=Set<String>()
    func advancePage(ids:[String],first:RecitationLocation)->Bool {
        guard active,!leaving,let previous=location,
              previous.wordID==pageGate?.ids.last,
              previous.chapter==first.chapter,ids.first==first.wordID,
              (first.verse,first.word)>(previous.verse,previous.word),
              passage?.contains(chapter:first.chapter,verse:first.verse,word:first.word) != false else{return false}
        // Keep the live stream, recording and take. Late checker verdicts may
        // still arrive for the last few words of the previous page.
        health=ReaderVoiceHealth();retries=0
        priorTail=Set(pageGate?.ids.suffix(5) ?? [])
        pageGate=PageVoiceGate(ids:ids,continuing:true)
        allowedWordIDs=Set(ids);visiblePageStart=first
        relocationCandidate=nil;spanOrigin=nil;spanEnd=nil;location=nil
        return true
    }
    private var leaving=false
    func leavePage() async {
        leaving=true
        if active || state == .paused {await stop()}
        retainPageAlerts()
        priorTail=[];pageGate=nil;allowedWordIDs=[];location=nil;visiblePageStart=nil
        relocationCandidate=nil;coveredWords=[];spanOrigin=nil;spanEnd=nil
        leaving=false
    }
    func pin(_ p:RecitationLocation) {
        guard active,allowedWordIDs?.contains(p.wordID)==true else{return}
        pageGate?.pin(p.wordID);location=p;relocationCandidate=nil;state = .uncertain
    }
    var visiblePageStart:RecitationLocation?
    /// Optional assignment scope: context visible on the full page is not part of the exercise.
    var allowedWordIDs:Set<String>?
    struct TakeReport:Identifiable {let id:String;let words:Set<String>;let faults:[RecitationAlert];var seconds:Double=0}
    enum State:String { case idle="Arrêt",preparing="Préparation",searching="Recherche du passage",listening="En écoute",paused="Pause",uncertain="Position incertaine",failed="Indisponible" }
    var state:State = .idle
    var progress:Double=0
    var level:Double=0
    var location:RecitationLocation?
    var alerts:[RecitationAlert]=[]
    var deferred:[RecitationAlert]=[]
    var alertTakes:[String:String]=[:]
    var reviewQueue:[RecitationAlert] {
        alerts + deferred.filter {item in !alerts.contains {$0.id==item.id}}
    }
    func decide(_ item:RecitationAlert,later:Bool=false) {
        ignore(item.id)
        deferred.removeAll {$0.id==item.id}
        if later {deferred.append(item)}
    }
    var error:String?
    var denied=false
    var pronunciationRequested=false
    var verifierAvailable=false
    var warming=false
    private(set) var lastTake:TakeReport?
    private var startedAt:Date?
    var verifiedWordIDs:Set<String> {stableWords.subtracting(unverifiedWords).subtracting(Set(takeFaults.values.map {$0.location.wordID}))}
    // Display evidence only. A tracker span never awards learning credit.
    private var coveredWords:Set<String>=[]
    private var spanOrigin:RecitationLocation?
    private var spanEnd:RecitationLocation?
    var readableWords:Set<String> {
        let visible = takeFaults.values.contains {$0.rule=="skipped_passage"} ? stableWords : coveredWords.union(stableWords)
        return visible.subtracting(unverifiedWords).subtracting(takeFaults.values.map {$0.location.wordID})
    }
    private func cover(_ start:RecitationLocation?,through end:RecitationLocation) {
        guard let start,start.chapter==end.chapter,start.verse>0,start.verse<=end.verse,end.verse<=286 else {
            spanOrigin=nil;spanEnd=nil;return
        }
        let previous = spanOrigin==start ? spanEnd : nil
        spanOrigin=start;spanEnd=end
        let first = previous ?? start
        guard first.verse<=end.verse else {return}
        for verse in first.verse...end.verse {
            var word = verse==first.verse ? first.word : 1
            let limit = verse==end.verse ? end.word : 512
            while word>0 && word<=limit {
                let id="\(end.chapter):\(verse):\(word)"
                guard VerifiedVoiceWords.words[id] != nil else {break}
                if allowedWordIDs?.contains(id) != false && passage?.contains(chapter:end.chapter,verse:verse,word:word) != false {
                    coveredWords.insert(id)
                }
                word+=1
            }
        }
    }
    private var warmTask:Task<Void,Never>?
    private var generation=UUID()
    private let engine:any RecitationEngine
    var privatePractice=false {didSet{(engine as? OfficialRecitationEngine)?.privatePractice=privatePractice}}
    private let requestPermission:@MainActor ()async->Bool
    private let notifyError:@MainActor ()->Void
    private var task:Task<Void,Never>?
    private var passage:RecitationPassage?
    var usingGuidedPassage:Bool {passage != nil}
    private var originalPassage:RecitationPassage?
    private var relocationCandidate:RecitationLocation?
    private var handledAlerts:Set<String>=[]
    private var sessionID=UUID()
    private var practiceID:String?
    private var stableWords:Set<String>=[]
    private var takeFaults:[String:RecitationAlert]=[:]
    private var unverifiedWords:Set<String>=[]
    private let owner=UUID()
    private let notifications=VoiceNotificationBag()
    private let correctionOverride:RecitationCorrectionPolicy?
    private(set) var correctionPolicy:RecitationCorrectionPolicy
    init(engine:(any RecitationEngine)? = nil,requestPermission:@escaping @MainActor ()async->Bool = {
        #if DEBUG
        if CommandLine.arguments.contains("--uitest-deny-microphone") {return false}
        #endif
        return await AVAudioApplication.requestRecordPermission()
    },notifyError:@escaping @MainActor ()->Void = {RecitationErrorFeedback.play()},correctionPolicy:RecitationCorrectionPolicy?=nil) {
        self.engine=engine ?? OfficialRecitationEngine()
        self.requestPermission=requestPermission
        self.notifyError=notifyError
        correctionOverride=correctionPolicy;self.correctionPolicy=correctionPolicy ?? .load()
        notifications.add(NotificationCenter.default.addObserver(forName:AVAudioSession.interruptionNotification,object:nil,queue:.main) { [weak self] note in
            let type=(note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt) ?? 0
            if type==AVAudioSession.InterruptionType.began.rawValue { Task { @MainActor in await self?.pause() } }
        })
        notifications.add(NotificationCenter.default.addObserver(forName:AVAudioSession.routeChangeNotification,object:nil,queue:.main) { [weak self] note in
            let raw=(note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt) ?? 0
            guard raw==AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue || raw==AVAudioSession.RouteChangeReason.newDeviceAvailable.rawValue else { return }
            Task { @MainActor in if self?.active == true && self?.state != .preparing { await self?.pause() } }
        })
    }
    var active:Bool { [.preparing,.searching,.listening,.uncertain].contains(state) }
    func prepareAhead()async {
        guard !active,warmTask==nil,!UserDefaults.standard.bool(forKey:"voiceManualProfile.v1") else {return}
        warming=true
        let pending=Task { [weak self] in
            guard let self else {return}
            do {try await engine.prepare { [weak self] value in Task {@MainActor in self?.progress=value}};verifierAvailable=engine.verifierAssetAvailable}
            catch {if !(error is CancellationError) {self.error=error.localizedDescription}}
        }
        warmTask=pending
        await pending.value
        warmTask=nil;warming=false
    }
    func start(passage:RecitationPassage?=nil,resuming:Bool=false) async {
        guard !active else { return }
        guard !UserDefaults.standard.bool(forKey:"voiceManualProfile.v1") else { state = .idle;error="Ce profil utilise la récitation manuelle.";return }
        let token=UUID();generation=token;state = .preparing;progress=0
        priorTail=[];pageGate?.uncertain()
        self.passage=passage
        if !resuming {originalPassage=passage;sessionID=UUID();sessionErrors=[:];retries=0}
        else if let passage,originalPassage != nil,passage.chapter != originalPassage?.chapter {originalPassage=passage}
        if let passage,location?.chapter != passage.chapter {location=nil;relocationCandidate=nil}
        denied=false;error=nil
        let allowed=await requestPermission()
        guard generation==token else { return }
        guard allowed else { denied=true;state = .failed;error="Le microphone est désactivé. La lecture manuelle reste disponible.";return }
        AudioPlayer.shared.pause()
        SpeechPlayback.shared.stop()
        await AudioSessionCoordinator.shared.claim(owner) { [weak self] in await self?.stop() }
        guard generation==token else { AudioSessionCoordinator.shared.release(owner);return }
        let defaults=UserDefaults.standard
        if defaults.object(forKey:"voicePronunciation.v1")==nil { defaults.set(true,forKey:"voicePronunciation.v1") }
        correctionPolicy=correctionOverride ?? .load(defaults)
        pronunciationRequested=correctionPolicy.verifierEnabled && !defaults.bool(forKey:"voiceManualProfile.v1")
        do {
            try await engine.prepare { [weak self] value in Task { @MainActor in guard self?.generation==token else { return };self?.progress=value } }
            verifierAvailable=engine.verifierAssetAvailable
            guard generation==token,!Task.isCancelled else { return }
            let events=try await engine.start(passage:passage,pronunciation:pronunciationRequested)
            if !resuming {coveredWords=[]};spanOrigin=nil;spanEnd=nil
            if resuming || pageGate != nil {retainPageAlerts()}
            practiceID=UUID().uuidString;stableWords=[];takeFaults=[:];unverifiedWords=[];alerts=[];handledAlerts=[]
            lastTake=nil;startedAt=Date()
            guard generation==token else { await engine.stop();return }
            state = .searching
            monitorPage(token)
            task=Task {
                do {
                    for try await signal in events {
                        guard generation==token,!Task.isCancelled else { return }
                        consume(signal)
                    }
                    if generation==token {
                        if pageGate != nil {health.ended=true}
                        else {await stop()}
                    }
                } catch {
                    guard generation==token else { return }
                    if pageGate != nil {health.ended=true;return}
                    await engine.stop();AudioSessionCoordinator.shared.release(owner);state = .failed;self.error=error.localizedDescription
                }
            }
        } catch { if generation==token { await engine.stop();AudioSessionCoordinator.shared.release(owner);state = .failed;self.error=error.localizedDescription } }
    }
    func consume(_ signal:RecitationSignal) {
        switch signal {
        case .level(let value):level=value;health.buffer(value,at:ProcessInfo.processInfo.systemUptime)
        case .position(let value,let stable,let start):
            guard stable else {pageGate?.uncertain();return}
            if pageGate != nil {
                let previousIndex=pageGate?.last ?? (pageGate?.continuing == true ? -1:nil)
                guard !leaving,pageGate?.accept(value.wordID,start:start?.wordID)==true else {state = .uncertain;return}
                if value != location {health=ReaderVoiceHealth();retries=0}
                if let gate=pageGate,let a=previousIndex,let b=gate.last {
                    for missed in gate.omissions(after:a,through:b) {
                        let key="\(sessionID)-gap-\(missed.reference)"
                        consume(.alert(.init(id:key,location:missed,rule:"skipped_passage",label:"Verset oublié · \(missed.reference)")))
                    }
                }
                relocationCandidate=nil;location=value;state = .listening
                cover(start,through:value);stableWords.insert(value.wordID);return
            }
            if let floor=visiblePageStart,(value.chapter,value.verse)<(floor.chapter,floor.verse) {
                let expected=location ?? floor
                consume(.alert(.init(id:"\(practiceID ?? sessionID.uuidString)-previous-page-\(expected.reference)-\(value.reference)",location:expected,rule:"wrong_word",label:"Retour à un verset précédent · \(value.reference)")))
                return
            }
            if let current=location,(value.chapter != current.chapter || abs(value.verse-current.verse)>3) {
                guard let candidate=relocationCandidate,candidate.chapter==value.chapter,abs(candidate.verse-value.verse)<=1,candidate.word != value.word else { relocationCandidate=value;state = .uncertain;return }
            }
            relocationCandidate=nil;location=value;state = .listening
            cover(start,through:value)
            if (allowedWordIDs?.contains(value.wordID) ?? true) && (passage==nil || passage?.contains(chapter:value.chapter,verse:value.verse,word:value.word)==true) {stableWords.insert(value.wordID)}
        case .uncertain:pageGate?.uncertain();state = .uncertain
        case .alert(let value):if correctionPolicy.allows(value.rule) && (priorTail.contains(value.location.wordID) || (allowedWordIDs?.contains(value.location.wordID) ?? true)) && !handledAlerts.contains(value.id) {
            if value.rule=="skipped_passage",alerts.contains(where:{$0.rule==value.rule && $0.location.reference==value.location.reference && $0.id != value.id}) {return}
            guard value.id.hasPrefix("\(sessionID)-gap-") || priorTail.contains(value.location.wordID) || pageGate?.allows(value.location.wordID) != false else{return}
            if value.rule != "skipped_passage" {sessionErrors[value.id]=value.location.wordID}
            takeFaults[value.id]=value
            if let index=alerts.firstIndex(where:{$0.id==value.id}) {alerts[index]=value}
            else {
                alerts.append(value)
                if active {
                    if UserDefaults.standard.bool(forKey:"voiceGrace.v1"){
                        let token=generation
                        Task { [weak self] in
                            try? await Task.sleep(for:.milliseconds(1200))
                            guard let self,self.active,self.generation==token,self.alerts.contains(where:{$0.id==value.id}) else{return}
                            self.notifyError()
                        }
                    } else {notifyError()}
                }
            }
        }
        case .withdrawn(let id):sessionErrors[id]=nil;takeFaults.removeValue(forKey:id);handledAlerts.insert(id);alerts.removeAll { $0.id==id }
        }
    }
    func pause() async { await stop();state = .paused }
    func resume() async {
        var target=passage
        if let scope=passage,let point=location,scope.contains(chapter:point.chapter,verse:point.verse,word:point.word),VerifiedVoiceWords.words[point.wordID] != nil {
            if VerifiedVoiceWords.words["\(point.reference):\(point.word+1)"] != nil,scope.contains(chapter:point.chapter,verse:point.verse,word:point.word+1) {
                target = .init(chapter:scope.chapter,firstVerse:point.verse,lastVerse:scope.lastVerse,firstWord:point.word+1,lastWord:scope.lastWord)
            } else if point.verse<scope.lastVerse {target = .init(chapter:scope.chapter,firstVerse:point.verse+1,lastVerse:scope.lastVerse,firstWord:1,lastWord:scope.lastWord)}
        }
        await start(passage:target,resuming:true)
    }
    func startOrResume(passage:RecitationPassage?)async {
        if state == .paused,passage==originalPassage {await resume()} else {await start(passage:passage)}
    }
    func retryModels() async { let current=passage;await stop();await engine.dispose();await start(passage:current) }
    func stop() async {
        let token=UUID();generation=token;await finishTake(token:token)
    }
    func continuePassage(_ next:RecitationPassage)async {
        guard active else {return}
        let token=UUID();generation=token;await finishTake(token:token)
        guard generation==token else {return}
        await start(passage:next,resuming:pageGate != nil)
    }
    private func finishTake(token:UUID)async {
        watchdog?.cancel();watchdog=nil
        task?.cancel();task=nil
        let finalSignals=await engine.finish()
        guard generation==token else {return}
        // Preserve the decoder's final verdicts, including an error at the last
        // word. Never move the cursor after the microphone has stopped.
        for signal in finalSignals {switch signal {case .alert,.withdrawn:consume(signal);default:break}}
        if let id=practiceID {
            for fault in takeFaults.values {alertTakes[fault.id]=id}
            let valid=stableWords.subtracting(unverifiedWords)
            let seconds=startedAt.map {Date().timeIntervalSince($0)} ?? 0
            if !privatePractice {LearningProgramStore.shared.recordRecitation(takeID:id,wordIDs:valid,faults:Array(takeFaults.values),seconds:seconds,recording:engine.recordedTake,guided:passage != nil,sessionID:sessionID)}
            lastTake = .init(id:id,words:valid,faults:Array(takeFaults.values),seconds:seconds)
        }
        startedAt=nil
        coveredWords=readableWords
        practiceID=nil;stableWords=[];takeFaults=[:]
        AudioSessionCoordinator.shared.release(owner);level=0;state = .idle
    }
    func dispose() async {warmTask?.cancel();await stop();await engine.dispose()}
    func ignore(_ id:String) {if let alert=takeFaults.removeValue(forKey:id) {unverifiedWords.insert(alert.location.wordID)};handledAlerts.insert(id);alerts.removeAll { $0.id==id } }
}

/// A shared owner also lets microphone entry stop French text-to-speech.
@MainActor final class SpeechPlayback {
    static let shared=SpeechPlayback()
    let synthesizer=AVSpeechSynthesizer()
    func stop() { synthesizer.stopSpeaking(at:.immediate) }
}
