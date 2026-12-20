import XCTest
import SQLite3
import zlib
@testable import Moushaf

final class TafsirSectionTests:XCTestCase {
    func testCompleteFrenchBookDoesNotReportTrimmedBoundaryAsMissingPage()async throws {
        let resolved=try await OfflineLibrary.shared.tafsirAnchor(book:42,chapter:1,verse:1)
        let anchor=try XCTUnwrap(resolved)
        let content=try await OfflineLibrary.shared.tafsirSection(book:42,anchor:anchor)
        let section=try XCTUnwrap(content)
        XCTAssertFalse(section.containsMissingPages,"As-Sa’di has French on all pages; trimming the next section must not create a missing-page warning")
        XCTAssertFalse(section.text.isEmpty)
    }
    func testCompleteSectionIncludesContinuationAndStopsBeforeNextHeading()async throws {
        let url=FileManager.default.temporaryDirectory.appendingPathComponent("section-\(UUID()).sqlite")
        defer { try? FileManager.default.removeItem(at:url) }
        var db:OpaquePointer?;XCTAssertEqual(sqlite3_open(url.path,&db),SQLITE_OK)
        let schema="CREATE TABLE books(id INTEGER,expectedPages INTEGER);INSERT INTO books VALUES(42,3);CREATE TABLE tafsir_pages(book INTEGER,page INTEGER,body BLOB,bodySize INTEGER,footnote BLOB,footnoteSize INTEGER);CREATE TABLE tafsir_anchors(book INTEGER,chapter INTEGER,verse INTEGER,firstVerse INTEGER,lastVerse INTEGER,page INTEGER,needle TEXT,evidence TEXT);INSERT INTO tafsir_anchors VALUES(42,1,1,1,2,1,'BEGIN','fixture');INSERT INTO tafsir_anchors VALUES(42,1,2,1,2,1,'BEGIN','fixture');INSERT INTO tafsir_anchors VALUES(42,1,3,3,3,3,'NEXT','fixture');"
        XCTAssertEqual(sqlite3_exec(db,schema,nil,nil,nil),SQLITE_OK)
        for (page,text) in [(1,"Preface\n\nBEGIN\n\nFirst paragraph"),(2,"Continuation paragraph"),(3,"End paragraph\n\nNEXT\n\nOther section")] {
            let source=Data(text.utf8);var size=compressBound(uLong(source.count));var output=Data(count:Int(size))
            let result=output.withUnsafeMutableBytes { destination in source.withUnsafeBytes { input in compress2(destination.bindMemory(to:Bytef.self).baseAddress,&size,input.bindMemory(to:Bytef.self).baseAddress,uLong(source.count),9) } }
            XCTAssertEqual(result,Z_OK);output=output.prefix(Int(size))
            let hex=output.map {String(format:"%02x",$0)}.joined()
            XCTAssertEqual(sqlite3_exec(db,"INSERT INTO tafsir_pages VALUES(42,\(page),X'\(hex)',\(source.count),X'',0)",nil,nil,nil),SQLITE_OK)
        }
        sqlite3_close(db)
        let library=OfflineLibrary(url:url)
        let resolved=try await library.tafsirAnchor(book:42,chapter:1,verse:1)
        let anchor=try XCTUnwrap(resolved)
        let content=try await library.tafsirSection(book:42,anchor:anchor)
        let section=try XCTUnwrap(content)
        XCTAssertTrue(section.text.hasPrefix("BEGIN"))
        XCTAssertTrue(section.text.contains("Continuation paragraph"))
        XCTAssertTrue(section.text.contains("End paragraph"))
        XCTAssertFalse(section.text.contains("Preface"));XCTAssertFalse(section.text.contains("NEXT"))
        XCTAssertFalse(section.containsMissingPages)
    }
}
