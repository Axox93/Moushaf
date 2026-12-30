import XCTest
import UIKit
import AVFoundation
@testable import Moushaf

@MainActor final class ChildModeTests:XCTestCase {
    func testGardenRouteAndIsolation()throws{
        var a=ChildProfile()
        let b=ChildProfile()
        XCTAssertEqual(GardenProgress.route.count,114)
        XCTAssertEqual(GardenProgress.route.last,2)
        XCTAssertEqual(Set(GardenProgress.route),Set(1...114))
        XCTAssertEqual(GardenProgress.route.prefix(5).map{$0},[1,114,113,112,111])
        XCTAssertFalse(a.journey.open(114))
        XCTAssertFalse(a.journey.record(114,1,total:1))
        for v in [1,2,4,5,6,7] {XCTAssertFalse(a.journey.record(1,v,total:7))}
        XCTAssertEqual(a.journey.start(1),3)
        a.journey.muted.insert(0);a.journey.resume=true;a.journey.verse=3
        var restored=try JSONDecoder().decode(ChildProfile.self,from:JSONEncoder().encode(a))
        XCTAssertEqual(restored.journey.start(1),3)
        XCTAssertTrue(restored.journey.record(1,3,total:7))
        XCTAssertFalse(restored.journey.record(1,3,total:7))
        XCTAssertEqual(restored.journey.next,114)
        XCTAssertFalse(restored.journey.open(113))
        XCTAssertEqual(b.journey.next,1)
        XCTAssertTrue(b.journey.muted.isEmpty)
        XCTAssertEqual(restored.journey.complete.count,1)
    }
    func testGardenPlan(){
        var p=GardenProgress()
        p.cumulative=true;p.portion=3
        let plan=p.plan(from:1,total:7)
        XCTAssertEqual(plan.map(\.verse),[1,1,1,2,2,2,1,2,3,3,3,1,2,3])
        XCTAssertEqual(plan.filter(\.credit).map(\.verse),[1,2,3])
    }
    func testGardenOfflineResourcesAndAudioDecoder()throws{
        XCTAssertEqual(GardenAudio.times.count,6236)
        for c in [1,114,113,112,111] {
            let count=try XCTUnwrap(ChildProfile.catalog.first{$0.id==c}?.verseCount)
            for v in 1...count {
                let name=String(format:"Garden%03d%03d",c,v)
                let file=try XCTUnwrap(Bundle.main.url(forResource:name,withExtension:"m4a",subdirectory:"Library"))
                let audio=try AVAudioPlayer(contentsOf:file)
                let cues=try XCTUnwrap(GardenAudio.times["\(c):\(v)"])
                XCTAssertTrue(cues.contains{$0[0]<0})
                XCTAssertTrue(cues.allSatisfy{Double($0[2])<=audio.duration*1000+120})
            }
        }
        let file=try XCTUnwrap(Bundle.main.url(forResource:"GardenSample",withExtension:"opus",subdirectory:"Library"))
        let out=URL.temporaryDirectory.appendingPathComponent(UUID().uuidString+".m4a")
        defer{try? FileManager.default.removeItem(at:out)}
        try GardenAudio.decode(Data(contentsOf:file),to:out)
        let player=try AVAudioPlayer(contentsOf:out)
        XCTAssertEqual(player.duration,8.337,accuracy:0.15)
    }
    func testPage486AndManualSync(){
        var gate=PageVoiceGate(ids:(1...12).map{"42:29:\($0)"})
        for i in [3,5,6]{XCTAssertFalse(gate.accept("42:\(i):1",start:nil))}
        XCTAssertFalse(gate.accept("42:29:5",start:nil))
        XCTAssertFalse(gate.accept("42:29:6",start:nil))
        XCTAssertTrue(gate.accept("42:29:7",start:nil))
        for i in [3,5,6]{XCTAssertFalse(gate.allows("42:\(i):1"))}
        gate.uncertain()
        XCTAssertFalse(gate.allows("42:29:7"))
        gate.pin("42:29:2")
        XCTAssertFalse(gate.accept("42:29:3",start:nil))
        XCTAssertTrue(gate.accept("42:29:4",start:nil))
    }
    func testForecastExcludesWeekends()throws{
        let cal=Calendar(identifier:.gregorian)
        let fri=try XCTUnwrap(cal.date(from:DateComponents(year:2027,month:1,day:1)))
        let clock=LearningClock(now:{fri},calendar:cal)
        var c=LearningConfiguration()
        c.setRhythm("Intensif",unit:"Pages");c.weekdays=[2,3,4,5,6];c.quantity=2
        let words=(1...4).map{LearningWord(id:"\($0)",page:$0,line:1,chapter:1,verse:$0,position:1)}
        let e=try XCTUnwrap(GoalFinish.calculate(config:c,candidates:words,known:["1"],clock:clock,skipToday:false))
        XCTAssertEqual(e.percent,25);XCTAssertEqual(e.sessions,2);XCTAssertEqual(e.date,clock.adding(3,to:fri))
    }
    func testPageDismissPreservesConfirmedAndExplicit()throws{
        let file=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer {try? FileManager.default.removeItem(at:file)}
        let store=LearningProgramStore(url:file)
        var a=store.archive
        let profile=a.profileID
        a.doubts=["plain","confirmed","later"].map{id in
            VoiceDoubt(profile:profile,alert:.init(id:id,location:.init(chapter:42,verse:29,word:1),rule:"wrong_word",label:id),take:"test",annotation:id=="confirmed" ? UUID():nil)
        }
        try store.commit(a)
        try store.closePageDoubts(["plain","confirmed"])
        XCTAssertEqual(store.archive.doubts?.map(\.id),["confirmed","later"])
        XCTAssertTrue(store.archive.results.isEmpty)
    }
    func testAnnotationDragEitherDirection(){
        let ids=["a","b","c","d","e"]
        let added=AnnotationSelection.drag(ids,from:4,to:2,base:["a"])
        XCTAssertEqual(added,Set(["a","c","d","e"]))
        XCTAssertEqual(AnnotationSelection.drag(ids,from:2,to:3,base:added),Set(["a","e"]))
    }
    func testWakeRestoresAfterLastReader(){
        let a=UUID(),b=UUID(),wake=ReadingWake.shared
        let prior=UIApplication.shared.isIdleTimerDisabled
        wake.update(a,true);wake.update(b,true);wake.update(a,false)
        XCTAssertTrue(UIApplication.shared.isIdleTimerDisabled)
        wake.update(b,false)
        XCTAssertEqual(UIApplication.shared.isIdleTimerDisabled,prior)
    }
    func testExcerptBothEditions()throws{
        let defaults=UserDefaults.standard
        let old=defaults.object(forKey:"madina1405")
        defer{defaults.set(old,forKey:"madina1405")}
        for edition in [true,false]{
            defaults.set(edition,forKey:"madina1405")
            let first=VerseCorpus.words("114:1")
            XCTAssertEqual(first.map(\.id),["114:1:1","114:1:2","114:1:3","114:1:4"])
            XCTAssertEqual(VerseCorpus.words("114:2").count,2)
            XCTAssertTrue(VerseCorpus.words("114:7").isEmpty)
            let long=VerseCorpus.words("2:282")
            XCTAssertGreaterThan(long.count,100)
            for w in first+long {
                let image=try XCTUnwrap(MushafCanvas.excerpt(w,size:edition ? 36:24,dark:false,sepia:false,mono:false))
                XCTAssertGreaterThan(image.size.width,2)
            }
        }
    }
    func testLearningGatesAndWater(){
        var child=ChildProfile()
        XCTAssertEqual(child.gamesAvailable(),[4,5])
        child.readingLevel=1;child.paths[112]=ChildPath(verse:4)
        XCTAssertFalse(child.gamesAvailable().contains(2))
        XCTAssertTrue(child.gamesAvailable().contains(3))
        child.paths[113]=ChildPath(verse:2)
        XCTAssertTrue(child.gamesAvailable().contains(2))
        child.drops=1;child.water(112);child.water(112)
        XCTAssertEqual(child.watering?[112],1)
    }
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
        let before=p
        p.advance(key:p.key,count:3,date:start)
        XCTAssertEqual(p,before)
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
