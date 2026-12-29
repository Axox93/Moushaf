import XCTest
@testable import Moushaf

@MainActor final class ChildModeTests:XCTestCase {
    func testLessonAndReview() {
        let start=Calendar.current.startOfDay(for:Date())
        var p=ChildPath()
        for _ in 0..<12 {
            let key=p.key
            p.advance(key:key,count:3,date:start)
            let once=p
            p.advance(key:key,count:3,date:start)
            XCTAssertEqual(p,once)
        }
        XCTAssertTrue(p.learned)
        for day in [1,3,7] {
            let date=Calendar.current.date(byAdding:.day,value:day,to:start)!
            XCTAssertEqual(p.due,date)
            for _ in 0..<3 {p.advance(key:p.key,count:3,date:date)}
        }
        XCTAssertEqual(p.reviews,3)
    }
    func testReopenAndSwitch()throws{
        let name=UUID().uuidString
        let d=try XCTUnwrap(UserDefaults(suiteName:name))
        defer{d.removePersistentDomain(forName:name)}
        let shelf=FamilyShelf(defaults:d)
        var a=ChildProfile()
        let b=ChildProfile()
        a.paths[112]=ChildPath(verse:2,stage:3)
        a.prizes.insert("A");a.prizes.insert("A")
        shelf.save(a);shelf.save(b);shelf.active=a.id
        let other=FamilyShelf(defaults:d)
        XCTAssertEqual(other.active,a.id)
        XCTAssertEqual(other.profiles.first?.paths[112]?.verse,2)
        XCTAssertEqual(other.profiles.first?.prizes.count,1)
        other.active=b.id
        XCTAssertTrue(other.profiles[1].prizes.isEmpty)
        XCTAssertNil(other.profiles[1].paths[112])
    }
}
