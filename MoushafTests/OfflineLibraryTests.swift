import XCTest
import UIKit
@testable import Moushaf

final class OfflineLibraryTests:XCTestCase {
    override func setUpWithError()throws {
        try super.setUpWithError()
        guard Bundle.main.url(forResource:"library",withExtension:"sqlite",subdirectory:"Library") != nil else { throw XCTSkip("Corpus absent du build public de code seul ; ressources assemblées localement.") }
    }
    func testAllChaptersAnd6236VerbatimVerses() async throws {
        let url=try XCTUnwrap(Bundle.main.url(forResource:"quran-uthmani",withExtension:"txt",subdirectory:"Library"))
        let original=try String(contentsOf:url,encoding:.utf8)
        var source:[String:String]=[:]
        for line in original.split(whereSeparator:\.isNewline) where !line.hasPrefix("#") {
            let parts=line.split(separator:"|",maxSplits:2,omittingEmptySubsequences:false)
            guard parts.count==3 else { continue }
            source["\(parts[0]):\(parts[1])"]=String(parts[2])
        }
        XCTAssertEqual(source.count,6236)
        let chapters=try await OfflineLibrary.shared.chapters()
        XCTAssertEqual(chapters.count,114)
        var total=0
        for chapter in chapters {
            let verses=try await OfflineLibrary.shared.verses(chapter:chapter.id)
            XCTAssertEqual(verses.count,chapter.verseCount)
            for verse in verses { XCTAssertEqual(verse.text,source[verse.id]);total+=1 }
        }
        XCTAssertEqual(total,6236)
    }
    func testCanonicalSearchAndPage520Anchor() async throws {
        let results=try await OfflineLibrary.shared.searchVerses("50:36")
        XCTAssertEqual(results.map(\.id),["50:36"])
        let anchor=try await OfflineLibrary.shared.pageAnchor(520)
        XCTAssertEqual(anchor.chapter,50);XCTAssertEqual(anchor.verse,36)
        let last=try await OfflineLibrary.shared.verse(chapter:114,verse:6)
        XCTAssertNotNil(last)
    }
    func testArabicSearchIgnoresDiacriticsWithoutChangingStoredText() async throws {
        let results=try await OfflineLibrary.shared.searchVerses("الحمد")
        XCTAssertTrue(results.contains {$0.id=="1:2"})
        let original=try await OfflineLibrary.shared.verse(chapter:1,verse:2)
        let text=try XCTUnwrap(original).text
        XCTAssertTrue(text.unicodeScalars.contains { $0.properties.generalCategory == .nonspacingMark })
        XCTAssertEqual(results.first { $0.id=="1:2" }?.text,text)
    }
    func testOpeningLayoutPreservesAllSourceCharactersIncludingVariants() async throws {
        let opening=try await OfflineLibrary.shared.verse(chapter:1,verse:1)
        let reference=try XCTUnwrap(opening).text
        var count=0
        for chapter in 1...114 {
            let value=try await OfflineLibrary.shared.verse(chapter:chapter,verse:1)
            let first=try XCTUnwrap(value)
            let prefix=TanzilVerseLayout.basmalahPrefix(firstVerse:first.text,chapter:chapter,reference:reference)
            if chapter==1 || chapter==9 { XCTAssertNil(prefix) }
            else {
                let actual=try XCTUnwrap(prefix)
                XCTAssertEqual(actual+" "+String(first.text.dropFirst(actual.count+1)),first.text)
                count+=1
            }
        }
        XCTAssertEqual(count,112)
    }
    func testTafsirMetadataCountsAndStoredRowsAgree() async throws {
        let books=try await OfflineLibrary.shared.books()
        XCTAssertEqual(Set(books.map(\.id)),Set([42,7798,20855]))
        for book in books {
            let count=try await OfflineLibrary.shared.storedTafsirCount(book:book.id)
            XCTAssertEqual(count,book.downloadedPages)
            XCTAssertLessThanOrEqual(book.frenchPages,book.downloadedPages)
            XCTAssertLessThanOrEqual(book.downloadedPages,book.expectedPages)
        }
    }
    func testFrenchTafsirDecompression() async throws {
        let books=try await OfflineLibrary.shared.books()
        for book in books where book.downloadedPages>0 {
            let first=try await OfflineLibrary.shared.tafsirPage(book:book.id,page:1)
            XCTAssertNotNil(first)
            let text=try XCTUnwrap(first).text
            XCTAssertFalse(text.isEmpty)
            XCTAssertNotNil(text.range(of:"[A-Za-zÀ-ÿ]",options:.regularExpression))
        }
    }
    func testFrenchFullTextSearchReturnsActualPage() async throws {
        let results=try await OfflineLibrary.shared.searchTafsir(book:42,query:"Introduction")
        XCTAssertFalse(results.isEmpty)
        let first=try XCTUnwrap(results.first)
        let page=try await OfflineLibrary.shared.tafsirPage(book:42,page:first.page)
        XCTAssertTrue(page?.text.localizedStandardContains("Introduction") ?? false)
    }
    func testOfflineDatabaseIntegrity() async throws {
        let result=try await OfflineLibrary.shared.integrity()
        XCTAssertEqual(result,"ok")
    }
    func testOriginalAttributionNoticeIsInsideDerivedDatabase() async throws {
        let notices=try await OfflineLibrary.shared.notices()
        let tanzil=try XCTUnwrap(notices.first {$0.id=="Tanzil"})
        XCTAssertTrue(tanzil.text.contains("Copyright"))
        XCTAssertTrue(tanzil.text.contains("Tanzil Project"))
        XCTAssertTrue(tanzil.url.contains("tanzil.net"))
    }
    func testSelectedVerseOpensIndexedPassageInBothBooks()async throws {
        for book in [42,20855] {
            let value=try await OfflineLibrary.shared.tafsirAnchor(book:book,chapter:50,verse:36)
            let anchor=try XCTUnwrap(value)
            XCTAssertGreaterThan(anchor.page,1)
            XCTAssertLessThanOrEqual(anchor.firstVerse,36);XCTAssertGreaterThanOrEqual(anchor.lastVerse,36)
            let page=try await OfflineLibrary.shared.tafsirPage(book:book,page:anchor.page)
            XCTAssertNotNil(page)
            if !anchor.needle.isEmpty { XCTAssertTrue(page?.text.contains(anchor.needle) ?? false) }
        }
    }
    @MainActor func testAmiriQuranIsBundledAndRegistered() throws {
        XCTAssertNotNil(Bundle.main.url(forResource:"AmiriQuran",withExtension:"ttf",subdirectory:"Library"))
        XCTAssertNotNil(UIFont(name:"AmiriQuran-Regular",size:30))
    }
}
