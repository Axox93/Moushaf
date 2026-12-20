import XCTest
import SwiftData
import UIKit
import CoreText
@testable import Moushaf

private func requireCorpus() throws {
    guard Bundle.main.url(forResource:"corpus",withExtension:"sqlite",subdirectory:"Corpus") != nil else { throw XCTSkip("Corpus absent de la distribution publique : droits de redistribution non confirmés.") }
}

final class CorpusTests:XCTestCase {
    func testMilestoneBoundaries() async throws {
        try requireCorpus()
        let page=try await CorpusRepository.shared.page(520)
        XCTAssertEqual(page.lines.count,15)
        XCTAssertEqual(page.words.first?.id,"50:36:1")
        XCTAssertEqual(page.words.last?.verseKey,"51:6")
        XCTAssertEqual(page.lines[11].kind,"surah_name")
        XCTAssertEqual(page.lines[11].chapter,51)
        XCTAssertEqual(page.lines[12].kind,"basmallah")
        XCTAssertEqual(Set(page.words.map(\.id)).count,page.words.count)
    }
    func testControlPages() async throws {
        try requireCorpus()
        for id in [1,2,520,523,604] {
            let page=try await CorpusRepository.shared.page(id)
            XCTAssertFalse(page.words.isEmpty)
            XCTAssertEqual(page.lines.count,id<=2 ? 8 : 15)
            XCTAssertTrue(page.words.allSatisfy {$0.page==id})
        }
    }
    func testUnavailablePageFails() async {
        do { _ = try await CorpusRepository.shared.page(0);XCTFail("Invalid page accepted") } catch { }
    }
    func testVideoVersesExist() async throws {
        try requireCorpus()
        let page=try await CorpusRepository.shared.page(523)
        for key in ["52:1","52:2","52:8"] { XCTAssertTrue(page.words.contains {$0.verseKey==key}) }
    }
}

@MainActor final class RenderingTests:XCTestCase {
    func testInkFitsControlPagesAtCompactAndLargeWidths()async throws {
        try requireCorpus()
        for id in [1,2,3,22,475,518,520,523,604] {
            let page=try await CorpusRepository.shared.page(id),vectors=try FontStore.shared.vectors(id)
            for viewport in [CGSize(width:320,height:400),CGSize(width:390,height:650),CGSize(width:440,height:740)] {
                let canvas=MushafCanvas(frame:CGRect(origin:.zero,size:MushafPageGeometry.fittedSize(viewport:viewport,opening:id<=2)))
                canvas.page=page;canvas.vectors=vectors
                _=UIGraphicsImageRenderer(size:canvas.bounds.size).image { _ in canvas.draw(canvas.bounds) }
                XCTAssertEqual(canvas.regions.count,page.words.count)
                for region in canvas.regions where !region.inkRect.isNull {
                    XCTAssertGreaterThanOrEqual(region.inkRect.minX,-0.5,"\(id) \(region.word.id)")
                    XCTAssertLessThanOrEqual(region.inkRect.maxX,canvas.bounds.maxX+0.5,"\(id) \(region.word.id)")
                    XCTAssertGreaterThanOrEqual(region.inkRect.minY,-0.5)
                    XCTAssertLessThanOrEqual(region.inkRect.maxY,canvas.bounds.maxY+0.5)
                }
                var previous:CGRect?
                for line in page.lines {
                    let ink=canvas.regions.filter {$0.word.line==line.number}.reduce(CGRect.null) {$0.union($1.inkRect)}
                    guard !ink.isNull else { continue }
                    if let previous { XCTAssertLessThanOrEqual(previous.maxY,ink.minY+0.5,"Adjacent lines must preserve reading marks without collision, page \(id)") }
                    previous=ink
                }
            }
        }
    }
    func testOriginalHizbPositioningAndZeroAdvanceMarkRender()async throws {
        try requireCorpus()
        for id in [22,475,518] {
            let page=try await CorpusRepository.shared.page(id)
            let vectors=try FontStore.shared.vectors(id)
            if id==22 { XCTAssertEqual(vectors.wordAdvances["2:142:1"],[4730,1255]) }
            if id==518 { XCTAssertTrue(vectors.wordAdvances["50:1:1"]?.contains(where:{$0<0}) ?? false) }
            let canvas=MushafCanvas(frame:CGRect(x:0,y:0,width:390,height:620));canvas.page=page;canvas.vectors=vectors
            _=UIGraphicsImageRenderer(size:canvas.bounds.size).image { _ in canvas.draw(canvas.bounds) }
            XCTAssertEqual(canvas.regions.count,page.words.count)
            if id==475 {
                let region=try XCTUnwrap(canvas.regions.first {$0.word.id=="40:77:5"})
                XCTAssertGreaterThan(region.rect.width,0,"Original zero-advance mark still has visible ink and a selectable region")
            }
        }
    }
    func testFontAndRegionsSurviveZoom() async throws {
        try requireCorpus()
        let page=try await CorpusRepository.shared.page(520)
        let canvas=MushafCanvas(frame:CGRect(x:0,y:0,width:390,height:650))
        canvas.page=page;canvas.vectors=try FontStore.shared.vectors(520)
        let renderer=UIGraphicsImageRenderer(size:canvas.bounds.size)
        _=renderer.image { _ in canvas.draw(canvas.bounds) }
        XCTAssertEqual(canvas.regions.count,page.words.count)
        let region=try XCTUnwrap(canvas.regions.first)
        let point=CGPoint(x:region.rect.midX,y:region.rect.midY)
        XCTAssertEqual(canvas.hit(point)?.id,region.word.id)
        let transform=CGAffineTransform(scaleX:2.4,y:2.4).translatedBy(x:-40,y:-20)
        let restored=point.applying(transform).applying(transform.inverted())
        XCTAssertEqual(canvas.hit(restored)?.id,region.word.id)
        let font=try FontStore.shared.font(520,size:32)
        XCTAssertTrue((CTFontCopyPostScriptName(font) as String).contains("QCF4520"))
    }
    func testAllGlyphsHaveOutlines() async throws {
        try requireCorpus()
        for id in [1,2,520,523,604] {
            let page=try await CorpusRepository.shared.page(id)
            let vectors=try FontStore.shared.vectors(id)
            for word in page.words {
                var advance:CGFloat=0
                for scalar in word.glyph.unicodeScalars {
                let glyph=try XCTUnwrap(vectors.glyphs[String(scalar.value)])
                XCTAssertGreaterThanOrEqual(glyph.advance,0)
                advance+=glyph.advance
                XCTAssertFalse(glyph.layers.isEmpty)
                }
                XCTAssertGreaterThan(advance,0)
            }
        }
    }
}

@MainActor final class PersistenceTests:XCTestCase {
    func testArchiveRoundTripAndIdempotence() throws {
        let schema=Schema(versionedSchema:PersonalSchemaV2.self)
        let first=try ModelContainer(for:schema,configurations:[ModelConfiguration(isStoredInMemoryOnly:true)])
        let context=first.mainContext
        context.insert(Annotation(startID:"50:36:1",endID:"50:36:4",page:520,note:"Note personnelle",category:0,review:true))
        context.insert(Bookmark(page:520,wordID:"50:36:1"))
        try context.save()
        let archive=try PersonalArchive.export(from:context)
        let second=try ModelContainer(for:schema,configurations:[ModelConfiguration(isStoredInMemoryOnly:true)])
        try PersonalArchive.restore(archive,into:second.mainContext)
        try PersonalArchive.restore(archive,into:second.mainContext)
        XCTAssertEqual(try second.mainContext.fetchCount(FetchDescriptor<Annotation>()),1)
        XCTAssertEqual(try second.mainContext.fetch(FetchDescriptor<Annotation>()).first?.note,"Note personnelle")
        XCTAssertEqual(try second.mainContext.fetchCount(FetchDescriptor<Bookmark>()),1)
    }
    func testInvalidArchiveDoesNotMutate() throws {
        let schema=Schema(versionedSchema:PersonalSchemaV2.self)
        let container=try ModelContainer(for:schema,configurations:[ModelConfiguration(isStoredInMemoryOnly:true)])
        let data=Data("{\"version\":99,\"annotations\":[],\"bookmarks\":[],\"collections\":[],\"days\":[]}".utf8)
        XCTAssertThrowsError(try PersonalArchive.restore(data,into:container.mainContext))
        XCTAssertEqual(try container.mainContext.fetchCount(FetchDescriptor<Annotation>()),0)
    }
    func testAudioPathValidation() {
        XCTAssertFalse(AudioPlayer.validFilename("../file.mp3"))
        XCTAssertFalse(AudioPlayer.validFilename("C:\\file.mp3"))
        XCTAssertTrue(AudioPlayer.validFilename("050036.mp3"))
    }
}
