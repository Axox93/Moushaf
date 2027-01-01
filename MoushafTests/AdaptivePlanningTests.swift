import XCTest
import SwiftUI
import UIKit
@testable import Moushaf

@MainActor final class AdaptivePlanningTests:XCTestCase {
    func testEditLuqmanPreservesHistory()async throws {
        let file=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer {try? FileManager.default.removeItem(at:file)}
        let store=LearningProgramStore(url:file)
        await store.prepare()
        let luqman=Set((1...34).map{"31:\($0)"})
        let sajdah=Set((1...30).map{"32:\($0)"})
        let both=luqman.union(sajdah)
        let config=LearningConfiguration()
        try store.applyProgramme(config,original:[],selection:both)
        XCTAssertEqual(store.acquiredVerseCount,64)
        let history=store.archive.results.count
        try store.applyProgramme(config,original:both,selection:sajdah)
        let reopened=LearningProgramStore(url:file)
        await reopened.prepare()
        XCTAssertEqual(reopened.acquiredVerseCount,30)
        XCTAssertEqual(reopened.archive.results.count,history)
        XCTAssertFalse(reopened.learned.contains("31:1:1"))
        XCTAssertTrue(reopened.learned.contains("32:30:1"))
        try reopened.applyProgramme(config,original:sajdah,selection:both)
        try reopened.applyProgramme(config,original:both,selection:both.subtracting(["31:2"]))
        XCTAssertEqual(reopened.acquiredVerseCount,63)
        XCTAssertFalse(StudyWordIndex(reopened.archive).known.contains("31:2:1"))
        XCTAssertFalse(ReviewRotation(reopened.archive,clock:reopened.clock).learned.keys.contains("31:2:1"))
    }
    func testAnbyaRecoveryOnlyReleasesFinishedPage()async throws {
        let file=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer {try? FileManager.default.removeItem(at:file)}
        let origin=Date()
        var now=origin
        let clock=LearningClock(now:{now})
        let store=LearningProgramStore(url:file,clock:clock)
        await store.prepare()
        var config=LearningConfiguration()
        config.weekdays=Array(1...7)
        config.reviewCycleDays=7
        config.reviewPagesPerDay=20
        store.configure(config)
        var plan=RecoveryPlan()
        plan.scope = .surahs;plan.from=21;plan.to=21
        plan.ids=plan.selection(store.words).map(\.id)
        store.declareAcquired(wordIDs:Set(plan.ids))
        store.ensureCurrentDayPlan()
        XCTAssertFalse(store.currentDayPlan?.acquired.isEmpty ?? true)
        try store.saveRecovery(plan)
        let reload=LearningProgramStore(url:file,clock:clock)
        await reload.prepare()
        XCTAssertTrue(reload.currentDayPlan?.acquired.isEmpty ?? false)
        for day in RecoveryPlan.steps {
            now=clock.adding(day,to:origin)
            let current=try XCTUnwrap(reload.archive.recoveryPlan)
            let tasks=current.schedule(reload.words,clock:clock)
            let item=try XCTUnwrap((tasks.reviews+tasks.portions).first{$0.pages==[322]})
            try reload.validateRecovery(item)
        }
        now=clock.adding(15,to:origin)
        reload.ensureCurrentDayPlan()
        let ids=Set(reload.currentDayPlan?.acquired ?? [])
        XCTAssertEqual(Set(reload.words.filter{ids.contains($0.id)}.map(\.page)),[322])
    }
    func testContiguousReviewAfterScatteredHistory(){
        let clock=LearningClock(),day=clock.day(Date())
        let items=(517...545).map{LearningWord(id:String($0),page:$0,line:1,chapter:50,verse:1,position:1)}
        var rotation=ReviewRotation(LearningArchive(),clock:clock)
        rotation.start=day
        for item in items {rotation.learned[item.id]=clock.adding(-1,to:day)}
        for p in 520...541 {rotation.reviewed[String(p)]=day}
        XCTAssertEqual(rotation.day(clock.adding(1,to:day),words:items,limit:16).main.map(\.page),Array(517...532))
        for p in 517...532 {rotation.reviewed[String(p)]=clock.adding(1,to:day)}
        XCTAssertEqual(rotation.day(clock.adding(2,to:day),words:items,limit:16).main.first?.page,533)
    }
    func testRecoveryScheduleAndPersistence()throws{
        let now=Date(),clock=LearningClock(now:{now})
        let items=(1...4).map{LearningWord(id:String($0),page:$0,line:1,chapter:1,verse:$0,position:1)}
        var plan=RecoveryPlan()
        plan.to=4
        plan.ids=plan.selection(items).map(\.id)
        plan.history["1"]=[clock.day(now)]
        XCTAssertEqual(plan.schedule(items,clock:clock).portions.map(\.id),["2-2"])
        let later=LearningClock(now:{clock.adding(3,to:now)})
        let copy=try JSONDecoder().decode(RecoveryPlan.self,from:JSONEncoder().encode(plan))
        let rows=copy.schedule(items,clock:later)
        XCTAssertEqual(rows.portions.map(\.id),["2-2","3-3"])
        XCTAssertEqual(rows.reviews.map(\.id),["1-1"])
    }
    func testSkippedFussilatVerse()async throws{
        let page=try await CorpusRepository.shared.page(481)
        let words=page.words.filter{!$0.isMarker}
        let voice=RecitationController(notifyError:{})
        voice.pageGate=PageVoiceGate(ids:words.map(\.id))
        voice.allowedWordIDs=Set(words.map(\.id))
        for word in words where word.chapter==41 && [39,41].contains(word.verse) {
            voice.consume(.position(.init(chapter:41,verse:word.verse,word:word.position),stable:true))
        }
        XCTAssertEqual(voice.alerts.map(\.location.reference),["41:40"])
    }
    func testInkMatchesPaper(){
        for name in ["Blanc","Crème","Papier","Sépia"] {XCTAssertFalse(ReaderView.darkPaper(name))}
        for name in ["Nuit","OLED"] {XCTAssertTrue(ReaderView.darkPaper(name))}
    }
    func testRecoveryFullSchedule()async throws{
        let file=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer {try? FileManager.default.removeItem(at:file)}
        var now=Date(timeIntervalSince1970:1_798_000_000)
        let origin=now
        let clock=LearningClock(now:{now})
        let store=LearningProgramStore(url:file,clock:clock)
        await store.prepare()
        var plan=RecoveryPlan()
        plan.scope = .juz
        let first=plan.selection(store.words)
        XCTAssertEqual(first.first?.chapter,1)
        XCTAssertEqual(first.last?.verse,141)
        plan.scope = .verses;plan.endVerse=3
        plan.ids=plan.selection(store.words).map(\.id)
        try store.saveRecovery(plan)
        for day in 0...14 {
            now=clock.adding(day,to:origin)
            let current=try XCTUnwrap(store.archive.recoveryPlan)
            let due=current.schedule(store.words,clock:clock)
            XCTAssertEqual(due.portions.count+due.reviews.count,RecoveryPlan.steps.contains(day) ? 1:0)
            for item in due.portions+due.reviews {try store.validateRecovery(item)}
        }
        let reload=LearningProgramStore(url:file,clock:clock)
        await reload.prepare()
        XCTAssertEqual(reload.archive.recoveryPlan?.restored.count,plan.ids.count)
        XCTAssertTrue(Set(plan.ids).isSubset(of:reload.learned))
    }
    func testSeparateRotationAndMilestones(){
        let clock=LearningClock(),day=clock.day(Date())
        let input=[601,575,574,576,572,573,500].map{p in LearningWord(id:"\(p)",page:p,line:1,chapter:1,verse:p,position:1)}
        let sorted=ReviewRotation.ordered(input)
        var rotation=ReviewRotation(LearningArchive(),clock:clock)
        rotation.start=day
        for w in input {rotation.learned[w.id]=clock.adding(w.page==500 ? 0:-1,to:day)}
        let today=rotation.day(day,words:sorted,limit:4)
        XCTAssertEqual(today.main.map(\.page),[572,573,574,575])
        XCTAssertTrue(today.recent.isEmpty)
        for w in today.main {rotation.reviewed[w.id]=day}
        var reminders=[Int]()
        for n in 1...15 {
            let when=clock.adding(n,to:day)
            let due=rotation.day(when,words:sorted,limit:4)
            XCTAssertEqual(due.main.map(\.page),[576,601])
            if !due.recent.isEmpty {
                XCTAssertEqual(due.recent.map(\.page),[500])
                reminders.append(n)
                rotation.reviewed["500"]=when
            }
        }
        XCTAssertEqual(reminders,[1,3,7,14])
        for id in ["576","601"] {rotation.reviewed[id]=clock.adding(15,to:day)}
        let next=rotation.day(clock.adding(16,to:day),words:sorted,limit:4)
        XCTAssertEqual(next.main.map(\.page),[500,572,573,574])
        XCTAssertTrue(next.recent.isEmpty)
    }
    func testSkippedRecentDatesCollapse(){
        let clock=LearningClock(),day=clock.day(Date())
        let item=LearningWord(id:"a",page:5,line:1,chapter:2,verse:1,position:1)
        var r=ReviewRotation(LearningArchive(),clock:clock)
        r.start=day;r.learned[item.id]=day
        let date=clock.adding(4,to:day)
        XCTAssertEqual(r.day(date,words:[item],limit:1).recent.count,1)
        r.reviewed[item.id]=date
        XCTAssertTrue(r.day(clock.adding(5,to:day),words:[item],limit:1).recent.isEmpty)
    }
    func testNearestPagesStayTogetherByDeadline(){
        let words=[1,496,500,501,502,587].map{p in LearningWord(id:"\(p)",page:p,line:1,chapter:1,verse:p,position:1)}
        let sorted=ReviewPacing.grouped(words,deadlines:[501:.distantPast,1:Date()])
        XCTAssertEqual(sorted.map(\.page),[500,501,502,1,496,587])
    }
    func testReviewAndReverseLearningOrder()throws {
        let words=[1,496,500,502,502].enumerated().map {i,p in LearningWord(id:"\(i+1):1:1",page:p,line:1,chapter:i+1,verse:1,position:1)}
        let ids=words.map(\.id)
        let plan=DailyStudyPlan(profileID:UUID(),date:Date(),learning:Array(ids.reversed()),recent:[ids[1],ids[3]],acquired:[ids[0],ids[2],ids[4]])
        XCTAssertEqual(plan.pendingWords(review:true,completed:[ids[0]],words:words),Array(words.dropFirst()))
        XCTAssertEqual(plan.pendingWords(review:false,completed:[],words:words),Array(words.reversed()))
        var config=LearningConfiguration()
        config.reverseChapters=true;config.setRhythm("Intensif",unit:"Pages");config.quantity=2
        let passage=try XCTUnwrap(LearningSchedule.nextPassage(config:config,words:words,acquired:[],navigation:nil,settings:.init(lines:15,reviewMinutes:10),prepared:Array(words.reversed())))
        XCTAssertEqual(passage.words.map(\.chapter),[5,4,3])
    }
    func testAdvanceTomorrowFreezesQuotaAcrossRelaunch()async throws{
        let file=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer {try? FileManager.default.removeItem(at:file)}
        var now=Date(timeIntervalSince1970:1_798_000_000)
        let clock=LearningClock(now:{now})
        let store=LearningProgramStore(url:file,clock:clock)
        await store.prepare()
        var config=LearningConfiguration()
        config.setRhythm("Intensif",unit:"Pages");config.quantity=2;config.weekdays=[1,2,3,4,5,6,7]
        store.configure(config);store.ensureCurrentDayPlan()
        let today=try XCTUnwrap(store.currentDayPlan)
        let date=clock.adding(1,to:now)
        let planned=store.forecast(days:2).filter{$0.date==date && $0.block == .sabaq}.flatMap{$0.passage.words}
        let first=try XCTUnwrap(planned.first)
        let early=Set(planned.filter{$0.page==first.page}.map(\.id))
        try store.validatePlanning(wordIDs:early,block:.sabaq,assessment:.good,scheduled:date)
        XCTAssertEqual(store.currentDayPlan?.learning,today.learning)
        XCTAssertTrue(store.planningCompleted(on:now,review:false).isDisjoint(with:early))
        XCTAssertEqual(store.planningCompleted(on:date,review:false),early)
        now=date
        let reopened=LearningProgramStore(url:file,clock:clock)
        await reopened.prepare();reopened.ensureCurrentDayPlan()
        let next=try XCTUnwrap(reopened.currentDayPlan)
        XCTAssertEqual(next.learning,planned.map(\.id))
        XCTAssertEqual(Set(reopened.remainingWords(in:next,block:.sabaq).map(\.id)),Set(next.learning).subtracting(early))
        try reopened.undoPlanning(wordIDs:early,review:false,on:date)
        XCTAssertTrue(reopened.planningCompleted(on:date,review:false).isEmpty)
    }
    private func snapshot<T:Encodable>(_ value:T)throws->Data {let encoder=JSONEncoder();encoder.outputFormatting=[.sortedKeys];return try encoder.encode(value)}
    func testWeeklyCycleSpreadsNinetyTwoPagesAndForecastDoesNotWriteHistory()async throws {
        var cal=Calendar(identifier:.gregorian);cal.timeZone=TimeZone(secondsFromGMT:0)!
        var now=try XCTUnwrap(ISO8601DateFormatter().date(from:"2026-12-21T12:00:00Z"))
        let url=FileManager.default.temporaryDirectory.appendingPathComponent("cycle-\(UUID()).json")
        defer {try? FileManager.default.removeItem(at:url)}
        let store=LearningProgramStore(url:url,clock:.init(now:{now},calendar:cal));await store.prepare()
        var config=LearningConfiguration();config.weekdays=[2,3,4,5,6];config.reviewCycleDays=7
        store.configure(config);store.declareAcquired(wordIDs:Set(store.words.filter {$0.page<=92}.map(\.id)))
        let before=try snapshot(store.archive.results)
        store.distributeReviewCycle(days:7)
        XCTAssertEqual(try snapshot(store.archive.results),before,"Cycle changes must not rewrite actual history or due dates")
        XCTAssertEqual(store.reviewDailyPages,19)
        now=cal.date(byAdding:.day,value:7,to:now)!
        store.ensureCurrentDayPlan()
        let plan=try XCTUnwrap(store.currentDayPlan)
        let plannedIDs=Set(plan.recent+plan.acquired)
        XCTAssertLessThanOrEqual(Set(store.words.filter {plannedIDs.contains($0.id)}.map(\.page)).count,19)
        let archived=try snapshot(store.archive)
        let forecast=store.forecast(days:7).filter {$0.block != .sabaq}
        let days=Dictionary(grouping:forecast,by:{$0.date})
        XCTAssertEqual(days.count,5)
        XCTAssertTrue(days.values.allSatisfy {Set($0.flatMap { $0.passage.words.map(\.page) }).count<=19})
        let ids=forecast.flatMap {$0.passage.words.map(\.id)}
        XCTAssertEqual(Set(ids),store.learned);XCTAssertEqual(ids.count,Set(ids).count)
        XCTAssertEqual(try snapshot(store.archive),archived)
    }
    func testMissedDaysResumeSameTwentyPagesWithoutCatchupAndPreserveUndo()async throws {
        var now=Date(timeIntervalSince1970:1_798_000_000)
        let url=FileManager.default.temporaryDirectory.appendingPathComponent("missed-\(UUID()).json")
        defer {try? FileManager.default.removeItem(at:url)}
        let store=LearningProgramStore(url:url,clock:.init(now:{now}));await store.prepare()
        var config=LearningConfiguration();config.reviewPagesPerDay=20;config.reviewCycleDays=7
        store.configure(config);store.declareAcquired(wordIDs:Set(store.words.filter {$0.page<=60}.map(\.id)))
        now=store.clock.adding(4,to:now);store.ensureCurrentDayPlan()
        let first=try XCTUnwrap(store.currentDayPlan),expected=Set(first.recent+first.acquired)
        let history=try snapshot(store.archive.results)
        now=store.clock.adding(2,to:now);store.ensureCurrentDayPlan()
        let resumed=try XCTUnwrap(store.currentDayPlan)
        XCTAssertEqual(Set(resumed.recent+resumed.acquired),expected)
        XCTAssertEqual(try snapshot(store.archive.results),history)
        XCTAssertEqual(Set(store.words.filter {expected.contains($0.id)}.map(\.page)).count,20)
        let page=try XCTUnwrap(store.words.first {expected.contains($0.id)}?.page)
        let ids=Set(store.words.filter {$0.page==page && expected.contains($0.id)}.map(\.id))
        try store.validatePlanning(wordIDs:ids,block:.manzil,assessment:.again)
        XCTAssertTrue(store.remainingWords(in:resumed,block:.manzil).allSatisfy {!ids.contains($0.id)})
        try store.undoPlanning(wordIDs:ids,review:true,on:now)
        XCTAssertTrue(ids.isDisjoint(with:store.planningCompleted(on:now,review:true)))
        let reloaded=LearningProgramStore(url:url,clock:store.clock)
        XCTAssertEqual(reloaded.archive.dailyPlans?.count,store.archive.dailyPlans?.count)
    }
    func testObjectiveCountsOnlyConfiguredGoalAndDeduplicatesKnownWords()throws {
        let words=(1...3).flatMap {page in (1...2).map {LearningWord(id:"1:\(page):\($0)",page:page,line:1,chapter:1,verse:page,position:$0)}}
        var config=LearningConfiguration();config.startPage=2;config.endPage=3;config.quantityMode="Pages";config.quantity=1
        let known=Set(words.filter {$0.page<=2}.map(\.id))
        let a=LearningObjectiveSummary.make(configuration:config,words:words,known:known,clock:.init(),navigation:nil)
        XCTAssertEqual(a.pages,1);XCTAssertEqual(a.totalPages,2);XCTAssertEqual(a.fraction,0.5)
        let now=Date(),clock=LearningClock(now:{now})
        let b=LearningObjectiveSummary.make(configuration:config,words:words,known:known,clock:clock,navigation:nil)
        let c=LearningObjectiveSummary.make(configuration:config,words:words,known:known,clock:.init(now:{clock.adding(2,to:now)}),navigation:nil)
        XCTAssertEqual(c.estimatedEnd,clock.adding(2,to:try XCTUnwrap(b.estimatedEnd)))
    }
    func test1405RulesMatchExistingLegendAndNightSepiaUseOfficialPalettes()throws {
        let colors:[UInt32:UInt32]=[0xAAAAAA:0xA5A5A5,0x537FFF:0xCE9E00,0x4050FF:0xFF7B00,0x2144C1:0xF40000,0x000EBC:0xB50000,0x9400A8:0x09B000,0xDD0008:0x2FADFF]
        for (source,expected) in colors {
            let color=MadinaTajweedPalette.color(source:source,paint:nil,palette:0)
            var r:CGFloat=0,g:CGFloat=0,b:CGFloat=0,a:CGFloat=0;color.getRed(&r,green:&g,blue:&b,alpha:&a)
            XCTAssertEqual(UInt32(round(r*255))<<16 | UInt32(round(g*255))<<8 | UInt32(round(b*255)),expected)
        }
        let file=try XCTUnwrap(Bundle.main.url(forResource:"p2-palettes",withExtension:"json",subdirectory:"Corpus"))
        let paint=try JSONDecoder().decode(QPCPaint.self,from:Data(contentsOf:file))
        for palette in 0...2 {for (source,role) in MadinaTajweedPalette.sourceRoles {
            let values=paint.palettes[palette][role]
            XCTAssertEqual(MadinaTajweedPalette.color(source:source,paint:paint,palette:palette),UIColor(red:values[0],green:values[1],blue:values[2],alpha:values[3]))
        }}
    }
    func testBrandAndSemanticSurfacesRemainLegibleInBothSchemes() {
        func luminance(_ color:Color,_ style:UIUserInterfaceStyle)->Double {
            let resolved=UIColor(color).resolvedColor(with:.init(userInterfaceStyle:style))
            var r:CGFloat=0,g:CGFloat=0,b:CGFloat=0,a:CGFloat=0;resolved.getRed(&r,green:&g,blue:&b,alpha:&a)
            func linear(_ v:CGFloat)->Double {let x=Double(v);return x<=0.04045 ? x/12.92 : pow((x+0.055)/1.055,2.4)}
            return 0.2126*linear(r)+0.7152*linear(g)+0.0722*linear(b)
        }
        for style in [UIUserInterfaceStyle.light,.dark] {
            for background in [Palette.surface,Palette.ivory] {
                let a=luminance(Palette.burgundy,style),b=luminance(background,style)
                XCTAssertGreaterThan((max(a,b)+0.05)/(min(a,b)+0.05),4.5)
            }
            XCTAssertGreaterThan(1.05/(luminance(Palette.brand,style)+0.05),4.5)
        }
    }
}
