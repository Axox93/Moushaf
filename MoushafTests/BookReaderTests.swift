import XCTest
import UIKit
import SQLite3
@testable import Moushaf

@MainActor final class ReadingHistoryTests:XCTestCase {
    func testMadina496Rendering() async throws {
        let defaults=UserDefaults.standard
        let previous=defaults.object(forKey:"madina1405")
        defer {defaults.set(previous,forKey:"madina1405")}
        defaults.set(true,forKey:"madina1405")
        let canvas=MushafCanvas(frame:CGRect(x:0,y:0,width:390,height:650))
        canvas.backgroundColor = .white
        canvas.page=try await CorpusRepository.shared.page(496)
        canvas.vectors=try FontStore.shared.vectors(496)
        let image=UIGraphicsImageRenderer(bounds:canvas.bounds).image {ctx in
            UIColor.white.setFill();ctx.fill(canvas.bounds);canvas.draw(canvas.bounds)
        }
        XCTAssertFalse(canvas.regions.isEmpty)
        let attachment=XCTAttachment(image:image)
        attachment.name="Madina-1405-page496"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
    func testMadinaEditionRoundTrip() async throws {
        let defaults=UserDefaults.standard
        let previous=defaults.object(forKey:"madina1405")
        defer { defaults.set(previous,forKey:"madina1405") }
        for enabled in [false,true,false] {
            defaults.set(enabled,forKey:"madina1405")
            let expected=enabled ? 121 : 120
            let page=try await CorpusRepository.shared.pageForReference(chapter:5,verse:77)
            XCTAssertEqual(page,expected)
            XCTAssertEqual(try QuranNavigation.bundled().pageForReference(chapter:5,verse:77),expected)
            let content=try await CorpusRepository.shared.page(page)
            let canvas=MushafCanvas(frame:CGRect(x:0,y:0,width:390,height:630))
            canvas.page=content
            canvas.vectors=try FontStore.shared.vectors(page)
            _ = UIGraphicsImageRenderer(bounds:canvas.bounds).image { _ in canvas.draw(canvas.bounds) }
            let region=try XCTUnwrap(canvas.regions.first { $0.word.id=="5:77:1" })
            XCTAssertEqual(canvas.hit(CGPoint(x:region.rect.midX,y:region.rect.midY))?.id,"5:77:1")
        }
    }
    func testSessionUpdatesAndTwentyPlacesSurviveRelaunch()throws {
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
        XCTAssertEqual(store.positions.map(\.reference),["51:1","50:36","2:1","1:4"])
        XCTAssertEqual(ReadingHistoryStore(defaults:defaults).positions,store.positions)
        store.record(chapter:50,verse:36,page:520,session:UUID())
        XCTAssertEqual(store.positions.map(\.reference),["50:36","51:1","2:1","1:4"])
        store.record(chapter:0,verse:1,page:0,session:UUID())
        XCTAssertEqual(store.positions.count,4)
        for verse in 1...25 { store.record(chapter:2,verse:verse,page:3,session:UUID()) }
        XCTAssertEqual(store.positions.count,20)
        let removed=try XCTUnwrap(store.positions.first?.id)
        store.remove(removed)
        XCTAssertFalse(ReadingHistoryStore(defaults:defaults).positions.contains {$0.id==removed})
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
    func testExistingUnicodeResumeMigratesWithoutInventedCards()throws {
        let suite="moushaf-migration-test-\(UUID())"
        let defaults=try XCTUnwrap(UserDefaults(suiteName:suite));defer { defaults.removePersistentDomain(forName:suite) }
        defaults.set(true,forKey:"hasRead");defaults.set("",forKey:"lastWord");defaults.set("50:36",forKey:"unicodeLastReference");defaults.set(520,forKey:"lastPage")
        let positions=ReadingHistoryStore(defaults:defaults).positions
        XCTAssertEqual(positions.count,1);XCTAssertEqual(positions.first?.reference,"50:36");XCTAssertEqual(positions.first?.page,520)
    }
}

final class TafsirNavigationTests:XCTestCase {
    func testVerseLookupOverridesBookBeginningAndRejectsUnknownVerse()async throws {
        let url=FileManager.default.temporaryDirectory.appendingPathComponent("tafsir-navigation-\(UUID()).sqlite")
        defer { try? FileManager.default.removeItem(at:url) }
        var db:OpaquePointer?
        XCTAssertEqual(sqlite3_open(url.path,&db),SQLITE_OK)
        let sql="CREATE TABLE tafsir_anchors(book INTEGER,chapter INTEGER,verse INTEGER,firstVerse INTEGER,lastVerse INTEGER,page INTEGER,needle TEXT,evidence TEXT);INSERT INTO tafsir_anchors VALUES(42,50,36,36,40,1700,'section','Contents interval: test fixture');INSERT INTO tafsir_anchors VALUES(20855,50,36,36,36,6500,'heading','Explicit heading: test fixture');"
        XCTAssertEqual(sqlite3_exec(db,sql,nil,nil,nil),SQLITE_OK);sqlite3_close(db)
        let library=OfflineLibrary(url:url)
        let sadi=try await library.tafsirAnchor(book:42,chapter:50,verse:36)
        XCTAssertEqual(sadi?.page,1700)
        XCTAssertEqual(sadi?.lastVerse,40)
        XCTAssertEqual(sadi?.fromContents,true)
        let qurtubi=try await library.tafsirAnchor(book:20855,chapter:50,verse:36)
        XCTAssertEqual(qurtubi?.page,6500)
        let missing=try await library.tafsirAnchor(book:42,chapter:50,verse:35)
        XCTAssertNil(missing,"Missing alignment must never silently open page 1")
    }
}
