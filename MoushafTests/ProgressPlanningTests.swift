import XCTest
@testable import Moushaf

@MainActor final class ProgressPlanningTests:XCTestCase {
    func testPlanningValidationUndoPreservesOtherWordsAndSurvivesReload()async throws {
        let url=FileManager.default.temporaryDirectory.appendingPathComponent("planning-\(UUID()).json")
        defer {try? FileManager.default.removeItem(at:url)}
        let store=LearningProgramStore(url:url)
        await store.prepare()
        let words=Array(store.words.prefix(3)),ids=Set(words.map(\.id))
        XCTAssertEqual(ids.count,3)
        try store.validatePlanning(wordIDs:ids,block:.sabaq,assessment:.good)
        try store.validatePlanning(wordIDs:ids,block:.manzil,assessment:.good)
        XCTAssertTrue(ids.isSubset(of:store.planningCompleted(on:Date(),review:true)))
        try store.validatePlanning(wordIDs:ids,block:.manzil,assessment:.again)
        XCTAssertTrue(ids.isSubset(of:store.planningCompleted(on:Date(),review:true)),"A completed revision counts even when it still needs work")
        let first=try XCTUnwrap(words.first)
        try store.undoPlanning(wordIDs:[first.id],review:true,on:Date())
        XCTAssertFalse(store.planningCompleted(on:Date(),review:true).contains(first.id))
        XCTAssertTrue(Set(words.dropFirst().map(\.id)).isSubset(of:store.planningCompleted(on:Date(),review:true)))
        XCTAssertTrue(ids.isSubset(of:store.planningCompleted(on:Date(),review:false)))
        let reloaded=LearningProgramStore(url:url)
        XCTAssertEqual(reloaded.planningCompleted(on:Date(),review:true),store.planningCompleted(on:Date(),review:true))
    }
    func testPreviousPageIsAnAlertWithoutMovingCursor() {
        let voice=RecitationController(engine:PrewarmProbe(),requestPermission:{false})
        voice.visiblePageStart = .init(chapter:44,verse:40,word:1)
        let current=RecitationLocation(chapter:44,verse:43,word:2)
        voice.consume(.position(current,stable:true))
        voice.consume(.position(.init(chapter:44,verse:38,word:1),stable:true))
        XCTAssertEqual(voice.location,current)
        XCTAssertEqual(voice.alerts.count,1)
        voice.consume(.position(.init(chapter:44,verse:38,word:2),stable:true))
        XCTAssertEqual(voice.alerts.count,1)
        XCTAssertFalse(voice.readableWords.contains("44:38:1"))
    }
    func testMaskedRecitationRetainsEarlierVerseAndExcludesFaults() {
        let voice=RecitationController(engine:PrewarmProbe(),requestPermission:{false})
        let start=RecitationLocation(chapter:1,verse:1,word:2)
        let end=RecitationLocation(chapter:1,verse:2,word:2)
        voice.consume(.position(end,stable:true,start:start))
        XCTAssertEqual(voice.readableWords,["1:1:2","1:1:3","1:1:4","1:2:1","1:2:2"])
        XCTAssertEqual(voice.verifiedWordIDs,[end.wordID])
        voice.consume(.alert(.init(id:"miss",location:start,rule:"short_vowel",label:"Voyelle")))
        XCTAssertFalse(voice.readableWords.contains(start.wordID))
        voice.consume(.withdrawn("miss"))
        XCTAssertTrue(voice.readableWords.contains(start.wordID))
    }
    func testErrorFeedbackIsDeduplicatedAndPreferencesAreIndependent()throws {
        var calls=0
        let voice=RecitationController(engine:PrewarmProbe(),requestPermission:{false},notifyError:{calls+=1})
        voice.state = .listening
        let alert=RecitationAlert(id:"vowel",location:.init(chapter:1,verse:1,word:1),rule:"short_vowel",label:"Voyelle à vérifier")
        voice.consume(.alert(alert));voice.consume(.alert(alert))
        XCTAssertEqual(calls,1)
        voice.consume(.withdrawn(alert.id));voice.consume(.alert(alert));XCTAssertEqual(calls,1)
        voice.consume(.alert(.init(id:"omission",location:alert.location,rule:"omitted_word",label:"Oubli")));XCTAssertEqual(calls,2)
        let suite="feedback-\(UUID())",defaults=try XCTUnwrap(UserDefaults(suiteName:suite))
        defer {defaults.removePersistentDomain(forName:suite)}
        XCTAssertTrue(RecitationErrorFeedback.enabled(RecitationErrorFeedback.soundKey,defaults:defaults))
        defaults.set(false,forKey:RecitationErrorFeedback.soundKey)
        XCTAssertFalse(RecitationErrorFeedback.enabled(RecitationErrorFeedback.soundKey,defaults:defaults))
        XCTAssertTrue(RecitationErrorFeedback.enabled(RecitationErrorFeedback.vibrationKey,defaults:defaults))
        XCTAssertTrue(PersonalPreferenceKeys.contains(RecitationErrorFeedback.soundKey))
        XCTAssertNotNil(Bundle.main.url(forResource:"recitation-error",withExtension:"wav",subdirectory:"Library"))
    }
    func testHiddenTextOnlyRevealsObservedWordsWithoutFaultOrIgnoredVerdict() {
        let voice=RecitationController(engine:PrewarmProbe(),requestPermission:{false})
        voice.state = .listening
        let location=RecitationLocation(chapter:1,verse:1,word:1)
        voice.consume(.position(location,stable:false));XCTAssertTrue(voice.verifiedWordIDs.isEmpty)
        voice.consume(.position(location,stable:true));XCTAssertEqual(voice.verifiedWordIDs,[location.wordID])
        let alert=RecitationAlert(id:"vowel-mask",location:location,rule:"short_vowel",label:"Voyelle")
        voice.consume(.alert(alert));XCTAssertTrue(voice.verifiedWordIDs.isEmpty)
        voice.ignore(alert.id);XCTAssertTrue(voice.verifiedWordIDs.isEmpty,"Dismissing an alert is not proof of correct pronunciation")
    }
    func testPreparingAheadDoesNotRequestMicrophoneOrStartCapture()async {
        let engine=PrewarmProbe()
        var permissionCalls=0
        let voice=RecitationController(engine:engine,requestPermission:{permissionCalls+=1;return false})
        await voice.prepareAhead()
        XCTAssertEqual(engine.prepares,1);XCTAssertEqual(engine.starts,0);XCTAssertEqual(permissionCalls,0)
        XCTAssertFalse(voice.active);XCTAssertFalse(voice.warming)
        await voice.start(passage:.init(chapter:1,firstVerse:1,lastVerse:7))
        XCTAssertEqual(permissionCalls,1);XCTAssertEqual(engine.starts,0);XCTAssertTrue(voice.denied)
        await voice.dispose()
    }
    func testKnownAmmaAndStaleDraftAreSkippedInReversePlanning()async throws {
        let url=FileManager.default.temporaryDirectory.appendingPathComponent("planning-\(UUID()).json")
        defer {try? FileManager.default.removeItem(at:url)}
        let store=LearningProgramStore(url:url);await store.prepare()
        var config=LearningConfiguration();config.reverseChapters=true;config.quantityMode="Versets";config.quantity=3;store.configure(config)
        let old=LearningPassage(words:store.words.filter {$0.chapter==114})
        store.begin(.sabaq,passage:old)
        store.declareAcquired(wordIDs:Set(store.words.filter {$0.chapter>=78}.map(\.id)))
        let next=try XCTUnwrap(store.today(.sabaq))
        XCTAssertEqual(next.words.first?.chapter,77)
        XCTAssertTrue(next.words.allSatisfy {$0.chapter<78})
        let before=try store.exportData()
        let forecast=store.forecast(days:7)
        XCTAssertFalse(forecast.isEmpty)
        XCTAssertTrue(forecast.filter {$0.block == .sabaq}.allSatisfy {$0.passage.words.allSatisfy {$0.chapter<78}})
        let prior=try JSONSerialization.jsonObject(with:before) as? NSDictionary
        let after=try JSONSerialization.jsonObject(with:store.exportData()) as? NSDictionary
        XCTAssertEqual(after,prior,"Preview must not acquire future lessons or reschedule real reviews")
        let start=Date();_ = store.uniqueLineCount
        XCTAssertLessThan(Date().timeIntervalSince(start),5,"The progress counter must build the known-word set once, not once per Quran word")
        XCTAssertEqual(LearningBlock.sabaq.rawValue,"Sabaq")
        XCTAssertEqual(LearningBlock.sabaq.title,"Nouvel apprentissage")
    }
    func testStatisticsDeduplicatePartialVersesAndExcludeDeclaredKnowledgeFromPeriod()throws {
        var cal=Calendar(identifier:.gregorian);cal.timeZone=TimeZone(secondsFromGMT:0)!
        let now=Date(timeIntervalSince1970:1_800_000_000)
        let a=LearningWord(id:"1:1:1",page:1,line:1,chapter:1,verse:1,position:1)
        let b=LearningWord(id:"1:1:2",page:1,line:1,chapter:1,verse:1,position:2)
        var archive=LearningArchive()
        func result(_ words:[LearningWord],_ block:LearningBlock,_ declared:Bool=false)->LearningResult {
            .init(id:UUID(),profileID:archive.profileID,passage:.init(words:words),block:block,grade:.correct,completed:now,due:now,interval:3,activeSeconds:declared ? 0 : 20,hints:[],note:"",declared:declared)
        }
        archive.results=[result([a],.sabaq,true),result([b],.sabaq),result([a,b],.sabqi),result([a,b],.sabaq)]
        let stats=ProgressStatistics(words:[a,b],archive:archive,readingDates:[now,now],readPages:[1],now:now,calendar:cal)
        XCTAssertEqual(stats.verses.count,1);XCTAssertEqual(stats.pages,1)
        XCTAssertEqual(stats.learned(in:.day),1);XCTAssertEqual(stats.reviews(in:.day),1)
        XCTAssertEqual(stats.activeDates.count,1)
        XCTAssertEqual(stats.buckets(.day).reduce(0) {$0+$1.learned},1)
    }
    func testQuizResultsSurviveIdempotentRestoreWithoutAddingAcquisitions()throws {
        let url=FileManager.default.temporaryDirectory.appendingPathComponent("quiz-\(UUID()).json")
        defer {try? FileManager.default.removeItem(at:url)}
        let store=LearningProgramStore(url:url),id=UUID()
        store.saveQuiz(correct:3,total:5,challenge:true,id:id);store.saveQuiz(correct:3,total:5,challenge:true,id:id)
        XCTAssertEqual(store.archive.quizResults?.count,1);XCTAssertTrue(store.learned.isEmpty)
        XCTAssertEqual(LearningProgramStore(url:url).archive.quizResults?.first?.correct,3)
        let data=try store.exportData();try store.restoreData(data)
        XCTAssertEqual(store.archive.quizResults?.count,1)
    }
}
@MainActor final class PrewarmProbe:RecitationEngine {
    var prepares=0
    var starts=0
    func prepare(progress:@escaping @Sendable (Double)->Void)async throws {prepares+=1;progress(1)}
    func start(passage:RecitationPassage?,pronunciation:Bool)async throws->AsyncThrowingStream<RecitationSignal,Error> {starts+=1;return AsyncThrowingStream {$0.finish()}}
    func stop()async {}
}
