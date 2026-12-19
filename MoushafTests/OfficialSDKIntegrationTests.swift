import XCTest
import AVFoundation
import Tilawa
@testable import Moushaf

final class OfficialSDKIntegrationTests:XCTestCase {
    func testRealV3FreeAndGuidedPronunciationPoliciesAndSilence()async throws {
        #if targetEnvironment(simulator)
        let root=URL(fileURLWithPath:#filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("build/VoiceTestAssets")
        let directory=root.appendingPathComponent("models")
        try XCTSkipUnless(FileManager.default.fileExists(atPath:root.appendingPathComponent("sample.wav").path),"Prepare the pinned official test assets first; no live microphone is tested here.")
        let verified=try VoiceAssets.verifyCache(root:directory,discardCorrupt:false)
        XCTAssertEqual(verified.count,3)
        var options=TilawaOptions(tier:.lite,telemetry:false);options.models="v3";options.recordEvidence=false;options.cacheDirectory=directory
        let engine=try await Tilawa.create(options)
        XCTAssertEqual(engine.model.id,"tilawa-v3-lite-c16-l256-int8")
        for guided in [false,true] {
            for pronunciation in [false,true] {
                let policy=SessionPolicy(confirm:.nextWord,pronunciation:pronunciation ? .all : nil)
                let session=guided ? try await engine.startMemorization(Passage(surah:36,fromAyah:1,toAyah:5),policy:policy) : try await engine.startFreeRecitation(policy:policy)
                let events=session.events
                let collected=Task { () async throws->[TilawaEvent] in var result:[TilawaEvent]=[];for try await event in events { result.append(event) };return result }
                let file=try AVAudioFile(forReading:root.appendingPathComponent("sample.wav"))
                let start=Date()
                while file.framePosition<file.length {
                    let buffer=try XCTUnwrap(AVAudioPCMBuffer(pcmFormat:file.processingFormat,frameCapacity:4410))
                    try file.read(into:buffer,frameCount:4410);session.pushAudio(buffer)
                }
                _=try await session.end()
                let result=try await collected.value
                let locked=result.compactMap { event -> PositionEvent? in if case .position(let p)=event,p.state == .locked { return p };return nil }
                XCTAssertFalse(locked.isEmpty,"The official clean fixture should produce stable tracking, without implying V5 execution.")
                XCTAssertTrue(locked.allSatisfy {$0.observed.allSatisfy {$0.word.surah==36 && (1...5).contains($0.word.ayah)}})
                let alerts=result.filter { if case .checker(let m)=$0 { return m.state == .confirmed };return false }.count
                print("VOICE-INTEGRATION guided=\(guided) pronunciation=\(pronunciation) stableEvents=\(locked.count) alerts=\(alerts) processingSeconds=\(Date().timeIntervalSince(start)) simulatorOnly=true v5Execution=unobservable")
            }
        }
        let silence=try await engine.startFreeRecitation(policy:SessionPolicy(pronunciation:.all))
        let stream=silence.events
        let collected=Task { () async throws->[TilawaEvent] in var events:[TilawaEvent]=[];for try await event in stream { events.append(event) };return events }
        silence.pushAudio(Array(repeating:0,count:16_000*5),sampleRate:16_000)
        _=try await silence.end()
        let events=try await collected.value
        XCTAssertFalse(events.contains { if case .position(let p)=$0 { return p.state == .locked };return false })
        await engine.dispose()
        #else
        throw XCTSkip("Run this fixture test in an ARM64 simulator. Physical microphone validation uses the separate device protocol.")
        #endif
    }
}
