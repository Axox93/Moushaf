import XCTest
import Tilawa
@testable import Moushaf

@MainActor final class ErrorRecoveryTests:XCTestCase {
    func testRedYellowClearPersistsAndFailureResetsWithoutDeletingHistory()throws {
        let url=FileManager.default.temporaryDirectory.appendingPathComponent("recovery-\(UUID()).json")
        defer {try? FileManager.default.removeItem(at:url)}
        let store=LearningProgramStore(url:url)
        let word="50:36:1"
        let fault=RecitationAlert(id:"vowel-1",location:.init(chapter:50,verse:36,word:1),rule:"short_vowel",label:"Voyelle courte à vérifier")
        store.recordRecitation(takeID:"error",wordIDs:[word],faults:[fault])
        XCTAssertTrue(store.archive.errors.isEmpty)
        XCTAssertEqual(store.voiceReports.count,1)
        try store.decideDoubt(fault,take:"error",annotation:UUID(),page:520,type:fault.label)
        XCTAssertThrowsError(try store.decideDoubt(fault,take:"error",annotation:UUID(),page:520,type:fault.label))
        let original=try XCTUnwrap(store.archive.errors.first)
        XCTAssertEqual(store.recoveryHighlights(page:520)[word]?.recoveryStage,0)
        store.recordRecitation(takeID:"silence-or-page-turn",wordIDs:[],faults:[])
        XCTAssertEqual(store.recoveryHighlights(page:520)[word]?.recoveryStage,0)
        store.recordRecitation(takeID:"correct-1",wordIDs:[word],faults:[])
        store.recordRecitation(takeID:"correct-1",wordIDs:[word],faults:[])
        XCTAssertEqual(store.recoveryHighlights(page:520)[word]?.recoveryStage,1)
        let reopened=LearningProgramStore(url:url)
        XCTAssertEqual(reopened.recoveryHighlights(page:520)[word]?.recoveryStage,1)
        reopened.recordRecitation(takeID:"correct-2",wordIDs:[word],faults:[])
        XCTAssertNil(reopened.recoveryHighlights(page:520)[word])
        XCTAssertEqual(reopened.archive.errors.first?.id,original.id)
        XCTAssertEqual(reopened.archive.errors.first?.corrections.count,2)
        let second=RecitationAlert(id:"vowel-2",location:fault.location,rule:fault.rule,label:fault.label)
        reopened.recordRecitation(takeID:"relapse",wordIDs:[word],faults:[second])
        try reopened.decideDoubt(second,take:"relapse",annotation:UUID(),page:520,type:second.label)
        XCTAssertEqual(reopened.recoveryHighlights(page:520)[word]?.recoveryStage,0)
        XCTAssertEqual(reopened.archive.errors.first?.dates.count,2)
        XCTAssertEqual(reopened.archive.errors.first?.id,original.id)
        let snapshot=try reopened.exportData()
        let imported=LearningProgramStore(url:url.appendingPathExtension("import"))
        defer {try? FileManager.default.removeItem(at:url.appendingPathExtension("import"))}
        try imported.restoreData(snapshot);try imported.restoreData(snapshot)
        XCTAssertEqual(imported.archive.recitationPractices?.count,reopened.archive.recitationPractices?.count)
    }
    func testDoubtDecisionsAndHistory()throws {
        let url=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer {try? FileManager.default.removeItem(at:url)}
        let s=LearningProgramStore(url:url)
        let a=RecitationAlert(id:"a",location:.init(chapter:2,verse:58,word:1),rule:"wrong_word",label:"Mot")
        let b=RecitationAlert(id:"b",location:a.location,rule:a.rule,label:a.label)
        s.recordRecitation(takeID:"one",wordIDs:[],faults:[a,b])
        try s.decideDoubt(a,take:"one")
        XCTAssertTrue(s.archive.errors.isEmpty)
        try s.decideDoubt(b,take:"one",annotation:UUID(),page:9,type:"Confusion",other:"7:161")
        let reopened=LearningProgramStore(url:url)
        XCTAssertEqual(reopened.voiceReports.compactMap{$0.other},["7:161"])
        XCTAssertEqual(reopened.archive.errors.count,1)
        XCTAssertEqual(reopened.voiceReports.filter{!$0.resolved}.count,0)
    }
    func testPortionAcrossSurahsAndDifferences(){
        let words=[(99,7),(99,8),(100,1),(100,2)].map{c,v in LearningWord(id:"\(c):\(v):1",page:599,line:1,chapter:c,verse:v,position:1)}
        XCTAssertEqual(PortionPlanner.select(words,mode:1,end:nil,done:[]),Array(words.prefix(2)))
        XCTAssertEqual(PortionPlanner.select(words,mode:2,end:"100:1",done:[words[0].id]),Array(words[1...2]))
        XCTAssertEqual(PortionPlanner.select(words,mode:0,end:nil,done:Set(words.map(\.id))),[])
        XCTAssertEqual(SimilarIndex.differences(["قال","لهم","ربهم"],["قال","ربهم"]),[1])
    }
    func testVowelClassesAreRoutedWithTheirCanonicalWord() {
        for rule in ["short_vowel","long_vowel","vowel_length","missing_shadda"] {
            let event=TilawaEvent(json:"""
            {"type":"checker","v":1,"id":"vowel","timeMs":1000,"state":"confirmed","errorClass":"\(rule)","location":{"surah":50,"ayah":36,"word":1},"confidence":0.9}
            """)
            guard case .alert(let alert)?=OfficialRecitationEngine.normalized(event,namespace:"take:") else {XCTFail(rule);continue}
            XCTAssertEqual(alert.rule,rule);XCTAssertEqual(alert.location.wordID,"50:36:1")
            XCTAssertFalse(alert.label.isEmpty)
        }
    }
    func testLegacyErrorWithoutNewFieldsRemainsRed()throws {
        let error=LearningPersonalError(profileID:UUID(),wordID:"50:36:1",page:520,category:"Oubli",dates:[Date()])
        let encoded=try JSONEncoder().encode(error)
        var object=try XCTUnwrap(JSONSerialization.jsonObject(with:encoded) as? [String:Any])
        object.removeValue(forKey:"successfulReads");object.removeValue(forKey:"lastPracticeTake")
        let decoded=try JSONDecoder().decode(LearningPersonalError.self,from:JSONSerialization.data(withJSONObject:object))
        XCTAssertNil(decoded.successfulReads);XCTAssertFalse(decoded.corrected);XCTAssertEqual(decoded.id,error.id)
    }
}
