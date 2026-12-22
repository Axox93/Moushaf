import Foundation
import SwiftData
import SQLite3
import Observation
import UIKit
import OSLog

/// A failed staged migration must never lead to deleting or replacing the user's store.
@MainActor enum PersonalStoreBootstrap {
    typealias Opener = (URL, Bool) throws -> ModelContainer
    static let recoveryKey = "personalStore.privateRecovery.v2"
    // Never let re-signing entitlements select an unrelated App Group's default.store.
    static var defaultURL:URL { URL(fileURLWithPath:NSHomeDirectory(),isDirectory:true).appending(path:"Library/Application Support/Tilawa/Personal/tilawa-personal.store") }
    static func preparePrivateStore(target:URL,legacy:[URL])throws {
        guard !FileManager.default.fileExists(atPath:target.path) else {return}
        try FileManager.default.createDirectory(at:target.deletingLastPathComponent(),withIntermediateDirectories:true)
        for source in legacy where source.standardizedFileURL != target.standardizedFileURL && FileManager.default.fileExists(atPath:source.path) {
            // Read only identity metadata. Never open, migrate, copy, or export a foreign store.
            guard try PersonalStoreSnapshot.isTilawaStore(at:source) else {continue}
            let expected=try PersonalStoreSnapshot.counts(at:source)
            let temporary=target.deletingLastPathComponent().appendingPathComponent("import-\(UUID()).store")
            try PersonalStoreSnapshot.copy(from:source,to:temporary)
            guard try expected==PersonalStoreSnapshot.counts(at:temporary) else {throw StoreRecoveryError.recordCountMismatch}
            try FileManager.default.moveItem(at:temporary,to:target)
            return
        }
    }
    static func legacyURLs(defaults:UserDefaults)->[URL] {
        let local=URL(fileURLWithPath:NSHomeDirectory(),isDirectory:true).appending(path:"Library/Application Support/default.store")
        let automatic=ModelConfiguration(cloudKitDatabase:.none).url
        var urls:[URL]=[]
        if let value=defaults.string(forKey:"personalStore.activeRecovery.v1"),let id=UUID(uuidString:value) {
            urls += [local,automatic].map {$0.deletingLastPathComponent().appending(path:"TilawaRecovery/\(id.uuidString)/personal.store")}
        }
        return urls+[local,automatic]
    }
    static func makeContainer(_ url:URL,_ staged:Bool)throws->ModelContainer {
        try ModelContainer(for:Schema(versionedSchema:PersonalSchemaV2.self),
            migrationPlan:staged ? PersonalMigrationPlan.self : nil,
            configurations:[ModelConfiguration(url:url,cloudKitDatabase:.none)])
    }
    static func open(original:URL?=nil,defaults:UserDefaults = .standard,opener:Opener?=nil)throws->ModelContainer {
        if original==nil {try preparePrivateStore(target:defaultURL,legacy:legacyURLs(defaults:defaults))}
        let original=original ?? defaultURL,opener=opener ?? makeContainer
        let parent=original.deletingLastPathComponent().appendingPathComponent("TilawaRecovery",isDirectory:true)
        let active=defaults.string(forKey:recoveryKey).flatMap(UUID.init(uuidString:))
        let selected=active.map {parent.appendingPathComponent($0.uuidString).appendingPathComponent("personal.store")} ?? original
        // A missing active store is an error, never permission to create an empty replacement.
        if active != nil && !FileManager.default.fileExists(atPath:selected.path) {throw StoreRecoveryError.missingActiveStore}
        do {return try opener(selected,true)} catch {
            let first=error
            guard FileManager.default.fileExists(atPath:selected.path) else {throw first}
            let id=UUID(),folder=parent.appendingPathComponent(id.uuidString,isDirectory:true)
            try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
            let pristine=folder.appendingPathComponent("before-recovery.store")
            // SQLite backup includes committed WAL records; copying only default.store would lose them.
            let expected=try PersonalStoreSnapshot.counts(at:selected)
            try PersonalStoreSnapshot.copy(from:selected,to:pristine)
            guard try PersonalStoreSnapshot.counts(at:pristine)==expected else {throw StoreRecoveryError.recordCountMismatch}
            let candidate=folder.appendingPathComponent("personal.store")
            try PersonalStoreSnapshot.copy(from:pristine,to:candidate)
            do {
                // Automatic lightweight migration can open compatible stores whose staged-version
                // metadata isn't recognized. It is attempted exclusively on the disposable copy.
                let recovered=try opener(candidate,false)
                let context=recovered.mainContext
                let actual=[try context.fetchCount(FetchDescriptor<Annotation>()),try context.fetchCount(FetchDescriptor<Bookmark>()),try context.fetchCount(FetchDescriptor<ReadingDay>()),try context.fetchCount(FetchDescriptor<BookmarkCollection>())]
                guard actual==expected else {throw StoreRecoveryError.recordCountMismatch}
                try context.save()
                defaults.set(id.uuidString,forKey:recoveryKey)
                return recovered
            } catch {
                // Keep both the original and the pristine snapshot, including on failure.
                throw StoreRecoveryError.failed(primary:String(reflecting:first),recovery:String(reflecting:error))
            }
        }
    }
}

enum StoreRecoveryError:LocalizedError {
    case missingActiveStore,recordCountMismatch,sqlite(String),failed(primary:String,recovery:String)
    var errorDescription:String? {
        switch self {
        case .missingActiveStore:return "La base personnelle utilisée précédemment est introuvable. Aucune base vide n’a été créée."
        case .recordCountMismatch:return "La copie ne contient pas tous les éléments attendus. La récupération a été interrompue."
        case .sqlite(let message):return "La copie de sécurité n’a pas pu être vérifiée : \(message)"
        case .failed:return "La base personnelle n’a pas pu être ouverte. Les fichiers d’origine et leur copie de sécurité sont conservés."
        }
    }
}

enum PersonalStoreSnapshot {
    static func isTilawaStore(at url:URL)throws->Bool {
        let names=try entityNames(at:url)
        let personal:Set<String>=["Annotation","Bookmark","ReadingDay","BookmarkCollection"]
        let found=personal.intersection(names)
        if found.isEmpty {return false}
        guard found==personal else {throw StoreRecoveryError.sqlite("format Tilawa incomplet ; les fichiers sont conservés")}
        let history:Set<String>=["CHANGE","TRANSACTION","TRANSACTIONSTRING"]
        guard names.subtracting(personal).subtracting(history).isEmpty else {return false}
        return true
    }
    static func entityNames(at url:URL)throws->Set<String> {
        var db:OpaquePointer?,statement:OpaquePointer?
        guard sqlite3_open_v2(url.path,&db,SQLITE_OPEN_READONLY,nil)==SQLITE_OK else {if let db {sqlite3_close(db)};throw StoreRecoveryError.sqlite("base héritée illisible")}
        defer {sqlite3_finalize(statement);sqlite3_close(db)}
        sqlite3_busy_timeout(db,2000)
        guard sqlite3_prepare_v2(db,"SELECT Z_NAME FROM Z_PRIMARYKEY",-1,&statement,nil)==SQLITE_OK else {throw StoreRecoveryError.sqlite("identité de la base héritée illisible")}
        var names:Set<String>=[]
        var step=sqlite3_step(statement)
        while step==SQLITE_ROW {if let raw=sqlite3_column_text(statement,0) {names.insert(String(cString:raw).components(separatedBy:".").last ?? "")};step=sqlite3_step(statement)}
        guard step==SQLITE_DONE,!names.isEmpty else {throw StoreRecoveryError.sqlite("identité de la base héritée incomplète")}
        return names
    }
    static func copy(from source:URL,to target:URL)throws {
        var input:OpaquePointer?
        guard sqlite3_open_v2(source.path,&input,SQLITE_OPEN_READONLY,nil)==SQLITE_OK else {if let input {sqlite3_close(input)};throw StoreRecoveryError.sqlite("lecture impossible")}
        defer {sqlite3_close(input)}
        sqlite3_busy_timeout(input,2000)
        guard !FileManager.default.fileExists(atPath:target.path) else {throw CocoaError(.fileWriteFileExists)}
        // VACUUM INTO is a transactional snapshot, including committed WAL pages.
        // Its INTO form leaves the source untouched and writes a standalone database.
        let destination=target.path.replacingOccurrences(of:"'",with:"''")
        let result=sqlite3_exec(input,"VACUUM main INTO '\(destination)'",nil,nil,nil)
        guard result==SQLITE_OK else {throw StoreRecoveryError.sqlite("copie incomplète : \(String(cString:sqlite3_errmsg(input)))")}
    }
    static func counts(at url:URL)throws->[Int] {
        var db:OpaquePointer?
        guard sqlite3_open_v2(url.path,&db,SQLITE_OPEN_READONLY,nil)==SQLITE_OK else {if let db {sqlite3_close(db)};throw StoreRecoveryError.sqlite("base illisible")}
        defer {sqlite3_close(db)}
        sqlite3_busy_timeout(db,2000)
        // Core Data can suffix physical table names. Resolve entity IDs from metadata,
        // then count their rows instead of assuming ZANNOTATION / ZBOOKMARK names.
        var metadata:OpaquePointer?,entities:[String:Int]=[:]
        defer {sqlite3_finalize(metadata)}
        guard sqlite3_prepare_v2(db,"SELECT Z_ENT,Z_NAME FROM Z_PRIMARYKEY",-1,&metadata,nil)==SQLITE_OK else {throw StoreRecoveryError.sqlite("métadonnées personnelles absentes : \(String(cString:sqlite3_errmsg(db)))")}
        while sqlite3_step(metadata)==SQLITE_ROW {
            if let raw=sqlite3_column_text(metadata,1) {entities[String(cString:raw).components(separatedBy:".").last ?? ""]=Int(sqlite3_column_int64(metadata,0))}
        }
        let names=["Annotation","Bookmark","ReadingDay","BookmarkCollection"]
        guard names.allSatisfy({entities[$0] != nil}) else {throw StoreRecoveryError.sqlite("entités non reconnues : \(entities.keys.sorted().joined(separator:", "))")}
        var tables:OpaquePointer?,physical:[String]=[],totals:[Int:Int]=[:]
        defer {sqlite3_finalize(tables)}
        guard sqlite3_prepare_v2(db,"SELECT name FROM sqlite_master WHERE type='table'",-1,&tables,nil)==SQLITE_OK else {throw StoreRecoveryError.sqlite("structure illisible")}
        while sqlite3_step(tables)==SQLITE_ROW {if let raw=sqlite3_column_text(tables,0) {physical.append(String(cString:raw))}}
        for table in physical {
            var statement:OpaquePointer?
            defer {sqlite3_finalize(statement)}
            let quoted=table.replacingOccurrences(of:"\"",with:"\"\"")
            guard sqlite3_prepare_v2(db,"SELECT Z_ENT,COUNT(Z_PK) FROM \"\(quoted)\" GROUP BY Z_ENT",-1,&statement,nil)==SQLITE_OK else {continue}
            var step=sqlite3_step(statement)
            while step==SQLITE_ROW {totals[Int(sqlite3_column_int64(statement,0)),default:0]+=Int(sqlite3_column_int64(statement,1));step=sqlite3_step(statement)}
            guard step==SQLITE_DONE else {throw StoreRecoveryError.sqlite("lecture incomplète des éléments")}
        }
        return names.map {totals[entities[$0]!,default:0]}
    }
}

@MainActor @Observable final class PersonalStoreStartup {
    var container:ModelContainer?
    var message=""
    var diagnostic=""
    init() {retry()}
    func retry() {
        guard container==nil else {return}
        do {container=try PersonalStoreBootstrap.open();message=""} catch {
            message="Vos données n’ont pas été effacées. Réessayez après avoir déverrouillé l’iPhone et vérifié son espace libre."
            let available=(try? FileManager.default.attributesOfFileSystem(forPath:NSHomeDirectory())[.systemFreeSize]) ?? "inconnu"
            diagnostic="Tilawa \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] ?? "")\niOS \(UIDevice.current.systemVersion)\nEspace libre : \(available)\n\(String(reflecting:error))\n\((error as NSError).userInfo)"
            if let logs=try? OSLogStore(scope:.currentProcessIdentifier),
               let entries=try? logs.getEntries(at:logs.position(date:Date().addingTimeInterval(-90))) {
                let messages=entries.compactMap {$0 as? OSLogEntryLog}.filter {
                    ($0.subsystem.lowercased().contains("coredata") || $0.subsystem.lowercased().contains("swiftdata")) && ($0.level == .error || $0.level == .fault)
                }.suffix(12).map(\.composedMessage)
                diagnostic += "\n"+messages.joined(separator:"\n")
            }
        }
    }
    /// Explicit local export only. Never sent to a server, and never shared automatically.
    func rescueArchive()throws->Data {
        let original=PersonalStoreBootstrap.defaultURL,parent=original.deletingLastPathComponent()
        var files:[String:Data]=[:]
        var sources=[original]
        for url in PersonalStoreBootstrap.legacyURLs(defaults:.standard) where url != original && FileManager.default.fileExists(atPath:url.path) {
            if (try? PersonalStoreSnapshot.isTilawaStore(at:url))==true {sources.append(url)}
        }
        for (index,source) in sources.enumerated() {
            for suffix in ["","-wal","-shm"] {
                let url=URL(fileURLWithPath:source.path+suffix)
                if FileManager.default.fileExists(atPath:url.path) {files["personal-\(index)/"+url.lastPathComponent]=try Data(contentsOf:url)}
            }
        }
        let recovery=parent.appendingPathComponent("TilawaRecovery")
        if let iterator=FileManager.default.enumerator(at:recovery,includingPropertiesForKeys:[.isRegularFileKey]) {
            for case let url as URL in iterator where (try? url.resourceValues(forKeys:[.isRegularFileKey]).isRegularFile)==true {
                files["recovery/"+url.path.replacingOccurrences(of:recovery.path+"/",with:"")]=try Data(contentsOf:url)
            }
        }
        let programme=URL.applicationSupportDirectory.appending(path:"Tilawa/learning-v1.json")
        if FileManager.default.fileExists(atPath:programme.path) {files["learning-v1.json"]=try Data(contentsOf:programme)}
        let preferences=UserDefaults.standard.dictionaryRepresentation().filter {PersonalPreferenceKeys.contains($0.key) || $0.key==PersonalStoreBootstrap.recoveryKey}
        files["preferences.plist"]=try PropertyListSerialization.data(fromPropertyList:preferences,format:.binary,options:0)
        struct Rescue:Encodable {let format:String;let diagnostic:String;let files:[String:Data]}
        return try JSONEncoder().encode(Rescue(format:"Tilawa-rescue-1",diagnostic:diagnostic,files:files))
    }
}
