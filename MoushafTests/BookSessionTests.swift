import XCTest
import SwiftUI
import UIKit
@testable import Moushaf

@MainActor final class BookSessionTests:XCTestCase {
    func testQULPhraseLookup()throws {
        let index=QULPhrases.load()
        XCTAssertEqual(index.count,814)
        XCTAssertEqual(Set(index.related("2:190")),Set(["5:87","7:55"]))
        XCTAssertFalse(index.related("34:1").isEmpty)
        XCTAssertFalse(SimilarIndex.tokens("34:1").isEmpty)
        XCTAssertTrue(index.related("5:87").contains("2:190"))
        XCTAssertFalse(index.related("2:190").contains("2:190"))
        XCTAssertThrowsError(try QULPhrases(data:Data("{}".utf8)))
    }
    func testArabicBookOrderAndBoundaries() {
        XCTAssertEqual(MushafBookOrder.before(520),521);XCTAssertEqual(MushafBookOrder.after(520),519)
        XCTAssertNil(MushafBookOrder.before(604));XCTAssertNil(MushafBookOrder.after(1))
        XCTAssertEqual(MushafBookOrder.direction(from:520,to:521),.reverse)
        XCTAssertEqual(MushafBookOrder.direction(from:520,to:519),.forward)
    }
    func testPreparedPageCacheContainsRealNeighborsAndStaysBounded()async throws {
        let reader=ReaderModel();await reader.load(520)
        XCTAssertEqual(Set(reader.bookPages.keys),[518,519,520,521,522]);XCTAssertEqual(reader.page?.id,520)
        XCTAssertTrue(try XCTUnwrap(reader.bookPages[520]).page.words.contains {$0.id=="50:36:1"})
        reader.adoptPreparedPage(521);XCTAssertEqual(reader.page?.id,521)
        await reader.load(521);XCTAssertEqual(Set(reader.bookPages.keys),[519,520,521,522,523])
        await reader.load(604);XCTAssertEqual(Set(reader.bookPages.keys),[602,603,604])
    }
    func testNativeControllerUsesRealPageCurlAndArabicDataSource()async throws {
        try await checkController(curl:true)
    }
    func testNativeControllerUsesSlideAndArabicDataSource()async throws {
        try await checkController(curl:false)
    }
    private func checkController(curl:Bool)async throws {
        let defaults=UserDefaults.standard
        let saved=defaults.object(forKey:"bookCurl")
        defer {defaults.set(saved,forKey:"bookCurl")}
        defaults.set(curl,forKey:"bookCurl")
        let reader=ReaderModel();await reader.load(520)
        let page=try XCTUnwrap(reader.page)
        var steps:[Int]=[]
        let view=MushafBookView(page:page,requestedPage:520,pages:reader.bookPages,bismillah:reader.bismillah,bismillahVectors:reader.bismillahVectors,headings:[:],selectedID:nil,annotations:[:],monochrome:false,mode:.vector,onWord:{_,_ in},onBlank:{},onPage:{steps.append($0)})
        let host=UIHostingController(rootView:view)
        let window=UIWindow(frame:CGRect(x:0,y:0,width:390,height:844));window.rootViewController=host;window.makeKeyAndVisible()
        defer {window.isHidden=true;withExtendedLifetime(host) {}}
        host.view.setNeedsLayout();host.view.layoutIfNeeded()
        try await Task.sleep(for:.milliseconds(200))
        let book=try XCTUnwrap(findBook(host))
        let coordinator=try XCTUnwrap(book.dataSource as? MushafBookView.Coordinator)
        XCTAssertEqual(book.transitionStyle,curl ? .pageCurl:.scroll);XCTAssertFalse(book.isDoubleSided)
        let visible=try XCTUnwrap(book.viewControllers?.first as? MushafBookView.Leaf)
        XCTAssertEqual(visible.number,520)
        let next=try XCTUnwrap(coordinator.pageViewController(book,viewControllerBefore:visible) as? MushafBookView.Leaf)
        XCTAssertEqual(next.number,521)
        XCTAssertEqual((coordinator.pageViewController(book,viewControllerAfter:visible) as? MushafBookView.Leaf)?.number,519)
        coordinator.pageViewController(book,didFinishAnimating:true,previousViewControllers:[visible],transitionCompleted:false)
        XCTAssertTrue(steps.isEmpty,"A cancelled curl must not change the reading position")
        book.setViewControllers([next],direction:.reverse,animated:false)
        coordinator.pageViewController(book,didFinishAnimating:true,previousViewControllers:[visible],transitionCompleted:true)
        XCTAssertEqual(steps,[1])
    }
    func testStudyScopeKeepsWordBoundariesAndScheduledChapterOrder() {
        let words=[word("114:2:2",chapter:114,verse:2,position:2),word("114:3:3",chapter:114,verse:3,position:3),word("113:1:1",chapter:113,verse:1,position:1)]
        let target=StudySessionDestination(words:words,block:.manzil)
        XCTAssertEqual(target.chapters,[114,113]);XCTAssertEqual(target.nextChapter(after:114),113);XCTAssertNil(target.nextChapter(after:113))
        XCTAssertEqual(target.passage(chapter:114),RecitationPassage(chapter:114,firstVerse:2,lastVerse:3,firstWord:2,lastWord:3))
        XCTAssertEqual(target.wordIDs,Set(words.map(\.id)))
    }
    func testVoiceDoesNotRecordOrSignalContextOutsideScheduledWords() {
        let voice=RecitationController(requestPermission:{false},notifyError:{})
        voice.allowedWordIDs=["1:1:1"]
        voice.consume(.position(.init(chapter:1,verse:1,word:1),stable:true))
        voice.consume(.position(.init(chapter:1,verse:2,word:1),stable:true))
        voice.consume(.alert(.init(id:"outside",location:.init(chapter:1,verse:2,word:1),rule:"omitted_word",label:"Oubli")))
        XCTAssertEqual(voice.verifiedWordIDs,["1:1:1"]);XCTAssertTrue(voice.alerts.isEmpty)
    }
    func testSessionValidationDoesNotGrantOtherWordsVisibleOnThePage()async throws {
        let url=FileManager.default.temporaryDirectory.appendingPathComponent("book-session-\(UUID()).json")
        defer {try? FileManager.default.removeItem(at:url)}
        let store=LearningProgramStore(url:url);await store.prepare()
        let words=store.words.filter {$0.chapter==45 && $0.verse<=4}
        let target=StudySessionDestination(words:words,block:.sabaq)
        try store.validateManual(wordIDs:target.wordIDs,block:target.block,assessment:.fluent,id:target.id)
        try store.validateManual(wordIDs:target.wordIDs,block:target.block,assessment:.fluent,id:target.id)
        XCTAssertEqual(store.archive.results.filter {$0.manualValidation==true}.count,1)
        XCTAssertEqual(store.learned,target.wordIDs)
        XCTAssertFalse(store.learned.contains("44:59:1"));XCTAssertFalse(store.learned.contains("45:5:1"))
    }
    private func word(_ id:String,chapter:Int,verse:Int,position:Int)->LearningWord {.init(id:id,page:604,line:1,chapter:chapter,verse:verse,position:position)}
    private func findBook(_ controller:UIViewController)->UIPageViewController? {
        if let book=controller as? UIPageViewController {return book}
        for child in controller.children {if let book=findBook(child) {return book}}
        return nil
    }
}
