import XCTest
@testable import Moushaf

@MainActor final class ImportedTafsirTests:XCTestCase {
    private func edition(_ entries:[ImportedTafsir.Entry])->ImportedTafsir {.init(title:"Fixture utilisateur",author:"Ibn Kathîr",language:"fr",source:"Fichier de test, aucun texte religieux",verses:entries)}
    func testGroupedVersesOpenAtTheSelectedReference()throws {
        let url=FileManager.default.temporaryDirectory.appendingPathComponent("tafsir-\(UUID()).json")
        defer {try? FileManager.default.removeItem(at:url)}
        let store=ImportedTafsirStore(url:url)
        let data=try JSONEncoder().encode(edition([.init(surah:1,ayah:1,toAyah:3,text:"Passage de test A"),.init(surah:1,ayah:4,text:"Passage de test B")]))
        try store.install(data)
        XCTAssertEqual(store.entry("1:3")?.text,"Passage de test A");XCTAssertEqual(store.entry("1:4")?.text,"Passage de test B")
        XCTAssertNil(store.entry("1:5"),"A missing commentary must not fall back to another verse")
        XCTAssertEqual(ImportedTafsirStore(url:url).entry("1:4")?.text,"Passage de test B")
        XCTAssertEqual(try store.snapshot(),data)
        XCTAssertFalse(try store.restoreIfAbsent(data))
    }
    func testInvalidImportsPreserveThePreviousEditionAndRejectEmptyTemplate()throws {
        let url=FileManager.default.temporaryDirectory.appendingPathComponent("tafsir-\(UUID()).json")
        defer {try? FileManager.default.removeItem(at:url)}
        let store=ImportedTafsirStore(url:url),valid=try JSONEncoder().encode(edition([.init(surah:1,ayah:1,text:"Texte de test")]))
        try store.install(valid)
        let invalid:[[ImportedTafsir.Entry]]=[[.init(surah:1,ayah:8,text:"Invalide")],[.init(surah:1,ayah:1,text:"")],[.init(surah:1,ayah:1,toAyah:3,text:"A"),.init(surah:1,ayah:2,text:"B")]]
        for entries in invalid {
            XCTAssertThrowsError(try store.install(JSONEncoder().encode(edition(entries))))
            XCTAssertEqual(try store.snapshot(),valid)
        }
        XCTAssertTrue(PersonalPreferenceKeys.contains(MadinaInkRenderer.preferenceKey))
        let before=PersonalArchive(annotations:[],bookmarks:[],collections:[],days:[])
        let decoded=try JSONDecoder().decode(PersonalArchive.self,from:JSONEncoder().encode(before))
        XCTAssertNil(decoded.importedTafsir)
    }
}
