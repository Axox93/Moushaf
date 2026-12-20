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
        XCTAssertEqual(reopened.recoveryHighlights(page:520)[word]?.recoveryStage,0)
        XCTAssertEqual(reopened.archive.errors.first?.dates.count,2)
        XCTAssertEqual(reopened.archive.errors.first?.id,original.id)
        let snapshot=try reopened.exportData()
        let imported=LearningProgramStore(url:url.appendingPathExtension("import"))
        defer {try? FileManager.default.removeItem(at:url.appendingPathExtension("import"))}
        try imported.restoreData(snapshot);try imported.restoreData(snapshot)
        XCTAssertEqual(imported.archive.recitationPractices?.count,reopened.archive.recitationPractices?.count)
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
