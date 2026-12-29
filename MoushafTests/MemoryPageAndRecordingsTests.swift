import XCTest
import UIKit
import AVFoundation
@testable import Moushaf

@MainActor final class MemoryPageAndRecordingsTests:XCTestCase {
    func testPageRangeAndDiscontinuousReading(){
        let take=RecordedTake(filename:"x",created:Date(),seconds:9,alignment:[.init(word:"a",end:2),.init(word:"b",end:4),.init(word:"c",end:7)])
        XCTAssertEqual(PageTake.bounds(take,ids:["b"]),2.0..<4.0)
        XCTAssertEqual(PageTake.bounds(take,ids:["c"]),4.0..<9.0)
        XCTAssertNil(PageTake.bounds(take,ids:["a","c"]))
        XCTAssertNil(PageTake.bounds(take,ids:["d"]))
    }
    func testReadingHistorySearch(){
        let p=ReadingPosition(id:UUID(),chapter:2,verse:4,page:2,updatedAt:Date())
        for q in ["2:4","4","Page 2","baqara"]{XCTAssertTrue(ReadingTimeline.matches(p,query:q))}
        XCTAssertFalse(ReadingTimeline.matches(p,query:"24"))
    }
    func testClipReadsOnlyRequestedSamples() async throws {
        let url=FileManager.default.temporaryDirectory.appending(path:UUID().uuidString+".caf")
        defer {try? FileManager.default.removeItem(at:url)}
        let format=try XCTUnwrap(AVAudioFormat(standardFormatWithSampleRate:16000,channels:1))
        do {
            let file=try AVAudioFile(forWriting:url,settings:format.settings)
            let pcm=try XCTUnwrap(AVAudioPCMBuffer(pcmFormat:format,frameCapacity:48000))
            pcm.frameLength=48000
            let samples=try XCTUnwrap(pcm.floatChannelData?[0])
            for i in 0..<48000 {samples[i]=(16000..<32000).contains(i) ? 0 : 0.6}
            try file.write(from:pcm)
        }
        let clip=try await WaveClip.read(url,range:1.0..<2.0)
        XCTAssertEqual(clip.duration,1,accuracy:0.001)
        XCTAssertTrue(clip.peaks.allSatisfy {$0==0})
        let audio=try AVAudioPlayer(data:clip.data)
        XCTAssertEqual(audio.duration,1,accuracy:0.001)
    }
    func testVerseRecordingSlicesAndUncertainWords() throws {
        let name=UUID().uuidString+".m4a"
        var take=RecordedTake(filename:name,created:Date(),seconds:9)
        XCTAssertNil(take.slice("1:2:1"))
        take.alignment=[.init(word:"1:1:4",end:2),.init(word:"1:2:1",end:3),.init(word:"1:2:2",end:4),.init(word:"1:2:4",end:6),.init(word:"1:3:1",end:8)]
        let slice=try XCTUnwrap(take.slice("1:2:2"))
        XCTAssertEqual(slice.range,2.0..<6.0)
        XCTAssertEqual(slice.word,3.0..<4.0)
        XCTAssertNil(take.slice("1:2:4")?.word)
        XCTAssertNil(take.slice("1:4:1"))
        let copy=try JSONDecoder().decode(RecordedTake.self,from:JSONEncoder().encode(take))
        XCTAssertEqual(copy.slice("1:2:2")?.range,slice.range)
    }
    func testSeparateDailyActivities() {
        let plan=DailyStudyPlan(profileID:UUID(),date:Date(),learning:["a","b"],recent:["c"],acquired:["d"])
        XCTAssertEqual(plan.nextSession(review:false,completed:["a"])?.ids,Set(["b"]))
        XCTAssertEqual(plan.nextSession(review:true,completed:[])?.ids,Set(["c"]))
        XCTAssertEqual(plan.nextSession(review:true,completed:["c"])?.ids,Set(["d"]))
        XCTAssertNil(plan.nextSession(review:true,completed:["c","d"]))
        XCTAssertNil(plan.nextSession(review:false,completed:["a","b"]))
    }
    func testEmbeddedTafsir() throws {
        for c in try QuranNavigation.bundled().chapters {
            let book=try IbnKathirFR.load(c.id)
            for v in 1...c.verseCount {
                XCTAssertTrue(book.passages.contains {$0.start<=v && v<=$0.end && !$0.paragraphs.isEmpty})
            }
        }
    }
    func testPartialTimingDoesNotDiscardAtTalaqSix() throws {
        let q=try XCTUnwrap(Reciter.all.first {$0.id=="Abu_Bakr_Ash-Shaatree_128kbps"})
        let cues=q.timings(chapter:65,verse:6)
        XCTAssertEqual(Reciter.position(at:500,in:cues),1)
        XCTAssertEqual(Reciter.position(at:31000,in:cues),18)
        XCTAssertEqual(Reciter.position(at:50949,in:cues),32)
        XCTAssertNil(Reciter.position(at:50950,in:cues))
        XCTAssertNil(Reciter.position(at:45045,in:cues))
        XCTAssertEqual(Reciter.position(at:2415,in:cues),1)
    }
    func testEndEvidenceIndependentOfCursor() {
        let last="100:2:2"
        XCTAssertTrue(MemoryTestBoundary.reached(last:last,verified:[last],readable:[],confirmedFault:false))
        XCTAssertTrue(MemoryTestBoundary.reached(last:last,verified:[],readable:[last],confirmedFault:false))
        XCTAssertTrue(MemoryTestBoundary.reached(last:last,verified:[],readable:[],confirmedFault:true))
        XCTAssertFalse(MemoryTestBoundary.reached(last:last,verified:["99:8:1"],readable:[],confirmedFault:false))
    }
    func testReaderListeningBoundaries() throws {
        let nav=try QuranNavigation.bundled()
        XCTAssertEqual(ListeningStop.verse.end(2,3,in:nav),2003)
        XCTAssertEqual(ListeningStop.page.end(2,3,in:nav),2005)
        XCTAssertEqual(ListeningStop.page.end(1,1,in:nav),1007)
        XCTAssertEqual(ListeningStop.chapter.end(2,3,in:nav),2286)
        XCTAssertEqual(ListeningStop.page.end(112,1,in:nav),114006)
        XCTAssertEqual(ListeningStop.book.end(1,1,in:nav),114006)
        for start in nav.pageStarts {
            let end=ListeningStop.page.end(start.chapter,start.verse,in:nav)
            XCTAssertEqual(nav.pageForReference(chapter:end/1000,verse:end%1000),start.page)
        }
    }

    func testReciterTimingsInAppBundle() throws {
        XCTAssertEqual(Set(Reciter.all.map(\.id)).count,14)
        for q in Reciter.all {
            let samples=(1...7).map {q.timings(chapter:1,verse:$0)}
            XCTAssertTrue(samples.contains {!$0.isEmpty},q.name)
            for cue in samples.flatMap({$0}) {
                XCTAssertEqual(cue.count,3)
                XCTAssertGreaterThan(cue[0],0)
                XCTAssertGreaterThan(cue[2],cue[1])
            }
            XCTAssertTrue(q.timings(chapter:1,verse:8).isEmpty)
        }
    }

    func testRealMushafOnlyShowsPromptThenRevealedWordsWithoutReflow()async throws {
        let defaults=UserDefaults.standard,old=defaults.object(forKey:"madina1405")
        defer {defaults.set(old,forKey:"madina1405")}
        for madina in [false,true] {
            defaults.set(madina,forKey:"madina1405")
            let catalogue=try await CorpusRepository.shared.learningWords()
            let prompt=catalogue.filter {$0.chapter==44 && $0.verse==10}
            let target=catalogue.filter {$0.chapter==44 && (11...13).contains($0.verse)}
            let question=MemoryTestQuestion(prompt:prompt,target:target)
            let page=try await CorpusRepository.shared.page(try XCTUnwrap(prompt.first?.page))
            let canvas=MushafCanvas(frame:CGRect(x:0,y:0,width:390,height:650))
            canvas.page=page;canvas.vectors=try FontStore.shared.vectors(page.id)
            canvas.headings=[44:"سورة الدخان"]
            func draw()->UIImage {UIGraphicsImageRenderer(bounds:canvas.bounds).image {context in UIColor.white.setFill();context.fill(canvas.bounds);canvas.draw(canvas.bounds)}}
            _=draw();let frames=Dictionary(uniqueKeysWithValues:canvas.regions.map {($0.word.id,$0.rect)})
            let initial=MemoryPageVisibility.ids(page:page,question:question,revealed:[],hinted:[])
            XCTAssertTrue(Set(prompt.map(\.id)).isSubset(of:initial))
            XCTAssertFalse(page.words.filter {$0.verse != 10}.contains {initial.contains($0.id)})
            canvas.visibleWordIDs=initial
            let image=draw()
            XCTAssertEqual(Set(canvas.regions.map {$0.word.verse}),[10])
            for region in canvas.regions {XCTAssertEqual(region.rect,frames[region.word.id])}
            let attachment=XCTAttachment(image:image);attachment.name=madina ? "Test-Moushaf-1405" : "Test-Moushaf-QPC";attachment.lifetime = .keepAlways;add(attachment)
            let revealed=Set(target.prefix(2).map(\.id))
            canvas.visibleWordIDs=MemoryPageVisibility.ids(page:page,question:question,revealed:revealed,hinted:[])
            _=draw()
            XCTAssertTrue(revealed.isSubset(of:Set(canvas.regions.map {$0.word.id})))
            for region in canvas.regions {XCTAssertEqual(region.rect,frames[region.word.id])}
            XCTAssertFalse(canvas.regions.contains {$0.word.isMarker && $0.word.verse==11})
            let complete=Set(target.filter {$0.verse==11}.map(\.id))
            let shown=MemoryPageVisibility.ids(page:page,question:question,revealed:complete.union(["44:9:1"]),hinted:[])
            XCTAssertTrue(page.words.filter {$0.verse==11 && $0.isMarker}.allSatisfy {shown.contains($0.id)})
            XCTAssertFalse(shown.contains("44:9:1"))
        }
    }
    func testRecordingsDeduplicateRecoverOrphansAndRespectProfiles()throws {
        let directory=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at:directory,withIntermediateDirectories:true)
        defer {try? FileManager.default.removeItem(at:directory)}
        var archive=LearningArchive()
        let own=UUID().uuidString+".m4a",foreign=UUID().uuidString+".m4a",orphan=UUID().uuidString+".m4a"
        for name in [own,foreign,orphan] {try Data([0]).write(to:directory.appending(path:name))}
        let take=RecordedTake(filename:own,created:Date(),seconds:12)
        archive.recitationPractices=[.init(id:"one",profileID:archive.profileID,date:Date(),wordIDs:["44:11:1","44:2:1"],recording:take),.init(id:"two",profileID:archive.profileID,date:Date(),wordIDs:["44:11:1","44:2:1"],recording:take),.init(id:"other",profileID:UUID(),date:Date(),wordIDs:[],recording:.init(filename:foreign,created:Date(),seconds:1))]
        let entries=RecitationLibrary.entries(archive:archive,directory:directory)
        XCTAssertEqual(Set(entries.map(\.id)),[own,orphan]);XCTAssertTrue(entries.allSatisfy(\.available))
        XCTAssertEqual(entries.first {$0.id==own}?.passage,"44:2 – 44:11")
    }
    func testDeletingAudioPreservesPracticeStatisticsAndErrorHistory()throws {
        let directory=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at:directory,withIntermediateDirectories:true)
        defer {try? FileManager.default.removeItem(at:directory)}
        let store=LearningProgramStore(url:directory.appending(path:"learning.json"))
        let filename=UUID().uuidString+".m4a",other=UUID().uuidString+".m4a"
        try Data([0]).write(to:directory.appending(path:filename));try Data([1]).write(to:directory.appending(path:other))
        var archive=store.archive
        archive.recitationPractices=[.init(id:"saved",profileID:archive.profileID,date:Date(),wordIDs:["44:10:1"],seconds:14,recording:.init(filename:filename,created:Date(),seconds:14))]
        archive.errors=[.init(profileID:archive.profileID,wordID:"44:10:1",page:496,category:"Mot différent",dates:[Date()],recordingFile:filename)]
        try store.commit(archive)
        try store.deleteRecording(filename,directory:directory)
        XCTAssertFalse(FileManager.default.fileExists(atPath:directory.appending(path:filename).path));XCTAssertTrue(FileManager.default.fileExists(atPath:directory.appending(path:other).path))
        XCTAssertEqual(store.archive.recitationPractices?.first?.wordIDs,["44:10:1"]);XCTAssertEqual(store.archive.recitationPractices?.first?.seconds,14)
        XCTAssertNil(store.archive.recitationPractices?.first?.recording);XCTAssertNil(store.archive.errors.first?.recordingFile)
        XCTAssertEqual(store.archive.errors.first?.dates.count,1)
        XCTAssertThrowsError(try store.deleteRecording("../outside.m4a",directory:directory))
        XCTAssertEqual(LearningProgramStore(url:directory.appending(path:"learning.json")).archive.recitationPractices?.count,1)
    }
}
