import SwiftData
import Foundation

enum PersonalSchemaV1: VersionedSchema {
    static var versionIdentifier: Schema.Version { .init(1,0,0) }
    static var models: [any PersistentModel.Type] { [Annotation.self, Bookmark.self, ReadingDay.self, BookmarkCollection.self] }
    @Model final class Annotation {
        var id: UUID = UUID()
        var startID: String = ""
        var endID: String = ""
        var page: Int = 1
        var note: String = ""
        var category: Int = 0
        var opacity: Double = 0.3
        var corrected: Bool = false
        var review: Bool = false
        var created: Date = Date()
        var modified: Date = Date()
        init(startID: String, endID: String, page: Int, note: String, category: Int, review: Bool) {
            self.startID=startID; self.endID=endID; self.page=page; self.note=note; self.category=category; self.review=review
        }
    }
    @Model final class Bookmark {
        var id: UUID = UUID()
        var page: Int = 1
        var wordID: String? = nil
        var collectionID: UUID? = nil
        var created: Date = Date()
        init(page: Int, wordID: String? = nil, collectionID: UUID? = nil) { self.page=page; self.wordID=wordID; self.collectionID=collectionID }
    }
    @Model final class BookmarkCollection {
        var id: UUID = UUID()
        var name: String = ""
        var color: Int = 0
        init(name: String, color: Int) { self.name=name; self.color=color }
    }
    @Model final class ReadingDay {
        var id: UUID = UUID()
        var date: Date = Date()
        var consulted: [Int] = []
        var validated: [Int] = []
        var activeSeconds: Double = 0
        init(date: Date) { self.date=date }
    }
}
enum PersonalSchemaV2: VersionedSchema {
    static var versionIdentifier: Schema.Version { .init(2,0,0) }
    static var models: [any PersistentModel.Type] { [Annotation.self, Bookmark.self, ReadingDay.self, BookmarkCollection.self] }
    @Model final class Annotation {
        var id: UUID = UUID()
        var startID: String = ""
        var endID: String = ""
        var page: Int = 1
        var note: String = ""
        var category: Int = 0
        var opacity: Double = 0.3
        var highlighted: Bool = true
        var excludedWordIDs: [String] = []
        var corrected: Bool = false
        var review: Bool = false
        var created: Date = Date()
        var modified: Date = Date()
        init(startID: String, endID: String, page: Int, note: String, category: Int, review: Bool) {
            self.startID=startID; self.endID=endID; self.page=page; self.note=note; self.category=category; self.review=review
        }
    }
    @Model final class Bookmark {
        var id: UUID = UUID()
        var page: Int = 1
        var wordID: String? = nil
        var collectionID: UUID? = nil
        var created: Date = Date()
        init(page: Int, wordID: String? = nil, collectionID: UUID? = nil) { self.page=page; self.wordID=wordID; self.collectionID=collectionID }
    }
    @Model final class BookmarkCollection {
        var id: UUID = UUID()
        var name: String = ""
        var color: Int = 0
        init(name: String, color: Int) { self.name=name; self.color=color }
    }
    @Model final class ReadingDay {
        var id: UUID = UUID()
        var date: Date = Date()
        var consulted: [Int] = []
        var validated: [Int] = []
        var activeSeconds: Double = 0
        init(date: Date) { self.date=date }
    }
}
typealias Annotation = PersonalSchemaV2.Annotation
typealias Bookmark = PersonalSchemaV2.Bookmark
typealias ReadingDay = PersonalSchemaV2.ReadingDay
typealias BookmarkCollection = PersonalSchemaV2.BookmarkCollection
enum PersonalMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [PersonalSchemaV1.self,PersonalSchemaV2.self] }
    static var stages: [MigrationStage] { [.lightweight(fromVersion:PersonalSchemaV1.self,toVersion:PersonalSchemaV2.self)] }
}

struct PersonalArchive: Codable {
    var version: Int = 1
    var annotations: [Note]
    var bookmarks: [Mark]
    var collections: [Collection]
    var days: [Day]
    var programme:Data?=nil
    var preferences:Data?=nil
    var recordings:[RecordingAsset]?=nil
    var importedTafsir:Data?=nil
    struct RecordingAsset:Codable {let filename:String;let data:Data}
    struct Note: Codable { let id: UUID; let startID: String; let endID: String; let page: Int; let note: String; let category: Int; let opacity: Double; let corrected: Bool; let review: Bool; let created: Date; let modified: Date; var highlighted:Bool?=nil; var excludedWordIDs:[String]?=nil }
    struct Mark: Codable { let id: UUID; let page: Int; let wordID: String?; let collectionID: UUID?; let created: Date }
    struct Collection: Codable { let id: UUID; let name: String; let color: Int }
    struct Day: Codable { let id: UUID; let date: Date; let consulted: [Int]; let validated: [Int]; let activeSeconds: Double }
    @MainActor static func export(from context: ModelContext,includeAudio:Bool=true) throws -> Data {
        var archive = PersonalArchive(
            annotations: try context.fetch(FetchDescriptor<Annotation>()).map { .init(id:$0.id,startID:$0.startID,endID:$0.endID,page:$0.page,note:$0.note,category:$0.category,opacity:$0.opacity,corrected:$0.corrected,review:$0.review,created:$0.created,modified:$0.modified,highlighted:$0.highlighted,excludedWordIDs:$0.excludedWordIDs) },
            bookmarks: try context.fetch(FetchDescriptor<Bookmark>()).map { .init(id:$0.id,page:$0.page,wordID:$0.wordID,collectionID:$0.collectionID,created:$0.created) },
            collections: try context.fetch(FetchDescriptor<BookmarkCollection>()).map { .init(id:$0.id,name:$0.name,color:$0.color) },
            days: try context.fetch(FetchDescriptor<ReadingDay>()).map { .init(id:$0.id,date:$0.date,consulted:$0.consulted,validated:$0.validated,activeSeconds:$0.activeSeconds) })
        archive.programme=try LearningProgramStore.shared.exportData()
        archive.importedTafsir=try ImportedTafsirStore.shared.snapshot()
        let filenames=Set((LearningProgramStore.shared.archive.recitationPractices ?? []).compactMap {$0.recording?.filename}+LearningProgramStore.shared.archive.errors.compactMap(\.recordingFile))
        var assets:[RecordingAsset]=[],total=0
        for name in (includeAudio ? filenames.sorted():[]) {if let url=RecitationFiles.url(name),FileManager.default.fileExists(atPath:url.path) {let data=try Data(contentsOf:url);total+=data.count;guard total<160_000_000 else {throw CocoaError(.fileReadTooLarge)};assets.append(.init(filename:name,data:data))}}
        archive.recordings=assets.isEmpty ? nil : assets
        let saved=UserDefaults.standard.dictionaryRepresentation().filter { PersonalPreferenceKeys.contains($0.key) }
        archive.preferences=try PropertyListSerialization.data(fromPropertyList:saved,format:.binary,options:0)
        let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted,.sortedKeys]
        return try encoder.encode(archive)
    }
    /// Validate everything before mutation. Existing IDs win, making import idempotent.
    @MainActor static func restore(_ data: Data, into context: ModelContext) throws {
        let archive = try JSONDecoder().decode(Self.self,from:data)
        if let tafsir=archive.importedTafsir {_ = try ImportedTafsirStore.decode(tafsir)}
        guard (archive.recordings ?? []).count<10000,(archive.recordings ?? []).reduce(0,{$0+$1.data.count})<160_000_000,(archive.recordings ?? []).allSatisfy({RecitationFiles.url($0.filename) != nil && $0.data.count<20_000_000 && $0.data.count>12 && String(data:$0.data.subdata(in:4..<8),encoding:.ascii)=="ftyp"}) else {throw CocoaError(.fileReadCorruptFile)}
        guard archive.version == 1, archive.annotations.count < 100_000,
              archive.annotations.allSatisfy({ (1...604).contains($0.page) && (0...6).contains($0.category) && (0...1).contains($0.opacity) }),
              archive.bookmarks.allSatisfy({ (1...604).contains($0.page) }),
              archive.days.allSatisfy({ $0.activeSeconds >= 0 && ($0.consulted + $0.validated).allSatisfy { (1...604).contains($0) } }) else { throw CocoaError(.fileReadCorruptFile) }
        if let programme=archive.programme { let incoming=try JSONDecoder().decode(LearningArchive.self,from:programme);guard incoming.version==1 else { throw CocoaError(.fileReadCorruptFile) } }
        let preferences=try archive.preferences.map { try PropertyListSerialization.propertyList(from:$0,options:[],format:nil) as? [String:Any] } ?? nil
        var noteIDs = Set(try context.fetch(FetchDescriptor<Annotation>()).map(\.id))
        var markIDs = Set(try context.fetch(FetchDescriptor<Bookmark>()).map(\.id))
        var collectionIDs = Set(try context.fetch(FetchDescriptor<BookmarkCollection>()).map(\.id))
        var dayIDs = Set(try context.fetch(FetchDescriptor<ReadingDay>()).map(\.id))
        let programmeBefore=try archive.programme.map { _ in try LearningProgramStore.shared.exportData() }
        let vocabularyData=preferences?["vocabulary.v1"] as? Data
        let vocabularyBefore=vocabularyData.map { _ in VocabularyStore.shared.snapshot() }
        var createdAudio:[URL]=[]
        var installedTafsir=false
        do {
            if !(archive.recordings ?? []).isEmpty {try FileManager.default.createDirectory(at:RecitationFiles.directory,withIntermediateDirectories:true)}
            for asset in archive.recordings ?? [] {if let url=RecitationFiles.url(asset.filename),!FileManager.default.fileExists(atPath:url.path) {try asset.data.write(to:url,options:.atomic);createdAudio.append(url)}}
            for n in archive.annotations where noteIDs.insert(n.id).inserted {
                let value=Annotation(startID:n.startID,endID:n.endID,page:n.page,note:n.note,category:n.category,review:n.review)
                value.id=n.id; value.highlighted=n.highlighted ?? true; value.excludedWordIDs=n.excludedWordIDs ?? []; value.opacity=n.opacity; value.corrected=n.corrected; value.created=n.created; value.modified=n.modified; context.insert(value)
            }
            for n in archive.bookmarks where markIDs.insert(n.id).inserted {
                let value=Bookmark(page:n.page,wordID:n.wordID,collectionID:n.collectionID); value.id=n.id; value.created=n.created; context.insert(value)
            }
            for n in archive.collections where collectionIDs.insert(n.id).inserted {
                let value=BookmarkCollection(name:n.name,color:n.color);value.id=n.id;context.insert(value)
            }
            for n in archive.days where dayIDs.insert(n.id).inserted {
                let value=ReadingDay(date:n.date);value.id=n.id;value.consulted=n.consulted;value.validated=n.validated;value.activeSeconds=n.activeSeconds;context.insert(value)
            }
            if let programme=archive.programme { try LearningProgramStore.shared.restoreData(programme) }
            if let vocabularyData { try VocabularyStore.shared.importData(vocabularyData) }
            installedTafsir=try ImportedTafsirStore.shared.restoreIfAbsent(archive.importedTafsir)
            try context.save()
            for (key,value) in preferences ?? [:] where PersonalPreferenceKeys.contains(key) {
                if key=="annotationColors.v1",let incoming=value as? [String:Int] {
                    var existing=UserDefaults.standard.dictionary(forKey:key) as? [String:Int] ?? [:]
                    for (id,index) in incoming where existing[id]==nil && UUID(uuidString:id) != nil && (0...6).contains(index) {existing[id]=index}
                    UserDefaults.standard.set(existing,forKey:key)
                } else if UserDefaults.standard.object(forKey:key)==nil {UserDefaults.standard.set(value,forKey:key)}
            }
        } catch { context.rollback();for url in createdAudio {try? FileManager.default.removeItem(at:url)};if installedTafsir,let data=archive.importedTafsir {try? ImportedTafsirStore.shared.rollbackNewInstallation(data)};if let programmeBefore { try? LearningProgramStore.shared.restoreSnapshot(programmeBefore) };if let vocabularyBefore { VocabularyStore.shared.restore(vocabularyBefore) };throw error }
    }
}

enum PersonalPreferenceKeys {
    static func contains(_ key:String)->Bool {
        return ["favoriteMarks","noteFolders","similarStars","readerStudyBadge","microSignals","westernVerses","accentTheme","appMode","testTone","testBuzz","testDelay","testLimit"].contains(key) || key=="bookCurl" || key==MadinaInkRenderer.preferenceKey || key==RecitationCorrectionPolicy.tajweedKey || key=="mushafEdition.v1" || key=="voiceSaveTakes.v1" || key=="annotationColors.v1" || key=="voiceDetailed.v1" || key=="voiceErrorSound.v1" || key=="voiceErrorVibration.v1" || legacyContains(key)
    }
    private static func legacyContains(_ key:String)->Bool {
        ["lastPage","lastWord","hasRead","dailyGoal","readingTheme","tajweed","showAnnotations","renderMode","unicodeTextSize","unicodeLastReference","tafsirTextSize","recentReadingPositions.v1","preferredName.v1","tafsir-preferred-author.v1","voiceTracking.v1","voicePronunciation.v1","voiceManualProfile.v1","voiceAutoPage.v1","voiceGuidedReader.v1","highlightPalette.v1","highlightOpacity.v1","vocabulary.v1"].contains(key) || key.hasPrefix("tafsir-last-page-") || key.hasPrefix("tafsir-favorites-")
    }
}

/// Stable integration seam retained for external learning consumers.
protocol FutureLearningConsumer {
    func consumeSelection(startWordID: String, endWordID: String, page: Int) async
}
