import XCTest
import Tilawa
@testable import Moushaf

@MainActor final class ProgrammeAndFaultTests:XCTestCase {
    func testInsertionsAnchorNextExpectedWordAcrossUnrelatedVerses() {
        for (chapter,verse,word) in [(1,5,2),(2,286,9),(44,12,3),(50,40,4),(74,56,7),(114,6,2)] {
            for state in ["confirmed","suspected","uncertain"] {
                let event=TilawaEvent(json:"""
                {"type":"checker","v":1,"id":"insert","timeMs":1000,"state":"\(state)","errorClass":"added_word","location":{"surah":\(chapter),"ayah":\(verse),"word":\(word)},"expected":"expected","observed":"extra","confidence":0.95}
                """)
                guard case .alert(let alert)?=OfficialRecitationEngine.normalized(event,namespace:"test:") else {XCTFail("Missing generic insertion at \(chapter):\(verse):\(word), \(state)");continue}
                XCTAssertEqual(alert.location.wordID,"\(chapter):\(verse):\(word)")
                XCTAssertEqual(alert.provisional,state != "confirmed")
                XCTAssertTrue(alert.label.hasPrefix("Ajout avant ce mot"))
                var feedback=0
                let voice=RecitationController(engine:PrewarmProbe(),requestPermission:{false},notifyError:{feedback+=1},correctionPolicy:.init(vowels:true,tajweed:false))
                voice.consume(.position(.init(chapter:chapter,verse:verse,word:word),stable:true))
                voice.consume(.alert(alert));voice.consume(.alert(alert))
                XCTAssertEqual(voice.alerts.count,1);XCTAssertEqual(feedback,1)
            }
        }
    }
    func testUncertainLowConfidenceInsertionRemainsUnverified() {
        let event=TilawaEvent(json:"""
        {"type":"checker","v":1,"id":"weak-addition","timeMs":1000,"state":"uncertain","errorClass":"added_word","location":{"surah":2,"ayah":10,"word":3},"observed":"extra","confidence":0.4}
        """)
        guard case .withdrawn?=OfficialRecitationEngine.normalized(event,namespace:"test:") else {XCTFail("No invented fault from weak evidence");return}
    }
    func testAddedRabbAlAlaminIsCountedWithoutTajweed() {
        var feedback=0
        let voice=RecitationController(engine:PrewarmProbe(),requestPermission:{false},notifyError:{feedback+=1},correctionPolicy:.init(vowels:true,tajweed:false))
        voice.consume(.position(.init(chapter:74,verse:56,word:7),stable:true))
        let event=TilawaEvent(json:"""
        {"type":"checker","v":1,"id":"addition","timeMs":1000,"state":"confirmed","errorClass":"added_word","location":{"surah":74,"ayah":56,"word":7},"expected":"هuوa","observed":"عAلaمIنa","confidence":0.95}
        """)
        guard let signal=OfficialRecitationEngine.normalized(event,namespace:"test:") else {XCTFail("Missing insertion");return}
        voice.consume(signal);voice.consume(signal)
        XCTAssertEqual(voice.alerts.count,1)
        XCTAssertEqual(voice.alerts.first?.rule,"added_word")
        XCTAssertEqual(voice.alerts.first?.location.reference,"74:56")
        XCTAssertEqual(feedback,1)
    }
    func testAlInsAlJinnSwapIsVisibleAtBothWords() {
        let voice=RecitationController(engine:PrewarmProbe(),requestPermission:{false})
        for word in [5,9] {
            let expected=word==5 ? "لءiںسi" : "لجiنi"
            let observed=word==5 ? "لجiنi" : "لءiںسi"
            let event=TilawaEvent(json:"""
            {"type":"checker","v":1,"id":"swap-\(word)","timeMs":1000,"state":"uncertain","errorClass":"wrong_word","location":{"surah":72,"ayah":6,"word":\(word)},"expected":"\(expected)","observed":"\(observed)","confidence":0.9159}
            """)
            guard let signal=OfficialRecitationEngine.normalized(event,namespace:"test:") else {XCTFail("Missing lexical warning");return}
            voice.consume(signal)
        }
        XCTAssertEqual(Set(voice.alerts.map {$0.location.wordID}),["72:6:5","72:6:9"])
        XCTAssertTrue(voice.alerts.allSatisfy {$0.label=="Mot différent à vérifier"})
    }
    func testWeakLexicalEvidenceIsNotPresentedAsFault() {
        let event=TilawaEvent(json:"""
        {"type":"checker","v":1,"id":"weak","timeMs":1000,"state":"uncertain","errorClass":"wrong_word","location":{"surah":72,"ayah":6,"word":5},"expected":"لءiںسi","observed":"لجiنi","confidence":0.4}
        """)
        guard case .withdrawn?=OfficialRecitationEngine.normalized(event,namespace:"test:") else {XCTFail("Weak evidence must remain unverified");return}
    }
    func testKnowledgeAndReviewCyclePreserveHistoryAndSelectedDays()async throws {
        let url=FileManager.default.temporaryDirectory.appendingPathComponent("knowledge-\(UUID()).json")
        defer {try? FileManager.default.removeItem(at:url)}
        var calendar=Calendar(identifier:.gregorian);calendar.timeZone=TimeZone(secondsFromGMT:0)!
        let monday=try XCTUnwrap(ISO8601DateFormatter().date(from:"2026-12-21T12:00:00Z"))
        let store=LearningProgramStore(url:url,clock:LearningClock(now:{monday},calendar:calendar));await store.prepare()
        var configuration=LearningConfiguration();configuration.weekdays=[2];store.configure(configuration)
        let ids=Set(store.words.filter {$0.chapter==1 && $0.verse<=2}.map(\.id))
        store.declareAcquired(wordIDs:ids)
        XCTAssertNotNil(store.today(.sabaq),"Declaring existing knowledge is not today's completed lesson")
        let history=store.archive.results.map(\.id),due=store.archive.results.map(\.due)
        store.declareAcquired(wordIDs:ids);store.distributeReviewCycle(days:7)
        XCTAssertEqual(store.archive.results.map(\.id),history)
        XCTAssertEqual(store.learned,ids);XCTAssertEqual(store.activeSeconds,0)
        XCTAssertEqual(store.archive.results.map(\.due),due)
        XCTAssertTrue(store.forecast(days:7).allSatisfy {store.clock.calendar.component(.weekday,from:$0.date)==2})
        let reopened=LearningProgramStore(url:url)
        XCTAssertEqual(reopened.learned,ids)
    }
    func testFinishingOneReviewDoesNotHideTheOtherReviewsDueToday()async throws {
        let url=FileManager.default.temporaryDirectory.appendingPathComponent("reviews-\(UUID()).json")
        defer {try? FileManager.default.removeItem(at:url)}
        try await checkRemainingReview(.manzil,url:url)
    }
    func testRemainingRecentAfterOneValidation()async throws {
        let url=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer {try? FileManager.default.removeItem(at:url)}
        try await checkRemainingReview(.sabqi,url:url)
    }
    private func checkRemainingReview(_ block:LearningBlock,url:URL)async throws {
        var now=try XCTUnwrap(Calendar.current.date(from:DateComponents(year:2027,month:1,day:4,hour:12)))
        let store=LearningProgramStore(url:url,clock:LearningClock(now:{now}));await store.prepare();var config=LearningConfiguration();config.reviewPagesPerDay=2;store.configure(config)
        let words=store.words.filter{$0.page<=2}
        if block == .manzil {store.declareAcquired(wordIDs:Set(words.map(\.id)))}
        else {
            store.begin(.sabaq,passage:.init(words:words))
            store.complete(try XCTUnwrap(store.archive.draft),grade:.correct,note:"Apprentissage",tomorrow:false)
        }
        now=store.clock.adding(4,to:now)
        store.ensureCurrentDayPlan()
        let grouped=try XCTUnwrap(store.today(block))
        XCTAssertEqual(grouped.pages.count,2,"Completing one part keeps the rest of the daily budget available")
        let firstPage=try XCTUnwrap(grouped.pages.first)
        let first=LearningPassage(words:grouped.words.filter {$0.page==firstPage})
        store.begin(block,passage:first)
        let draft=try XCTUnwrap(store.archive.draft)
        store.complete(draft,grade:.correct,note:"Révision",tomorrow:false)
        let second=try XCTUnwrap(store.today(block))
        XCTAssertNotEqual(first.id,second.id)
        XCTAssertEqual(second.pages,[2])
    }
    func testIntensiveAlwaysUsesPagesAndReverseStartFollowsChapterOrder() {
        var config=LearningConfiguration();config.setRhythm("Intensif",unit:"Versets")
        XCTAssertEqual(config.effectiveQuantityMode,"Pages");XCTAssertEqual(config.quantity,1)
        config.quantityMode="Versets"
        XCTAssertEqual(config.effectiveQuantityMode,"Pages","Advanced settings cannot silently turn intensive pages into verses")
        var legacy=LearningConfiguration()
        legacy.days=[LearningDayType.morning.rawValue:.init(lines:3,reviewMinutes:15,reminderHour:7,reminderMinute:30)]
        legacy.setRhythm("Intermédiaire")
        XCTAssertEqual(legacy.days?[LearningDayType.morning.rawValue]?.lines,8)
        XCTAssertEqual(legacy.days?[LearningDayType.morning.rawValue]?.reminderHour,7)
        config.reverseChapters=true;config.startReference="51:1"
        let words=[50,51,52].flatMap {c in (1...2).map {v in LearningWord(id:"\(c):\(v):1",page:520,line:v,chapter:c,verse:v,position:1)}}
        XCTAssertEqual(config.candidateWords(from:words,navigation:nil).map(\.id),["51:1:1","51:2:1","50:1:1","50:2:1"])
    }
    func testActualSDKCheckerClassesAreVisibleAndPartialVerseBoundsAreRespected() {
        for rule in ["wrong_word","omitted_word","skipped_passage"] {
            let event=TilawaEvent(json:"""
            {"type":"checker","v":1,"id":"fault","timeMs":1000,"state":"confirmed","errorClass":"\(rule)","location":{"surah":50,"ayah":36,"word":3},"confidence":0.9}
            """)
            let signal=OfficialRecitationEngine.normalized(event,namespace:"take:")
            guard case .alert(let alert)?=signal else {XCTFail("Missing real SDK error class \(rule)");continue}
            XCTAssertEqual(alert.rule,rule);XCTAssertEqual(alert.location.reference,"50:36")
            XCTAssertNil(OfficialRecitationEngine.normalized(event,namespace:"take:",passage:.init(chapter:50,firstVerse:36,lastVerse:45,firstWord:4)))
        }
    }
    func testDecoderFinalVerdictIsNotLostOnStopOrCountedTwice()async {
        let alert=RecitationAlert(id:"final",location:.init(chapter:50,verse:36,word:1),rule:"wrong_word",label:"Substitution possible")
        let engine=FinalVerdictEngine(signals:[.alert(alert)])
        let voice=RecitationController(engine:engine)
        await voice.stop();await voice.stop()
        XCTAssertEqual(voice.alerts.count,1)
        voice.ignore(alert.id);await voice.stop()
        XCTAssertTrue(voice.alerts.isEmpty)
    }
    func testStoppingDuringChapterHandoffPreventsLateMicrophoneRestart()async {
        let engine=DelayedFinishEngine()
        let voice=RecitationController(engine:engine,requestPermission:{false})
        voice.state = .listening
        let handoff=Task {await voice.continuePassage(.init(chapter:49,firstVerse:1,lastVerse:18))}
        for _ in 0..<100 {if engine.pending != nil {break};await Task.yield()}
        guard let pending=engine.pending else {handoff.cancel();XCTFail("Handoff did not begin");return}
        await voice.stop()
        pending.resume(returning:[]);engine.pending=nil
        await handoff.value
        XCTAssertEqual(voice.state,.idle,"An explicit stop must cancel continuation, including background/departure stops")
    }
}
@MainActor private final class DelayedFinishEngine:RecitationEngine {
    var pending:CheckedContinuation<[RecitationSignal],Never>?
    var calls=0
    func prepare(progress:@escaping @Sendable (Double)->Void)async throws {}
    func start(passage:RecitationPassage?,pronunciation:Bool)async throws->AsyncThrowingStream<RecitationSignal,Error> {AsyncThrowingStream {$0.finish()}}
    func stop()async {}
    func finish()async->[RecitationSignal] {calls+=1;if calls==1 {return await withCheckedContinuation {pending=$0}};return []}
}
@MainActor private final class FinalVerdictEngine:RecitationEngine {
    let signals:[RecitationSignal]
    init(signals:[RecitationSignal]) {self.signals=signals}
    func prepare(progress:@escaping @Sendable (Double)->Void)async throws {}
    func start(passage:RecitationPassage?,pronunciation:Bool)async throws->AsyncThrowingStream<RecitationSignal,Error> {AsyncThrowingStream {$0.finish()}}
    func stop()async {}
    func finish()async->[RecitationSignal] {signals}
}
