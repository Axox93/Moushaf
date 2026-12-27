import Foundation
import Observation

/// Local user-provided editions are never bundled or uploaded by the app.
struct ImportedTafsir:Codable,Sendable {
    var version=1
    let title:String
    let author:String
    let language:String
    var source:String?=nil
    var license:String?=nil
    let verses:[Entry]
    struct Entry:Codable,Sendable {
        let surah:Int
        let ayah:Int
        var toAyah:Int?=nil
        let text:String
    }
    func validatedIndex(verseCounts:[Int:Int])throws->[String:Int] {
        let name=author.folding(options:[.diacriticInsensitive,.caseInsensitive],locale:Locale(identifier:"fr_FR"))
        guard version==1,["fr","fra","french","français"].contains(language.lowercased()),
              name.contains("ibn"),(name.contains("kathir") || name.contains("katheer")),
              !title.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty,title.count<=2000,
              !verses.isEmpty,verses.count<=6236 else {throw ImportedTafsirError.invalidEdition}
        var result:[String:Int]=[:]
        for (i,entry) in verses.enumerated() {
            let last=entry.toAyah ?? entry.ayah
            guard let count=verseCounts[entry.surah],entry.ayah>=1,last>=entry.ayah,last<=count,
                  !entry.text.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty,entry.text.utf8.count<=4_000_000 else {throw ImportedTafsirError.invalidVerse}
            for ayah in entry.ayah...last {
                guard result.updateValue(i,forKey:"\(entry.surah):\(ayah)")==nil else {throw ImportedTafsirError.overlap}
            }
        }
        return result
    }
}
enum ImportedTafsirError:LocalizedError {
    case invalidEdition,invalidVerse,overlap,tooLarge
    var errorDescription:String? {
        switch self {
        case .invalidEdition:"Le fichier doit décrire une édition française d’Ibn Kathir au format indiqué. Aucun commentaire de démonstration n’est installé."
        case .invalidVerse:"Un passage est vide ou sa référence ne correspond pas au Coran. L’édition actuelle est conservée."
        case .overlap:"Plusieurs commentaires couvrent le même verset. Regroupe les passages concernés avant l’importation."
        case .tooLarge:"Le fichier doit faire moins de 32 Mo."
        }
    }
}

@MainActor @Observable final class ImportedTafsirStore {
    static let shared=ImportedTafsirStore()
    nonisolated static let authorID=10001
    private(set) var edition:ImportedTafsir?
    private(set) var error:String?
    private var index:[String:Int]=[:]
    private let url:URL
    init(url:URL?=nil) {
        self.url=url ?? URL.applicationSupportDirectory.appending(path:"Tilawa/Library/ibn-kathir-fr.json")
        guard FileManager.default.fileExists(atPath:self.url.path) else {return}
        do {let (edition,index)=try Self.decode(Data(contentsOf:self.url));self.edition=edition;self.index=index}
        catch {self.error="Le fichier importé est conservé mais illisible : "+error.localizedDescription}
    }
    static func decode(_ data:Data)throws->(ImportedTafsir,[String:Int]) {
        guard data.count<=32_000_000 else {throw ImportedTafsirError.tooLarge}
        let edition=try JSONDecoder().decode(ImportedTafsir.self,from:data)
        let nav=try QuranNavigation.bundled()
        return (edition,try edition.validatedIndex(verseCounts:Dictionary(uniqueKeysWithValues:nav.chapters.map {($0.id,$0.verseCount)})))
    }
    func entry(_ reference:String)->ImportedTafsir.Entry? {
        guard let edition,let i=index[reference],edition.verses.indices.contains(i) else {return nil}
        return edition.verses[i]
    }
    func install(_ data:Data)throws {
        let (edition,index)=try Self.decode(data)
        try FileManager.default.createDirectory(at:url.deletingLastPathComponent(),withIntermediateDirectories:true)
        try data.write(to:url,options:.atomic)
        self.edition=edition;self.index=index;error=nil
    }
    func snapshot()throws->Data? {
        guard FileManager.default.fileExists(atPath:url.path) else {return nil}
        return try Data(contentsOf:url)
    }
    @discardableResult func restoreIfAbsent(_ data:Data?)throws->Bool {
        guard let data,!FileManager.default.fileExists(atPath:url.path) else {return false}
        try install(data);return true
    }
    func rollbackNewInstallation(_ data:Data)throws {
        guard try snapshot()==data else {return}
        try FileManager.default.removeItem(at:url);edition=nil;index=[:];error=nil
    }
}
