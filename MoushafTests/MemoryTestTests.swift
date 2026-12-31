import XCTest
@testable import Moushaf

@MainActor final class MemoryTestTests:XCTestCase {
    private func temporaryStore()async->(LearningProgramStore,URL) {
        let url=FileManager.default.temporaryDirectory.appendingPathComponent("memory-\(UUID()).json")
        let store=LearningProgramStore(url:url);await store.prepare();return (store,url)
    }
    func testVoiceContinuity569To570()async throws{
        let old=try await CorpusRepository.shared.page(569)
        let next=try await CorpusRepository.shared.page(570)
        let a=old.words.filter{!$0.isMarker}
        let b=next.words.filter{!$0.isMarker}
        let voice=RecitationController(notifyError:{})
        voice.pageGate=PageVoiceGate(ids:a.map(\.id))
        voice.allowedWordIDs=Set(a.map(\.id))
        for w in a.suffix(4){
            voice.consume(.position(.init(chapter:w.chapter,verse:w.verse,word:w.position),stable:true))
        }
        let last=try XCTUnwrap(voice.location)
        XCTAssertEqual(last.chapter,70)
        let head=try XCTUnwrap(b.first)
        let start=RecitationLocation(chapter:head.chapter,verse:head.verse,word:head.position)
        XCTAssertTrue(voice.advancePage(ids:b.map(\.id),first:start))
        XCTAssertTrue(voice.active)
        XCTAssertNil(voice.lastTake)
        XCTAssertFalse(voice.readableWords.contains(head.id))
        voice.consume(.position(last,stable:true))
        XCTAssertNil(voice.location)
        voice.consume(.position(start,stable:true))
        XCTAssertEqual(voice.location,start)
        XCTAssertTrue(voice.pageGate?.locked==true)
        XCTAssertTrue(voice.readableWords.contains(head.id))
        XCTAssertTrue(voice.readableWords.contains(last.wordID))
        let alert=RecitationAlert(id:"late",location:last,rule:"wrong_word",label:"Mot")
        voice.consume(.alert(alert))
        XCTAssertTrue(voice.reviewQueue.contains(alert))
        XCTAssertFalse(voice.readableWords.contains(last.wordID))
        XCTAssertFalse(voice.advancePage(ids:a.map(\.id),first:last))
        XCTAssertFalse(voice.advancePage(ids:["71:1:1"],first:.init(chapter:71,verse:1,word:1)))
    }
    func testContinuationDoesNotUnlockUnrelatedPosition(){
        var gate=PageVoiceGate(ids:(1...12).map{"70:41:\($0)"},continuing:true)
        XCTAssertFalse(gate.accept("70:41:9",start:nil))
        XCTAssertFalse(gate.accept("70:41:10",start:nil))
        XCTAssertTrue(gate.accept("70:41:11",start:nil))
    }
    func testReaderRetainsUnresolvedAlertsAcrossPages()async {
        let voice=RecitationController()
        let a=RecitationAlert(id:"first",location:.init(chapter:1,verse:4,word:1),rule:"omitted_word",label:"Oubli")
        let b=RecitationAlert(id:"second",location:.init(chapter:2,verse:3,word:1),rule:"wrong_word",label:"Mot")
        voice.alerts=[a];voice.alertTakes[a.id]="take1"
        await voice.leavePage()
        XCTAssertTrue(voice.alerts.isEmpty)
        XCTAssertEqual(voice.reviewQueue,[a])
        voice.alerts=[b]
        await voice.leavePage()
        XCTAssertEqual(voice.reviewQueue,[a,b])
        XCTAssertEqual(voice.alertTakes[a.id],"take1")
        voice.decide(a)
        await voice.leavePage()
        XCTAssertEqual(voice.reviewQueue,[b])
    }
    func testActiveTimeUsesHoursAtSixtyMinutes(){
        XCTAssertEqual(ActiveTime.label(2700),"45 min")
        XCTAssertEqual(ActiveTime.label(3600),"1 h 00")
        XCTAssertEqual(ActiveTime.label(4500),"1 h 15")
        XCTAssertEqual(ActiveTime.label(9000),"2 h 30")
    }
    func testExamNamesAndManualHighlights()async throws {
        let (store,url)=await temporaryStore();defer{try? FileManager.default.removeItem(at:url)}
        let juz=ExamChoice.build(store.words,scope:"Juz",quarters:8)
        XCTAssertEqual(juz.count,30)
        XCTAssertEqual(juz.first{$0.id==3}?.subtitle,"2:253 à 3:92")
        XCTAssertEqual(juz.first{$0.id==3}?.parts.map(\.id),[2,3])
        let first=store.words.filter{$0.chapter==1}
        store.declareAcquired(wordIDs:Set(first.map(\.id)))
        let note=Annotation(startID:"1:2:1",endID:"1:2:3",page:1,note:"",category:0,review:true)
        note.excludedWordIDs=["1:2:2"]
        let ids=MemoryTestSetup.manualErrors([note,note],words:first)
        XCTAssertEqual(ids,["1:2:1","1:2:3"])
        let pool=MemoryQuestionPool(words:first,archive:store.archive,scope:.microphone,length:.one,manual:ids)
        XCTAssertEqual(pool.candidates.count,6)
        XCTAssertEqual(pool.weights.first,10)
        note.corrected=true
        XCTAssertTrue(MemoryTestSetup.manualErrors([note],words:first).isEmpty)
        note.corrected=false;note.highlighted=false
        XCTAssertTrue(MemoryTestSetup.manualErrors([note],words:first).isEmpty)
    }
    func testExamDivisionsCoverTheWholeCorpus() {
        for width in [1,2,4,8] {
            var next=1001
            for n in 1...(240/width) {
                let range=ExamDivision.range(n,quarters:width)
                XCTAssertEqual(range.lowerBound,next)
                XCTAssertFalse(range.isEmpty)
                next=range.upperBound
            }
            XCTAssertEqual(next,115000)
        }
        XCTAssertEqual(ExamDivision.range(1,quarters:1),1001..<2026)
        XCTAssertEqual(ExamDivision.range(1,quarters:2),1001..<2044)
        XCTAssertEqual(ExamDivision.range(1,quarters:4),1001..<2075)
    }
    func testMicrophoneScope()async throws {
        let (store,url)=await temporaryStore();defer{try? FileManager.default.removeItem(at:url)}
        let words=store.words.filter{$0.chapter<=2 && $0.page<=2}
        store.declareAcquired(wordIDs:Set(words.map(\.id)))
        var archive=store.archive
        let profile=archive.profileID
        func event(_ id:String,_ rule:String="wrong_word")->VoiceDoubt {
            .init(profile:profile,alert:.init(id:id,location:.init(chapter:1,verse:3,word:1),rule:rule,label:""),take:id)
        }
        func pool()->MemoryQuestionPool {MemoryQuestionPool(words:words,archive:archive,scope:.microphone,length:.one)}
        var ignored=event("ignored","omitted_word");ignored.resolved=true
        var other=event("other","skipped_passage")
        other = .init(profile:UUID(),alert:other.alert,take:other.take)
        var tmp=event("pending","omitted_word").alert;tmp.provisional=true
        let pending=VoiceDoubt(profile:profile,alert:tmp,take:"pending")
        archive.doubts=[ignored,other,pending,event("a"),event("a")]
        XCTAssertTrue(pool().candidates.isEmpty)
        archive.doubts?.append(event("b"))
        XCTAssertEqual(pool().candidates.count,6)
        for rule in ["omitted_word","skipped_passage"] {
            archive.doubts=[event("c",rule)]
            let p=pool()
            XCTAssertEqual(p.candidates.count,6)
            XCTAssertTrue(p.candidates.allSatisfy{$0.target.allSatisfy{$0.page==1}})
            XCTAssertEqual(p.weights.max(),10)
        }
    }
    func testPoolUsesOnlyFullyLearnedConsecutiveVersesAndRequestedLength()async throws {
        let (store,url)=await temporaryStore();defer {try? FileManager.default.removeItem(at:url)}
        let words=store.words.filter {$0.chapter==1}
        store.declareAcquired(wordIDs:Set(words.map(\.id)))
        let pool=MemoryQuestionPool(words:store.words,archive:store.archive,scope:.all,length:.three)
        XCTAssertEqual(pool.candidates.count,4)
        for item in pool.candidates {
            XCTAssertEqual(Set(item.target.map(\.verse)).count,3)
            XCTAssertTrue(item.target.allSatisfy {$0.chapter==1})
            XCTAssertEqual(item.target.first?.verse,(item.prompt.first?.verse ?? 0)+1)
        }
        let selected=pool.questions(count:5,draw:{0})
        XCTAssertEqual(selected.count,5);XCTAssertEqual(Set(selected.prefix(4).map(\.reference)).count,4)
        XCTAssertEqual(Set(selected.map(\.id)).count,5)
        XCTAssertTrue(pool.questions(count:3).isEmpty)
    }
    func testPartialVerseDoesNotBecomeEligibleAndCustomSelectionRestrictsContinuation()async throws {
        let (store,url)=await temporaryStore();defer {try? FileManager.default.removeItem(at:url)}
        store.declareAcquired(wordIDs:Set(store.words.filter {$0.chapter==1 && ($0.verse<=2 || ($0.verse==3 && $0.position==1))}.map(\.id)))
        let pool=MemoryQuestionPool(words:store.words,archive:store.archive,scope:.all,length:.one)
        XCTAssertEqual(pool.candidates.map(\.reference),["1:1"])
        XCTAssertTrue(MemoryQuestionPool(words:store.words,archive:store.archive,scope:.custom,length:.one,custom:["1:1"]).candidates.isEmpty)
        XCTAssertEqual(MemoryQuestionPool(words:store.words,archive:store.archive,scope:.custom,length:.one,custom:["1:1","1:2"]).candidates.count,1)
    }
    func testEndOfPageUsesActualPageBoundaryAndCanCrossChapter()async throws {
        let (store,url)=await temporaryStore();defer {try? FileManager.default.removeItem(at:url)}
        let words=store.words.filter {$0.page==604}
        store.declareAcquired(wordIDs:Set(words.map(\.id)))
        let pool=MemoryQuestionPool(words:store.words,archive:store.archive,scope:.all,length:.page)
        let question=try XCTUnwrap(pool.candidates.first {$0.reference=="112:4"})
        XCTAssertEqual(question.target.first?.chapter,113)
        XCTAssertEqual(question.target.last?.id,words.last?.id)
        XCTAssertTrue(question.target.allSatisfy {$0.page==604})
    }
    func testNoAcquiredWordsMeansNoTestInsteadOfFabricatedQuestions()async {
        let (store,url)=await temporaryStore();defer {try? FileManager.default.removeItem(at:url)}
        for scope in MemoryTestScope.allCases {XCTAssertTrue(MemoryQuestionPool(words:store.words,archive:store.archive,scope:scope,length:.one).questions(count:5).isEmpty)}
    }
    func testPageLengthIncludesOnlyVisiblePartOfVerseContinuingOnNextPage()async throws {
        let (store,url)=await temporaryStore();defer {try? FileManager.default.removeItem(at:url)}
        // The bundled Madani editions end pages at verse boundaries. A layout
        // fixture checks the boundary algorithm without assuming a split exists.
        let originals=store.words.filter {$0.chapter==1 && $0.verse<=2}
        store.declareAcquired(wordIDs:Set(originals.map(\.id)))
        let last=try XCTUnwrap(originals.last)
        let layout=originals.map {word in LearningWord(id:word.id,page:word.id==last.id ? 2 : 1,line:word.line,chapter:word.chapter,verse:word.verse,position:word.position)}
        let pool=MemoryQuestionPool(words:layout,archive:store.archive,scope:.all,length:.page)
        let question=try XCTUnwrap(pool.candidates.first {$0.reference=="1:1"})
        XCTAssertEqual(question.target.map(\.id),layout.filter {$0.verse==2 && $0.page==1}.map(\.id))
    }
    func testAssessmentRequiresRealCoverageAndSeparatesHintAndUncertainFault() {
        let word=LearningWord(id:"1:2:1",page:1,line:2,chapter:1,verse:2,position:1)
        let question=MemoryTestQuestion(prompt:[word],target:[word])
        func assess(_ ids:Set<String>,_ faults:[RecitationAlert]=[],hint:Bool=false,earlier:Bool=false,unavailable:Bool=false)->MemoryTestAnswer {
            .assess(question:question,correct:ids,faults:faults,hint:hint,earlierFault:earlier,skipped:false,unavailable:unavailable)
        }
        XCTAssertEqual(assess([]).grade,.unverified)
        XCTAssertEqual(assess([word.id]).grade,.clean)
        XCTAssertEqual(assess([word.id],hint:true).grade,.aided)
        XCTAssertEqual(assess([word.id],earlier:true).grade,.aided)
        XCTAssertEqual(assess([word.id],unavailable:true).grade,.unverified)
        let fault=RecitationAlert(id:"addition",location:.init(chapter:1,verse:2,word:1),rule:"added_word",label:"Ajout avant ce mot")
        XCTAssertEqual(assess([word.id],[fault]).grade,.failed)
        var provisional=fault;provisional.provisional=true
        XCTAssertEqual(assess([word.id],[provisional]).grade,.unverified)
    }
    func testStrictAndAssistedScoresExcludeUnverifiedAnswers() {
        let word=LearningWord(id:"1:2:1",page:1,line:2,chapter:1,verse:2,position:1)
        let question=MemoryTestQuestion(prompt:[word],target:[word])
        let answers:[MemoryTestAnswer]=[MemoryAnswerGrade.clean,.aided,.failed,.unverified].map {grade in .init(question:question,grade:grade,usedHint:grade == .aided,selfCorrected:false,skipped:false,faults:[])}
        let result=MemoryTestResult(id:UUID(),profileID:UUID(),completed:Date(),requested:5,finished:false,answers:answers)
        XCTAssertEqual(result.assessed,3);XCTAssertEqual(result.percent,33);XCTAssertEqual(result.assistedPercent,67)
    }
    func testStoredQuestionResolvesWordIdentitiesAfterChangingMoushafEdition()async throws {
        let defaults=UserDefaults.standard,previous=defaults.object(forKey:"madina1405")
        defer {defaults.set(previous,forKey:"madina1405")}
        defaults.set(false,forKey:"madina1405")
        let catalogue=try await CorpusRepository.shared.learningWords()
        let target=catalogue.filter {$0.chapter==5 && $0.verse==77}
        let question=MemoryTestQuestion(prompt:target,target:target)
        defaults.set(true,forKey:"madina1405")
        let rendered=try await question.displayWords()
        XCTAssertEqual(rendered.map(\.id),target.map(\.id))
        XCTAssertEqual(rendered.first?.page,121);XCTAssertEqual(target.first?.page,120)
    }
    func testArchiveBackwardsCompatibilityPersistenceAndIdempotentRestore()async throws {
        let (store,url)=await temporaryStore();defer {try? FileManager.default.removeItem(at:url)}
        let legacy=try JSONSerialization.jsonObject(with:store.exportData()) as! [String:Any]
        var old=legacy;old.removeValue(forKey:"memoryTests")
        XCTAssertNil(try JSONDecoder().decode(LearningArchive.self,from:JSONSerialization.data(withJSONObject:old)).memoryTests)
        let word=try XCTUnwrap(store.words.first)
        let answer=MemoryTestAnswer(question:.init(prompt:[word],target:[word]),grade:.unverified,usedHint:false,selfCorrected:false,skipped:false,faults:[])
        let result=MemoryTestResult(id:UUID(),profileID:store.archive.profileID,completed:Date(),requested:1,finished:true,answers:[answer])
        try store.saveMemoryTest(result);try store.saveMemoryTest(result)
        let data=try store.exportData();try store.restoreData(data)
        XCTAssertEqual(store.archive.memoryTests?.count,1)
        XCTAssertEqual(LearningProgramStore(url:url).archive.memoryTests?.first?.id,result.id)
        let foreign=MemoryTestResult(id:UUID(),profileID:UUID(),completed:Date(),requested:1,finished:true,answers:[answer])
        XCTAssertThrowsError(try store.saveMemoryTest(foreign))
    }
}
