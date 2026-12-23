import XCTest
import Tilawa
@testable import Moushaf

@MainActor final class RecitationCorrectionPolicyTests:XCTestCase {
    func testFreshPreferencesDefaultToWordsAndVowelsWithoutTajweed()throws {
        let suite="correction-policy-\(UUID())",defaults=try XCTUnwrap(UserDefaults(suiteName:suite))
        defer {defaults.removePersistentDomain(forName:suite)}
        let policy=RecitationCorrectionPolicy.load(defaults)
        XCTAssertTrue(policy.vowels);XCTAssertFalse(policy.tajweed)
        for rule in ["wrong_word","omitted_word","added_word","skipped_passage","short_vowel","long_vowel"] {XCTAssertTrue(policy.allows(rule),rule)}
        for rule in ["vowel_length","missing_shadda","madd_natural","ghunna","qalqalah","tafkheem","consonant_place","unknown"] {XCTAssertFalse(policy.allows(rule),rule)}
        let encoded=try JSONEncoder().encode(SessionPolicy(pronunciation:policy.pronunciation))
        let json=try XCTUnwrap(JSONSerialization.jsonObject(with:encoded) as? [String:Any])
        let pronunciation=try XCTUnwrap(json["pronunciation"] as? [String:Any])
        XCTAssertEqual(Set(try XCTUnwrap(pronunciation["classes"] as? [String])),["short_vowel","long_vowel"])
    }
    func testTajweedIsAnIndependentExplicitOptInAndExportedPreference() {
        let policy=RecitationCorrectionPolicy(vowels:false,tajweed:true)
        XCTAssertTrue(policy.verifierEnabled);XCTAssertTrue(policy.allows("ghunna"));XCTAssertTrue(policy.allows("madd_natural"));XCTAssertTrue(policy.allows("missing_shadda"))
        XCTAssertFalse(policy.allows("short_vowel"));XCTAssertFalse(policy.allows("added_word"))
        XCTAssertTrue(PersonalPreferenceKeys.contains(RecitationCorrectionPolicy.tajweedKey))
        XCTAssertNil(RecitationCorrectionPolicy(vowels:false,tajweed:false).pronunciation)
    }
    func testBasicModeDropsTajweedBeforeAlertsAndErrorFeedback() {
        var feedback=0
        let voice=RecitationController(requestPermission:{false},notifyError:{feedback+=1},correctionPolicy:.init(vowels:true,tajweed:false))
        let location=RecitationLocation(chapter:1,verse:1,word:1)
        voice.consume(.position(location,stable:true))
        voice.consume(.alert(.init(id:"advanced",location:location,rule:"ghunna",label:"Nasalisation")))
        XCTAssertTrue(voice.alerts.isEmpty);XCTAssertEqual(feedback,0)
        voice.consume(.alert(.init(id:"added",location:location,rule:"added_word",label:"Ajout")))
        XCTAssertEqual(voice.alerts.map(\.id),["added"]);XCTAssertEqual(feedback,1)
        voice.consume(.alert(.init(id:"vowel",location:location,rule:"short_vowel",label:"Voyelle")))
        XCTAssertEqual(voice.alerts.map(\.id),["added","vowel"]);XCTAssertEqual(feedback,2)
        let advanced=RecitationController(requestPermission:{false},notifyError:{feedback+=1},correctionPolicy:.init(vowels:true,tajweed:true))
        advanced.consume(.position(location,stable:true))
        advanced.consume(.alert(.init(id:"enabled",location:location,rule:"ghunna",label:"Nasalisation")))
        XCTAssertEqual(advanced.alerts.map(\.id),["enabled"]);XCTAssertEqual(feedback,3)
    }
}
