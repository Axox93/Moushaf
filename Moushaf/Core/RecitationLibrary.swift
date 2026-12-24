import Foundation

struct SavedRecitation:Identifiable {
    let take:RecordedTake
    let wordIDs:[String]
    let available:Bool
    var id:String {take.filename}
    private var references:[(Int,Int)] {
        Array(Set(wordIDs.compactMap {id->String? in let parts=id.split(separator:":");return parts.count>=2 ? "\(parts[0]):\(parts[1])" : nil})).compactMap {ref -> (Int,Int)? in
            let parts=ref.split(separator:":");guard let chapter=Int(parts[0]),let verse=Int(parts[1]) else {return nil};return (chapter,verse)
        }.sorted {$0<$1}
    }
    var title:String {
        guard let first=references.first else {return "Récitation enregistrée"}
        return ChapterNames.name(first.0)
    }
    var passage:String {
        guard let first=references.first,let last=references.last else {return ""}
        return first==last ? "\(first.0):\(first.1)" : "\(first.0):\(first.1) – \(last.0):\(last.1)"
    }
}
enum RecitationLibrary {
    static func entries(archive:LearningArchive,directory:URL=RecitationFiles.directory)->[SavedRecitation] {
        let practices=(archive.recitationPractices ?? []).filter {$0.profileID==archive.profileID}
        var metadata:[String:RecordedTake]=[:],words:[String:[String]]=[:]
        for practice in practices {if let take=practice.recording {metadata[take.filename]=take;words[take.filename]=practice.wordIDs}}
        for error in archive.errors where error.profileID==archive.profileID {
            if let file=error.recordingFile,metadata[file]==nil {metadata[file] = .init(filename:file,created:error.dates.max() ?? .distantPast,seconds:0);words[file]=[error.wordID]}
        }
        let foreign=Set((archive.recitationPractices ?? []).filter {$0.profileID != archive.profileID}.compactMap {$0.recording?.filename}+archive.errors.filter {$0.profileID != archive.profileID}.compactMap(\.recordingFile))
        for file in (try? FileManager.default.contentsOfDirectory(at:directory,includingPropertiesForKeys:[.creationDateKey])) ?? [] {
            let name=file.lastPathComponent
            guard RecitationFiles.url(name) != nil,metadata[name]==nil,!foreign.contains(name) else {continue}
            let date=(try? file.resourceValues(forKeys:[.creationDateKey]).creationDate) ?? .distantPast
            metadata[name] = .init(filename:name,created:date,seconds:0)
        }
        return metadata.values.filter {RecitationFiles.url($0.filename) != nil}.map {take in
            .init(take:take,wordIDs:words[take.filename] ?? [],available:FileManager.default.fileExists(atPath:directory.appending(path:take.filename).path))
        }.sorted {$0.take.created != $1.take.created ? $0.take.created>$1.take.created : $0.id<$1.id}
    }
}
@MainActor extension LearningProgramStore {
    /// Delete only audio and its links. Practice statistics and error history remain intact.
    func deleteRecording(_ filename:String,directory:URL=RecitationFiles.directory)throws {
        guard RecitationFiles.url(filename) != nil else {throw CocoaError(.fileReadInvalidFileName)}
        let previous=archive
        var next=archive
        if var practices=next.recitationPractices {
            for i in practices.indices where practices[i].recording?.filename==filename {practices[i].recording=nil}
            next.recitationPractices=practices
        }
        for i in next.errors.indices where next.errors[i].recordingFile==filename {next.errors[i].recordingFile=nil}
        try commit(next)
        let url=directory.appending(path:filename)
        do {if FileManager.default.fileExists(atPath:url.path) {try FileManager.default.removeItem(at:url)}}
        catch {try commit(previous);throw error}
    }
}
