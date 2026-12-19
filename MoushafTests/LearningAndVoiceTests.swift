import XCTest
@testable import Moushaf

@MainActor final class LearningAndVoiceTests:XCTestCase {
    private let words=(1...12).map { LearningWord(id:"2:3:\($0)",page:2,line:($0-1)/4+1,chapter:2,verse:3,position:$0) }
    func testLineBoundaryResumesAtNextWordWithoutOmission()throws {
        let first=try XCTUnwrap(LearningSchedule.passage(from:words,after:[],lines:2))
        XCTAssertEqual(first.words.map(\.position),Array(1...8))
        let second=try XCTUnwrap(LearningSchedule.passage(from:words,after:Set(first.words.map(\.id)),lines:1))
        XCTAssertEqual(second.words.map(\.position),Array(9...12))
        XCTAssertNil(LearningSchedule.passage(from:words,after:Set(words.map(\.id)),lines:2))
    }
    func testSessionCompletionIsIdempotentAndUsesLocalCalendar()throws {
        let url=FileManager.default.temporaryDirectory.appendingPathComponent("learning-\(UUID()).json")
        defer { try? FileManager.default.removeItem(at:url) }
        var calendar=Calendar(identifier:.gregorian);calendar.timeZone=try XCTUnwrap(TimeZone(identifier:"Europe/Paris"))
        let now=try XCTUnwrap(ISO8601DateFormatter().date(from:"2026-03-28T22:30:00Z"))
        let clock=LearningClock(now:{now},calendar:calendar)
        let store=LearningProgramStore(url:url,clock:clock)
        store.configure(.init())
        let passage=LearningPassage(words:words)
        store.begin(.sabaq,passage:passage)
        let draft=try XCTUnwrap(store.archive.draft)
        store.complete(draft,grade:.difficult,note:"test",tomorrow:false)
        store.complete(draft,grade:.difficult,note:"test",tomorrow:false)
        XCTAssertEqual(store.archive.results.count,1)
        XCTAssertEqual(calendar.component(.day,from:store.archive.results[0].due),29)
        XCTAssertEqual(calendar.component(.hour,from:store.archive.results[0].due),0)
        let reopened=LearningProgramStore(url:url,clock:clock)
        XCTAssertEqual(reopened.archive.results.count,1)
        XCTAssertEqual(reopened.learned.count,12)
    }
    func testMasteryIntervalsAndDifficultyAreExplicit() {
        XCTAssertEqual(LearningSchedule.interval(grade:.mastered,previous:nil),7)
        XCTAssertEqual(LearningSchedule.interval(grade:.mastered,previous:7),14)
        XCTAssertEqual(LearningSchedule.interval(grade:.mastered,previous:14),30)
        XCTAssertEqual(LearningSchedule.interval(grade:.difficult,previous:30),1)
        XCTAssertEqual(LearningSchedule.interval(grade:.forgotten,previous:30),0)
    }
    func testVoiceProvisionalPositionDoesNotAdvanceAndResolvedAlertDisappears() {
        let voice=RecitationController()
        let location=RecitationLocation(chapter:2,verse:6,word:1)
        voice.consume(.position(location,stable:false))
        XCTAssertNil(voice.location)
        voice.consume(.position(location,stable:true))
        voice.consume(.uncertain)
        XCTAssertEqual(voice.location,location)
        let alert=RecitationAlert(id:"fixture",location:location,rule:"omitted_word",label:"Oubli possible")
        voice.consume(.alert(alert));voice.consume(.alert(alert))
        XCTAssertEqual(voice.alerts.count,1)
        voice.consume(.withdrawn("fixture"))
        XCTAssertTrue(voice.alerts.isEmpty)
    }
}
