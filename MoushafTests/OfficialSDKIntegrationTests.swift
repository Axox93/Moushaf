import XCTest
import AVFoundation
import Tilawa
@testable import Moushaf

final class OfficialSDKIntegrationTests:XCTestCase {
    func testFullModelAndPronunciationPolicyOnOfficialAudio()async throws {
        #if targetEnvironment(simulator)
        let root=URL(fileURLWithPath:#filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("build/VoiceTestAssets")
        var options=TilawaOptions(tier:.full,telemetry:false);options.models="v3";options.recordEvidence=false;options.cacheDirectory=root.appendingPathComponent("models")
        XCTAssertTrue(FileManager.default.fileExists(atPath:root.appendingPathComponent("models/tilawa-v3-full-c16-l256-int8@1/model.onnx").path))
        let engine=try await Tilawa.create(options)
        XCTAssertEqual(engine.model.id,"tilawa-v3-full-c16-l256-int8")
        let session=try await engine.startMemorization(Passage(surah:36,fromAyah:1,toAyah:5),policy:SessionPolicy(confirm:.nextWord,pronunciation:.all))
        let stream=session.events
        let collected=Task { ()async throws->[TilawaEvent] in var events:[TilawaEvent]=[];for try await event in stream {events.append(event)};return events}
        let file=try AVAudioFile(forReading:root.appendingPathComponent("sample.wav"))
        while file.framePosition<file.length {
            let buffer=try XCTUnwrap(AVAudioPCMBuffer(pcmFormat:file.processingFormat,frameCapacity:4410))
            try file.read(into:buffer,frameCount:4410);session.pushAudio(buffer)
        }
        _=try await session.end()
        let result=try await collected.value
        let positions=result.filter {if case .position(let p)=$0 {return p.state == .locked};return false}
        XCTAssertFalse(positions.isEmpty)
        let mistakes=try await session.mistakes()
        XCTAssertTrue(mistakes.isEmpty,"A clean clip must not be relabelled as a vowel mistake to suggest greater precision")
        print("VOICE-FULL stableEvents=\(positions.count) mistakes=\(mistakes.count) wrongVowelAccuracy=notMeasured")
        await engine.dispose()
        #else
        throw XCTSkip("Official audio requires simulator assets")
        #endif
    }
    func testGuidedDeliberateOmissionIsDetectedByRealModel()async throws {
        #if targetEnvironment(simulator)
        let root=URL(fileURLWithPath:#filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("build/VoiceTestAssets")
        let fixture=root.appendingPathComponent("sample.wav")
        try XCTSkipUnless(FileManager.default.fileExists(atPath:fixture.path),"Official acoustic assets must be prepared first")
        var options=TilawaOptions(tier:.lite,telemetry:false);options.models="v3";options.recordEvidence=false;options.cacheDirectory=root.appendingPathComponent("models")
        let engine=try await Tilawa.create(options)
        let session=try await engine.startMemorization(Passage(surah:36,fromAyah:1,toAyah:5),policy:SessionPolicy(confirm:.nextWord,pronunciation:.all))
        let events=session.events
        let collected=Task { () async throws->[TilawaEvent] in var result:[TilawaEvent]=[];for try await event in events {result.append(event)};return result }
        let file=try AVAudioFile(forReading:fixture)
        // Test-only edit of the licensed official clip: remove 9.55–15.60 s,
        // around ayah 36:3. This is not a recorded human mistake or a live test.
        let cutStart=AVAudioFramePosition(9.55*file.processingFormat.sampleRate),cutEnd=AVAudioFramePosition(15.60*file.processingFormat.sampleRate)
        while file.framePosition<file.length {
            if file.framePosition>=cutStart && file.framePosition<cutEnd {file.framePosition=cutEnd}
            let limit=file.framePosition<cutStart ? cutStart : file.length
            let count=AVAudioFrameCount(min(4410,limit-file.framePosition))
            if count==0 {continue}
            let buffer=try XCTUnwrap(AVAudioPCMBuffer(pcmFormat:file.processingFormat,frameCapacity:count))
            try file.read(into:buffer,frameCount:count);session.pushAudio(buffer)
        }
        _=try await session.end()
        let result=try await collected.value
        let mistakes=try await session.mistakes()
        print("VOICE-OMISSION confirmed=\(mistakes.map {"\($0.errorClass.rawValue)@\($0.location.surah):\($0.location.ayah):\($0.location.word)"}) checkerEvents=\(result.filter {if case .checker=$0 {return true};return false}.count)")
        XCTAssertTrue(mistakes.contains {$0.location.surah==36 && $0.location.ayah==3 && ["skipped_passage","omitted_word","wrong_word"].contains($0.errorClass.rawValue)},"The real model must detect the deliberately omitted passage, not a fabricated timer-based warning")
        await engine.dispose()
        #else
        throw XCTSkip("Real acoustic regression requires the ARM64 simulator assets")
        #endif
    }
    func testRealV3FreeAndGuidedPronunciationPoliciesAndSilence()async throws {
        #if targetEnvironment(simulator)
        let root=URL(fileURLWithPath:#filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("build/VoiceTestAssets")
        let directory=root.appendingPathComponent("models")
        try XCTSkipUnless(FileManager.default.fileExists(atPath:root.appendingPathComponent("sample.wav").path),"Prepare the pinned official test assets first; no live microphone is tested here.")
        let verified=try VoiceAssets.verifyCache(root:directory,discardCorrupt:false)
        XCTAssertEqual(verified.count,4)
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
