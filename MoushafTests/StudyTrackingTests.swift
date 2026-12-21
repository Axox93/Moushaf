import XCTest
@testable import Moushaf

@MainActor final class StudyTrackingTests:XCTestCase {
    private func store()async->LearningProgramStore {let url=FileManager.default.temporaryDirectory.appendingPathComponent("study-\(UUID()).json");let store=LearningProgramStore(url:url);await store.prepare();return store}
    func testManualValidationDeduplicatesAndFailedLearningDoesNotGrantKnowledge()async throws {
        let store=await store(),ids=Set(["1:1:1","1:1:2"]),id=UUID()
        try store.validateManual(wordIDs:ids,block:.sabaq,assessment:.again,id:id)
        XCTAssertTrue(store.learned.isEmpty)
        try store.validateManual(wordIDs:ids,block:.sabaq,assessment:.fluent,activeSeconds:12.5,id:UUID())
        XCTAssertEqual(store.archive.results.last?.activeSeconds,12.5)
        let count=store.archive.results.count
        try store.validateManual(wordIDs:ids,block:.manzil,assessment:.fluent,id:id)
        XCTAssertEqual(store.archive.results.count,count);XCTAssertEqual(store.learned,ids)
        try store.validateManual(wordIDs:ids,block:.sabaq,assessment:.fluent)
        XCTAssertEqual(store.learned,ids)
        let nav=try QuranNavigation.bundled(),summary=StudySummary.build(words:store.words,archive:store.archive,now:Date(),navigation:nav)
        XCTAssertEqual(summary.acquiredVerses,0,"Partial verses cannot be counted as memorized")
    }
    func testPartialDayValidationKeepsRemainingAssignmentAndLatestReviewWins()async throws {
        let store=await store();var configuration=LearningConfiguration();configuration.quantityMode="Versets";configuration.quantity=2;store.configure(configuration);store.ensureCurrentDayPlan()
        let plan=try XCTUnwrap(store.currentDayPlan),ids=Set(plan.learning)
        let first=try XCTUnwrap(store.words.first {ids.contains($0.id)})
        let verse=Set(store.words.filter {$0.chapter==first.chapter && $0.verse==first.verse && ids.contains($0.id)}.map(\.id))
        try store.validateManual(wordIDs:verse,block:.sabaq,assessment:.fluent)
        XCTAssertEqual(Set(store.today(.sabaq)?.words.map(\.id) ?? []),ids.subtracting(verse))
        try store.validateManual(wordIDs:verse,block:.manzil,assessment:.fluent)
        let index=store.reviewWordIndex
        XCTAssertTrue(verse.allSatisfy {index.latest[$0]?.block == .manzil})
        XCTAssertTrue(index.dueWords(store.words,before:Date()).isEmpty)
    }
    func testFalseAlertPreservesHistoryAndRecurrenceResetsSuccess()async throws {
        let store=await store(),id="1:1:1"
        store.confirmError(wordID:id,page:1,category:"Voyelle",eventID:"first")
        let original=try XCTUnwrap(store.archive.errors.first)
        store.markFalseAlarm(original.id)
        XCTAssertEqual(store.archive.errors.first?.status,.falseAlarm)
        XCTAssertNil(store.recoveryHighlights(page:1)[id])
        store.confirmError(wordID:id,page:1,category:"Voyelle",eventID:"second")
        XCTAssertEqual(store.archive.errors.first?.id,original.id)
        XCTAssertEqual(store.archive.errors.first?.dates.count,2)
        XCTAssertEqual(store.archive.errors.first?.status,.unchecked)
        try store.validateManual(wordIDs:[id],block:.manzil,assessment:.fluent)
        XCTAssertEqual(store.recoveryHighlights(page:1)[id]?.recoveryStage,1)
        try store.validateManual(wordIDs:[id],block:.manzil,assessment:.fluent)
        XCTAssertNil(store.recoveryHighlights(page:1)[id]);XCTAssertEqual(store.archive.errors.first?.corrections.count,2)
    }
    func testDailyGroupingUnifiesPassagesWithoutDoubleWords() {
        let date=Calendar.current.startOfDay(for:Date()),a=LearningWord(id:"1:1:1",page:1,line:1,chapter:1,verse:1,position:1),b=LearningWord(id:"1:1:2",page:1,line:1,chapter:1,verse:1,position:2)
        let groups=PlannedLearning.grouped([.init(date:date,block:.sabqi,passage:.init(words:[a])),.init(date:date.addingTimeInterval(3600),block:.sabqi,passage:.init(words:[a,b]))])
        XCTAssertEqual(groups.count,1);XCTAssertEqual(groups.first?.words.count,2)
    }
    func testEveryCanonicalWordHasFrenchUnitAndSharedPhraseIsNotRepeated()async throws {
        let store=await store();XCTAssertEqual(store.words.count,77432)
        XCTAssertTrue(store.words.allSatisfy {!(FrenchTranslation.word($0.id) ?? "").isEmpty})
        let verses=Dictionary(grouping:store.words,by:{"\($0.chapter):\($0.verse)"})
        XCTAssertEqual(verses.count,6236)
        for (reference,words) in verses {let units=FrenchTranslation.units(reference);XCTAssertEqual(Set(units.flatMap(\.wordIDs)),Set(words.map(\.id)),reference)}
        let units=FrenchTranslation.units("2:181"),unit=try XCTUnwrap(units.first {$0.wordIDs.contains("2:181:3")})
        XCTAssertEqual(unit.wordIDs,["2:181:3","2:181:4"])
        XCTAssertEqual(units.filter {$0.id==unit.id}.count,1)
    }
    func testOptionalNewFieldsDoNotBreakLegacyArchive()throws {
        let archive=LearningArchive();let data=try JSONEncoder().encode(archive)
        var object=try XCTUnwrap(JSONSerialization.jsonObject(with:data) as? [String:Any]);object.removeValue(forKey:"readingSessions");object.removeValue(forKey:"dailyPlans")
        let decoded=try JSONDecoder().decode(LearningArchive.self,from:JSONSerialization.data(withJSONObject:object))
        XCTAssertEqual(decoded.profileID,archive.profileID);XCTAssertNil(decoded.dailyPlans)
        XCTAssertNil(RecitationFiles.url("../outside.m4a"));XCTAssertNil(RecitationFiles.url("private.json"))
        XCTAssertNotNil(RecitationFiles.url(UUID().uuidString+".m4a"))
    }
}
