import XCTest
import SwiftData
@testable import Moushaf

@MainActor final class AnnotationMigrationTests:XCTestCase {
    func testHintPreservesNotesAndDeduplicatesOpenHesitations()throws{
        let db=try ModelContainer(for:Schema(versionedSchema:PersonalSchemaV2.self),configurations:[ModelConfiguration(isStoredInMemoryOnly:true)])
        let context=db.mainContext
        let id="2:3:1"
        let note=Annotation(startID:id,endID:"2:3:2",page:2,note:"À garder",category:4,review:false)
        context.insert(note)
        try context.save()
        for _ in 0..<2 {try AnnotationService.recordHint(id,page:2,context:context)}
        let items=try context.fetch(FetchDescriptor<Annotation>())
        XCTAssertEqual(items.count,2)
        XCTAssertEqual(note.note,"À garder")
        XCTAssertEqual(note.endID,"2:3:2")
        let hint=try XCTUnwrap(items.first{$0.category==1})
        XCTAssertTrue(hint.highlighted && hint.review)
        XCTAssertEqual(hint.startID,id)
        XCTAssertEqual(hint.endID,id)
        XCTAssertEqual(hint.page,2)
        hint.corrected=true
        try context.save()
        try AnnotationService.recordHint(id,page:2,context:context)
        let reopened=ModelContext(db)
        let history=try reopened.fetch(FetchDescriptor<Annotation>()).filter{$0.category==1}
        XCTAssertEqual(history.count,2)
        XCTAssertEqual(history.filter{$0.corrected}.count,1)
        XCTAssertEqual(WordHighlight.hesitation.category,1)
    }
    func testV1MigrationPreservesIDsNotesAndNeighborHighlight()throws {
        let folder=FileManager.default.temporaryDirectory.appendingPathComponent("migration-\(UUID())")
        try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
        defer { try? FileManager.default.removeItem(at:folder) }
        let url=folder.appendingPathComponent("personal.store"),id=UUID()
        try autoreleasepool {
            let old=try ModelContainer(for:Schema(versionedSchema:PersonalSchemaV1.self),configurations:[ModelConfiguration(url:url)])
            let rose=PersonalSchemaV1.Annotation(startID:"2:3:1",endID:"2:3:2",page:2,note:"Note à garder",category:6,review:true);rose.id=id
            old.mainContext.insert(rose)
            old.mainContext.insert(PersonalSchemaV1.Annotation(startID:"2:4:1",endID:"2:4:1",page:2,note:"",category:2,review:false))
            try old.mainContext.save()
        }
        let migrated=try ModelContainer(for:Schema(versionedSchema:PersonalSchemaV2.self),migrationPlan:PersonalMigrationPlan.self,configurations:[ModelConfiguration(url:url)])
        let context=migrated.mainContext
        let all=try context.fetch(FetchDescriptor<Annotation>())
        XCTAssertEqual(all.count,2)
        let rose=try XCTUnwrap(all.first {$0.id==id})
        XCTAssertEqual(rose.note,"Note à garder");XCTAssertTrue(rose.highlighted)
        let page=QuranPage(id:2,lines:[QuranLine(number:1,kind:"ayah",centered:false,chapter:2,words:[word("2:3:1",verse:3,position:1),word("2:3:2",verse:3,position:2),word("2:4:1",verse:4,position:1)])])
        let undo=try AnnotationService.remove(words:["2:3:1"],page:page,context:context)
        XCTAssertEqual(AnnotationService.coveredWords(rose,page:page).map(\.id),["2:3:2"])
        XCTAssertEqual(rose.note,"Note à garder")
        XCTAssertTrue(try XCTUnwrap(all.first {$0.category==2}).highlighted)
        try AnnotationService.restore(undo,context:context)
        XCTAssertEqual(AnnotationService.coveredWords(rose,page:page).count,2)
        _=try AnnotationService.remove(words:["2:3:1","2:3:2"],page:page,context:context)
        XCTAssertFalse(rose.highlighted);XCTAssertEqual(rose.note,"Note à garder")
        let archive=try PersonalArchive.export(from:context)
        let restored=try ModelContainer(for:Schema(versionedSchema:PersonalSchemaV2.self),configurations:[ModelConfiguration(isStoredInMemoryOnly:true)])
        try PersonalArchive.restore(archive,into:restored.mainContext)
        try PersonalArchive.restore(archive,into:restored.mainContext)
        let copied=try XCTUnwrap(restored.mainContext.fetch(FetchDescriptor<Annotation>()).first {$0.id==id})
        XCTAssertFalse(copied.highlighted);XCTAssertEqual(copied.note,"Note à garder")
        XCTAssertEqual(try restored.mainContext.fetchCount(FetchDescriptor<Annotation>()),2)
    }
    private func word(_ id:String,verse:Int,position:Int)->QuranWord { .init(id:id,page:2,line:1,chapter:2,verse:verse,position:position,kind:"word",glyph:"",unicode:nil,french:nil) }
}
