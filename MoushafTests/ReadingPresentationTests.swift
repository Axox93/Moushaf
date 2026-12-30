import XCTest
import UIKit
@testable import Moushaf

@MainActor final class ReadingPresentationTests:XCTestCase {
    func testReaderMasksOnlySelectedWords() {
        let ids=(1...10).map { "2:1:\($0)" }
        XCTAssertEqual(ReaderMaskMode.all.targets(ids,percent:50,errors:[]),Set(ids))
        XCTAssertEqual(ReaderMaskMode.errors.targets(ids,percent:50,errors:[ids[0],"1:1:1"]),[ids[0]])
        XCTAssertTrue(ReaderMaskMode.progressive.targets([],percent:50,errors:[]).isEmpty)
        for n in 1...9 {
            let masked=ReaderMaskMode.progressive.targets(ids,percent:10*n,errors:[])
            XCTAssertEqual(masked.count,n)
            XCTAssertTrue(masked.isSubset(of:Set(ids)))
        }
    }
    func testInkEdgesRetainDotsAndHueWithoutFadingSolidInteriors() {
        var pixels=[UInt8](repeating:0,count:5*5*4)
        for y in 1...3 {for x in 1...3 {let i=(y*5+x)*4;pixels[i]=255;pixels[i+1]=128;pixels[i+3]=255}}
        let adjusted=MadinaInkRenderer.refineRGBA(pixels,width:5,height:5)
        let center=(2*5+2)*4,edge=(1*5+1)*4
        XCTAssertEqual(Array(adjusted[center..<center+4]),Array(pixels[center..<center+4]))
        XCTAssertLessThan(adjusted[edge+3],255);XCTAssertEqual(adjusted[edge],adjusted[edge+3])
        XCTAssertEqual(Double(adjusted[edge+1])/Double(adjusted[edge+3]),128.0/255,accuracy:0.01)
        let dot=MadinaInkRenderer.refineRGBA([0,0,0,255],width:1,height:1)
        XCTAssertGreaterThan(dot[3],170,"A tiny point must not disappear")
    }
    func testOriginalAndRefinedMadinaHaveIdenticalWordRegions()async throws {
        let defaults=UserDefaults.standard,previous=defaults.object(forKey:"madina1405")
        defer {defaults.set(previous,forKey:"madina1405")};defaults.set(true,forKey:"madina1405")
        let canvas=MushafCanvas(frame:CGRect(x:0,y:0,width:390,height:650))
        canvas.page=try await CorpusRepository.shared.page(282);canvas.vectors=try FontStore.shared.vectors(282)
        func render(_ refined:Bool)->UIImage {
            canvas.lightInk=refined
            return UIGraphicsImageRenderer(bounds:canvas.bounds).image {context in UIColor.white.setFill();context.fill(canvas.bounds);canvas.draw(canvas.bounds)}
        }
        let original=render(false),regions=canvas.regions.map {($0.word.id,$0.rect)}
        let refined=render(true)
        XCTAssertEqual(canvas.regions.map(\.word.id),regions.map(\.0))
        // Floating-point evaluation on Intel differed by 2.85e-14 pt.
        // Check every component at a tolerance well below a physical pixel.
        for (region,original) in zip(canvas.regions,regions) {
            let a=region.rect,b=original.1
            XCTAssertEqual(a.origin.x,b.origin.x,accuracy:1e-9)
            XCTAssertEqual(a.origin.y,b.origin.y,accuracy:1e-9)
            XCTAssertEqual(a.width,b.width,accuracy:1e-9)
            XCTAssertEqual(a.height,b.height,accuracy:1e-9)
        }
        XCTAssertNotEqual(original.pngData(),refined.pngData())
        for (name,image) in [("Page282-original",original),("Page282-affinee",refined)] {let attachment=XCTAttachment(image:image);attachment.name=name;attachment.lifetime = .keepAlways;add(attachment)}
    }
    func testDateLabelsUseTodayAndAnExplicitFrenchDateAcrossYears()throws {
        var cal=Calendar(identifier:.gregorian);cal.timeZone=TimeZone(secondsFromGMT:0)!
        let now=try XCTUnwrap(ISO8601DateFormatter().date(from:"2026-12-27T12:00:00Z"))
        XCTAssertEqual(StudyDateLabel.action("À réviser",date:now,now:now,calendar:cal),"À réviser aujourd’hui")
        let next=cal.date(byAdding:.day,value:2,to:now)!
        let label=StudyDateLabel.action("À apprendre",date:next,now:now,calendar:cal)
        XCTAssertTrue(label.contains("29"));XCTAssertTrue(label.contains("déc"));XCTAssertFalse(label.contains("2026"))
        let january=cal.date(byAdding:.day,value:7,to:now)!
        XCTAssertTrue(StudyDateLabel.date(january,now:now,calendar:cal).contains("2027"))
        XCTAssertEqual(ReaderStudyStatus(reviewedToday:true).label(reviewContext:true,now:now,calendar:cal),"Révisée aujourd’hui")
    }
    func testHeaderUsesPacedPlanAndChangesImmediatelyAfterValidation()async throws {
        var now=Date(timeIntervalSince1970:1_798_000_000)
        let url=FileManager.default.temporaryDirectory.appendingPathComponent("header-\(UUID()).json")
        defer {try? FileManager.default.removeItem(at:url)}
        let store=LearningProgramStore(url:url,clock:.init(now:{now}));await store.prepare()
        var config=LearningConfiguration();config.quantityMode="Pages";config.quantity=1;config.endPage=3
        store.configure(config);store.ensureCurrentDayPlan()
        let ids=Set(store.words.filter {$0.page==2}.map(\.id))
        let first=store.readerStatus(wordIDs:ids)
        XCTAssertEqual(first.nextLearning,store.clock.adding(1,to:now))
        let history=try store.exportData();_ = store.readerStatus(wordIDs:ids);XCTAssertEqual(try JSONDecoder().decode(LearningArchive.self,from:history).results.count,store.archive.results.count)
        try store.validatePlanning(wordIDs:ids,block:.sabaq,assessment:.good)
        XCTAssertTrue(store.readerStatus(wordIDs:ids).learned)
        try store.validatePlanning(wordIDs:ids,block:.manzil,assessment:.good)
        XCTAssertTrue(store.readerStatus(wordIDs:ids).reviewedToday)
        now=store.clock.adding(1,to:now)
        XCTAssertFalse(store.readerStatus(wordIDs:ids).reviewedToday)
        XCTAssertNotNil(store.readerStatus(wordIDs:ids).last)
    }
    func testReducedWindowPreservesLearningAndEndsAutomatically()async throws {
        let now=Date()
        let url=URL.temporaryDirectory.appendingPathComponent(UUID().uuidString+".json")
        let store=LearningProgramStore(url:url,clock:.init(now:{now}))
        defer{UserDefaults.standard.removeObject(forKey:store.reducedKey);try? FileManager.default.removeItem(at:url)}
        await store.prepare()
        var config=LearningConfiguration();config.reviewPagesPerDay=12
        store.configure(config);store.ensureCurrentDayPlan()
        let original=store.currentDayPlan?.learning
        let date=store.clock.day(now)
        UserDefaults.standard.set(["start":date,"end":date,"cap":3] as [String:Any],forKey:store.reducedKey)
        store.ensureCurrentDayPlan(refreshReview:true)
        XCTAssertEqual(store.reviewLimit(on:date),3)
        XCTAssertEqual(store.reviewLimit(on:store.clock.adding(1,to:date)),12)
        XCTAssertEqual(store.currentDayPlan?.learning,original)
    }
}
