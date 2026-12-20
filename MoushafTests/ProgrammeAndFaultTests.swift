import XCTest
import Tilawa
@testable import Moushaf

@MainActor final class ProgrammeAndFaultTests:XCTestCase {
    func testIntensiveAlwaysUsesPagesAndReverseStartFollowsChapterOrder() {
        var config=LearningConfiguration();config.setRhythm("Intensif",unit:"Versets")
        XCTAssertEqual(config.effectiveQuantityMode,"Pages");XCTAssertEqual(config.quantity,1)
        config.quantityMode="Versets"
        XCTAssertEqual(config.effectiveQuantityMode,"Pages","Advanced settings cannot silently turn intensive pages into verses")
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
}
@MainActor private final class FinalVerdictEngine:RecitationEngine {
    let signals:[RecitationSignal]
    init(signals:[RecitationSignal]) {self.signals=signals}
    func prepare(progress:@escaping @Sendable (Double)->Void)async throws {}
    func start(passage:RecitationPassage?,pronunciation:Bool)async throws->AsyncThrowingStream<RecitationSignal,Error> {AsyncThrowingStream {$0.finish()}}
    func stop()async {}
    func finish()async->[RecitationSignal] {signals}
}
