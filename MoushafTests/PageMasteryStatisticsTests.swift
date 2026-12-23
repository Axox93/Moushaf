import XCTest
@testable import Moushaf

@MainActor final class PageMasteryStatisticsTests:XCTestCase {
    private let words=[LearningWord(id:"1:1:1",page:1,line:1,chapter:1,verse:1,position:1),LearningWord(id:"1:1:2",page:1,line:1,chapter:1,verse:1,position:2)]
    private func result(_ archive:LearningArchive,_ portion:[LearningWord],_ grade:LearningGrade,_ date:Date,block:LearningBlock = .sabaq,declared:Bool=false)->LearningResult {
        .init(id:UUID(),profileID:archive.profileID,passage:.init(words:portion),block:block,grade:grade,completed:date,due:date.addingTimeInterval(86400),interval:1,activeSeconds:declared ? 0 : 20,hints:[],note:"Test",declared:declared,manualValidation:!declared)
    }
    func testAll604PagesPartialCoverageAndOverlapsWithoutDoubleCounting() {
        var archive=LearningArchive();let date=Date(timeIntervalSince1970:1800000000)
        archive.results=[result(archive,[words[0]],.mastered,date)]
        var data=PageMasteryStatistics(words:words,archive:archive)
        XCTAssertEqual(data.pages.count,604);XCTAssertEqual(data.pages[0].status,.fragile);XCTAssertEqual(data.pages[1].status,.unstarted)
        archive.results.append(result(archive,words,.correct,date.addingTimeInterval(1)))
        data=PageMasteryStatistics(words:words,archive:archive)
        XCTAssertEqual(data.pages[0].status,.good);XCTAssertEqual(data.pages[0].knownWords,2);XCTAssertEqual(data.pages[0].history.count,2)
        archive.results.append(result(archive,words,.mastered,date.addingTimeInterval(2),block:.manzil))
        data=PageMasteryStatistics(words:words,archive:archive)
        XCTAssertEqual(data.pages[0].status,.perfect);XCTAssertEqual(data.pages[0].knownWords,2)
        archive.results.append(result(archive,[words[0]],.forgotten,date.addingTimeInterval(3),block:.manzil))
        data=PageMasteryStatistics(words:words,archive:archive)
        XCTAssertEqual(data.pages[0].status,.again);XCTAssertEqual(data.pages[0].knownWords,2)
    }
    func testCalendarExcludesDeclarationsAndOtherProfilesAndUsesLocalDay() {
        var calendar=Calendar(identifier:.gregorian);calendar.timeZone=TimeZone(secondsFromGMT:7200)!
        let date=Date(timeIntervalSince1970:1800050700),tomorrow=calendar.date(byAdding:.day,value:1,to:date)!
        var archive=LearningArchive()
        archive.results=[result(archive,words,.mastered,date,declared:true),result(archive,words,.correct,date),result(archive,words,.mastered,tomorrow,block:.manzil)]
        let other=LearningArchive();archive.results.append(result(other,words,.mastered,date))
        let data=PageMasteryStatistics(words:words,archive:archive,calendar:calendar)
        XCTAssertEqual(data.results.count,2);XCTAssertEqual(data.count(on:date),1);XCTAssertEqual(data.count(on:tomorrow),1)
        XCTAssertEqual(data.sessions(on:date,calendar:calendar).count,1);XCTAssertEqual(data.pages[0].history.count,2)
    }
    func testRevisionAloneDoesNotGrantMemorizedWords() {
        var archive=LearningArchive();archive.results=[result(archive,words,.mastered,Date(),block:.manzil)]
        let page=PageMasteryStatistics(words:words,archive:archive).pages[0]
        XCTAssertEqual(page.status,.perfect);XCTAssertEqual(page.knownWords,0);XCTAssertEqual(page.fraction,0)
        XCTAssertTrue(StudyWordIndex(archive).known.isEmpty)
    }
    func testFourAssessmentsPreviewMatchesSavedReviewAndMasteryAdvances()async throws {
        let url=FileManager.default.temporaryDirectory.appendingPathComponent("mastery-\(UUID()).json")
        defer {try? FileManager.default.removeItem(at:url)}
        let store=LearningProgramStore(url:url);await store.prepare()
        let ids:Set<String>=["1:1:1"]
        for (assessment,expected) in [(ManualAssessment.again,0),(.hesitant,1),(.good,3),(.fluent,7),(.fluent,14),(.fluent,30)] {
            XCTAssertEqual(store.manualReviewInterval(wordIDs:ids,assessment:assessment),expected)
            try store.validateManual(wordIDs:ids,block:.manzil,assessment:assessment)
            XCTAssertEqual(store.archive.results.last?.interval,expected)
            XCTAssertEqual(store.archive.results.last?.grade,assessment.grade)
        }
        XCTAssertTrue(store.learned.isEmpty)
    }
}
