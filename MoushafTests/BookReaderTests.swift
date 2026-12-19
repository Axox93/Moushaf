import XCTest
import UIKit
import SQLite3
@testable import Moushaf

@MainActor final class ReadingHistoryTests:XCTestCase {
    func testSessionUpdatesAndThreePlacesSurviveRelaunch()throws {
        let suite="moushaf-history-test-\(UUID())"
        let defaults=try XCTUnwrap(UserDefaults(suiteName:suite))
        defer { defaults.removePersistentDomain(forName:suite) }
        let store=ReadingHistoryStore(defaults:defaults)
        XCTAssertTrue(store.positions.isEmpty)
        let first=UUID()
        store.record(chapter:1,verse:1,page:1,session:first)
        store.record(chapter:1,verse:4,page:1,session:first)
        XCTAssertEqual(store.positions.count,1)
        XCTAssertEqual(store.positions.first?.reference,"1:4")
        store.record(chapter:2,verse:1,page:2,session:UUID())
        store.record(chapter:50,verse:36,page:520,session:UUID())
        store.record(chapter:51,verse:1,page:520,session:UUID())
        XCTAssertEqual(store.positions.map(\.reference),["51:1","50:36","2:1"])
        XCTAssertEqual(ReadingHistoryStore(defaults:defaults).positions,store.positions)
        store.record(chapter:50,verse:36,page:520,session:UUID())
        XCTAssertEqual(store.positions.map(\.reference),["50:36","51:1","2:1"])
        store.record(chapter:0,verse:1,page:0,session:UUID())
        XCTAssertEqual(store.positions.count,3)
    }
    func testBookPageFitsPortraitAndLandscapeWithoutVerticalScrolling() {
        for viewport in [CGSize(width:320,height:480),CGSize(width:390,height:650),CGSize(width:600,height:280)] {
            for opening in [true,false] {
                let size=MushafPageGeometry.fittedSize(viewport:viewport,opening:opening)
                XCTAssertLessThanOrEqual(size.height,viewport.height)
                XCTAssertEqual(size.width,viewport.width)
                XCTAssertGreaterThan(size.height,0)
            }
        }
        XCTAssertLessThan(MushafPageGeometry.fittedSize(viewport:CGSize(width:390,height:800),opening:true).height,MushafPageGeometry.fittedSize(viewport:CGSize(width:390,height:800),opening:false).height)
    }
}

final class TafsirNavigationTests:XCTestCase {
    func testVerseLookupOverridesBookBeginningAndRejectsUnknownVerse()async throws {
        let url=FileManager.default.temporaryDirectory.appendingPathComponent("tafsir-navigation-\(UUID()).sqlite")
        defer { try? FileManager.default.removeItem(at:url) }
        var db:OpaquePointer?
        XCTAssertEqual(sqlite3_open(url.path,&db),SQLITE_OK)
        let sql="CREATE TABLE tafsir_anchors(book INTEGER,chapter INTEGER,verse INTEGER,firstVerse INTEGER,lastVerse INTEGER,page INTEGER,needle TEXT);INSERT INTO tafsir_anchors VALUES(42,50,36,36,40,1700,'section');INSERT INTO tafsir_anchors VALUES(20855,50,36,36,36,6500,'heading');"
        XCTAssertEqual(sqlite3_exec(db,sql,nil,nil,nil),SQLITE_OK);sqlite3_close(db)
        let library=OfflineLibrary(url:url)
        let sadi=try await library.tafsirAnchor(book:42,chapter:50,verse:36)
        XCTAssertEqual(sadi?.page,1700)
        XCTAssertEqual(sadi?.lastVerse,40)
        let qurtubi=try await library.tafsirAnchor(book:20855,chapter:50,verse:36)
        XCTAssertEqual(qurtubi?.page,6500)
        let missing=try await library.tafsirAnchor(book:42,chapter:50,verse:35)
        XCTAssertNil(missing,"Missing alignment must never silently open page 1")
    }
}
