import XCTest
import SwiftData
import SQLite3
@testable import Moushaf

@MainActor final class PersonalStoreStartupTests:XCTestCase {
    private func foreignStore(_ url:URL)throws {
        var db:OpaquePointer?
        guard sqlite3_open(url.path,&db)==SQLITE_OK else {throw CocoaError(.fileWriteUnknown)}
        defer {sqlite3_close(db)}
        XCTAssertEqual(sqlite3_exec(db,"CREATE TABLE Z_PRIMARYKEY(Z_ENT INTEGER PRIMARY KEY,Z_NAME TEXT); INSERT INTO Z_PRIMARYKEY VALUES(1,'Portfolio'),(2,'Holding'),(3,'TradeTransaction'),(4,'Watchlist'),(5,'WatchlistItem'); CREATE TABLE ZPORTFOLIO(Z_PK INTEGER PRIMARY KEY,Z_NAME TEXT); INSERT INTO ZPORTFOLIO VALUES(1,'private foreign record');",nil,nil,nil),SQLITE_OK)
    }
    func testDefaultLocationIsInsideAppHomeAndNotAnAutomaticGroup() {
        XCTAssertTrue(PersonalStoreBootstrap.defaultURL.path.hasPrefix(NSHomeDirectory()+"/Library/Application Support/Tilawa/Personal/"))
        XCTAssertEqual(PersonalStoreBootstrap.defaultURL.lastPathComponent,"tilawa-personal.store")
    }
    func testForeignGroupStoreIsIgnoredAndNeverChangedOrCopied()throws {
        let (original,defaults,suite)=try fixture()
        defer {defaults.removePersistentDomain(forName:suite);try? FileManager.default.removeItem(at:original.deletingLastPathComponent())}
        try foreignStore(original);let before=try Data(contentsOf:original)
        let target=original.deletingLastPathComponent().appending(path:"Tilawa/Personal/tilawa-personal.store")
        try PersonalStoreBootstrap.preparePrivateStore(target:target,legacy:[original])
        XCTAssertFalse(FileManager.default.fileExists(atPath:target.path))
        let container=try PersonalStoreBootstrap.open(original:target,defaults:defaults)
        XCTAssertEqual(try container.mainContext.fetchCount(FetchDescriptor<Bookmark>()),0)
        XCTAssertEqual(try Data(contentsOf:original),before)
        XCTAssertFalse(try PersonalStoreSnapshot.isTilawaStore(at:original))
        XCTAssertTrue(try PersonalStoreSnapshot.isTilawaStore(at:target))
    }
    func testCompatibleLegacyV1IsCopiedFromAmongForeignCandidatesAndMigrated()throws {
        let (original,defaults,suite)=try fixture()
        defer {defaults.removePersistentDomain(forName:suite);try? FileManager.default.removeItem(at:original.deletingLastPathComponent())}
        let foreign=original.deletingLastPathComponent().appendingPathComponent("group-default.store")
        try foreignStore(foreign);let foreignBefore=try Data(contentsOf:foreign)
        let noteID=UUID()
        try autoreleasepool {
            let old=try ModelContainer(for:Schema(versionedSchema:PersonalSchemaV1.self),configurations:[ModelConfiguration(url:original,cloudKitDatabase:.none)])
            defer {withExtendedLifetime(old) {}}
            let note=PersonalSchemaV1.Annotation(startID:"50:36:1",endID:"50:36:2",page:520,note:"Note historique",category:3,review:true);note.id=noteID
            old.mainContext.insert(note);old.mainContext.insert(PersonalSchemaV1.Bookmark(page:520,wordID:"50:36:1"));try old.mainContext.save()
        }
        let target=original.deletingLastPathComponent().appending(path:"Tilawa/Personal/tilawa-personal.store")
        try PersonalStoreBootstrap.preparePrivateStore(target:target,legacy:[foreign,original])
        let container=try PersonalStoreBootstrap.open(original:target,defaults:defaults)
        let note=try XCTUnwrap(container.mainContext.fetch(FetchDescriptor<Annotation>()).first)
        XCTAssertEqual(note.id,noteID);XCTAssertEqual(note.note,"Note historique");XCTAssertTrue(note.highlighted)
        XCTAssertEqual(try container.mainContext.fetch(FetchDescriptor<Bookmark>()).first?.wordID,"50:36:1")
        XCTAssertEqual(try Data(contentsOf:foreign),foreignBefore)
        XCTAssertEqual(try PersonalStoreSnapshot.counts(at:original),[1,1,0,0])
    }
    func testExistingPrivateStoreWinsWithoutInspectingOtherDatabases()throws {
        let (target,defaults,suite)=try fixture()
        defer {defaults.removePersistentDomain(forName:suite);try? FileManager.default.removeItem(at:target.deletingLastPathComponent())}
        let container=try PersonalStoreBootstrap.makeContainer(target,true)
        defer {withExtendedLifetime(container) {}}
        container.mainContext.insert(Bookmark(page:523));try container.mainContext.save()
        let unreadable=target.deletingLastPathComponent().appendingPathComponent("unreadable.store")
        try Data("foreign data".utf8).write(to:unreadable)
        try PersonalStoreBootstrap.preparePrivateStore(target:target,legacy:[unreadable])
        XCTAssertEqual(try container.mainContext.fetchCount(FetchDescriptor<Bookmark>()),1)
        XCTAssertEqual(try Data(contentsOf:unreadable),Data("foreign data".utf8))
    }
    private func fixture()throws->(URL,UserDefaults,String) {
        let directory=FileManager.default.temporaryDirectory.appendingPathComponent("startup-\(UUID())")
        try FileManager.default.createDirectory(at:directory,withIntermediateDirectories:true)
        let suite="startup-\(UUID())"
        return (directory.appendingPathComponent("default.store"),try XCTUnwrap(UserDefaults(suiteName:suite)),suite)
    }
    func testFreshAndExistingStoresKeepTheSameDataWithoutRecovery()throws {
        let (url,defaults,suite)=try fixture()
        defer {defaults.removePersistentDomain(forName:suite);try? FileManager.default.removeItem(at:url.deletingLastPathComponent())}
        try autoreleasepool {
            let container=try PersonalStoreBootstrap.open(original:url,defaults:defaults)
            container.mainContext.insert(Bookmark(page:520,wordID:"50:36:1"))
            try container.mainContext.save()
        }
        let reopened=try PersonalStoreBootstrap.open(original:url,defaults:defaults)
        XCTAssertEqual(try reopened.mainContext.fetch(FetchDescriptor<Bookmark>()).first?.wordID,"50:36:1")
        XCTAssertNil(defaults.string(forKey:PersonalStoreBootstrap.recoveryKey))
    }
    func testSnapshotIncludesCommittedWALWhileOriginalContainerIsStillOpen()throws {
        let (url,defaults,suite)=try fixture()
        defer {defaults.removePersistentDomain(forName:suite);try? FileManager.default.removeItem(at:url.deletingLastPathComponent())}
        let original=try PersonalStoreBootstrap.makeContainer(url,true)
        defer {withExtendedLifetime(original) {}}
        original.mainContext.insert(Bookmark(page:517,wordID:"49:13:1"));try original.mainContext.save()
        let copied=url.deletingLastPathComponent().appendingPathComponent("snapshot.store")
        try PersonalStoreSnapshot.copy(from:url,to:copied)
        XCTAssertEqual(try PersonalStoreSnapshot.counts(at:copied),[0,1,0,0])
        let restored=try PersonalStoreBootstrap.makeContainer(copied,false)
        XCTAssertEqual(try restored.mainContext.fetch(FetchDescriptor<Bookmark>()).first?.wordID,"49:13:1")
        original.mainContext.insert(Bookmark(page:520));try original.mainContext.save()
        XCTAssertEqual(try restored.mainContext.fetchCount(FetchDescriptor<Bookmark>()),1)
    }
    func testFailedStagedOpenRecoversOnlyOnCopyPreservesAllEntitiesAndReopens()throws {
        let (url,defaults,suite)=try fixture()
        defer {defaults.removePersistentDomain(forName:suite);try? FileManager.default.removeItem(at:url.deletingLastPathComponent())}
        let id=UUID()
        try autoreleasepool {
            let old=try PersonalStoreBootstrap.makeContainer(url,true),context=old.mainContext
            defer {withExtendedLifetime(old) {}}
            let note=Annotation(startID:"2:3:1",endID:"2:3:2",page:2,note:"Ma note personnelle",category:6,review:true)
            note.id=id;note.highlighted=false;note.excludedWordIDs=["2:3:1"];note.opacity=0.45
            context.insert(note)
            let group=BookmarkCollection(name:"Mes révisions",color:4);context.insert(group)
            context.insert(Bookmark(page:520,wordID:"50:36:1",collectionID:group.id))
            let day=ReadingDay(date:Date(timeIntervalSince1970:1700000000));day.consulted=[2,520];day.validated=[2];day.activeSeconds=127;context.insert(day)
            try context.save()
        }
        let before=try Data(contentsOf:url)
        try autoreleasepool {
            let recovered=try PersonalStoreBootstrap.open(original:url,defaults:defaults) {candidate,staged in
                if candidate==url && staged {throw NSError(domain:NSCocoaErrorDomain,code:134504)}
                XCTAssertNotEqual(candidate,url)
                return try PersonalStoreBootstrap.makeContainer(candidate,staged)
            }
            defer {withExtendedLifetime(recovered) {}}
            let context=recovered.mainContext,note=try XCTUnwrap(context.fetch(FetchDescriptor<Annotation>()).first)
            XCTAssertEqual(note.id,id);XCTAssertEqual(note.note,"Ma note personnelle");XCTAssertFalse(note.highlighted)
            XCTAssertEqual(note.excludedWordIDs,["2:3:1"]);XCTAssertEqual(note.opacity,0.45)
            XCTAssertEqual(try context.fetch(FetchDescriptor<BookmarkCollection>()).first?.name,"Mes révisions")
            XCTAssertEqual(try context.fetch(FetchDescriptor<Bookmark>()).first?.wordID,"50:36:1")
            XCTAssertEqual(try context.fetch(FetchDescriptor<ReadingDay>()).first?.activeSeconds,127)
            context.insert(Bookmark(page:523));try context.save()
        }
        XCTAssertEqual(try Data(contentsOf:url),before,"The original must not be overwritten by recovery")
        XCTAssertNotNil(defaults.string(forKey:PersonalStoreBootstrap.recoveryKey))
        let reopened=try PersonalStoreBootstrap.open(original:url,defaults:defaults)
        XCTAssertEqual(try reopened.mainContext.fetchCount(FetchDescriptor<Bookmark>()),2)
        XCTAssertEqual(try PersonalStoreSnapshot.counts(at:url),[1,1,1,1])
    }
    func testCorruptStoreIsNotDeletedOrReplacedAndNeverBecomesEmptySuccess()throws {
        let (url,defaults,suite)=try fixture()
        defer {defaults.removePersistentDomain(forName:suite);try? FileManager.default.removeItem(at:url.deletingLastPathComponent())}
        let bytes=Data("unreadable original data".utf8);try bytes.write(to:url)
        XCTAssertThrowsError(try PersonalStoreBootstrap.open(original:url,defaults:defaults) {_,_ in throw CocoaError(.fileReadCorruptFile)})
        XCTAssertEqual(try Data(contentsOf:url),bytes)
        XCTAssertNil(defaults.string(forKey:PersonalStoreBootstrap.recoveryKey))
    }
    func testMissingActiveRecoveryNeverCreatesAnEmptyDatabase()throws {
        let (url,defaults,suite)=try fixture()
        defer {defaults.removePersistentDomain(forName:suite);try? FileManager.default.removeItem(at:url.deletingLastPathComponent())}
        defaults.set(UUID().uuidString,forKey:PersonalStoreBootstrap.recoveryKey)
        var attempted=false
        XCTAssertThrowsError(try PersonalStoreBootstrap.open(original:url,defaults:defaults) {_,_ in attempted=true;throw CocoaError(.fileNoSuchFile)})
        XCTAssertFalse(attempted);XCTAssertFalse(FileManager.default.fileExists(atPath:url.path))
    }
    func testEmptyCandidateIsRejectedAndOriginalIsPreserved()throws {
        let (url,defaults,suite)=try fixture()
        defer {defaults.removePersistentDomain(forName:suite);try? FileManager.default.removeItem(at:url.deletingLastPathComponent())}
        try autoreleasepool {let old=try PersonalStoreBootstrap.makeContainer(url,true);old.mainContext.insert(Bookmark(page:50));try old.mainContext.save()}
        XCTAssertThrowsError(try PersonalStoreBootstrap.open(original:url,defaults:defaults) {_,staged in
            if staged {throw CocoaError(.fileReadCorruptFile)}
            return try ModelContainer(for:Schema(versionedSchema:PersonalSchemaV2.self),configurations:[ModelConfiguration(isStoredInMemoryOnly:true)])
        })
        XCTAssertNil(defaults.string(forKey:PersonalStoreBootstrap.recoveryKey))
        XCTAssertEqual(try PersonalStoreSnapshot.counts(at:url),[0,1,0,0])
    }
}
