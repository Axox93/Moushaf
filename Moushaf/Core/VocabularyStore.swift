import Foundation
import Observation

struct VocabularyWord:Codable,Identifiable {
    let id:String;let page:Int;let arabic:String;let meaning:String?;let added:Date
}
@MainActor @Observable final class VocabularyStore {
    static let shared=VocabularyStore()
    private(set) var words:[VocabularyWord]=[]
    var error:String?
    init() { if let data=UserDefaults.standard.data(forKey:"vocabulary.v1") { do { words=try JSONDecoder().decode([VocabularyWord].self,from:data) } catch { self.error="Le carnet enregistré est conservé mais illisible." } } }
    func add(_ word:QuranWord) {
        guard error==nil,!word.isMarker,let arabic=word.unicode ?? VerifiedVoiceWords.words[word.id],!words.contains(where:{$0.id==word.id}) else { return }
        words.insert(.init(id:word.id,page:word.page,arabic:arabic,meaning:word.french ?? FrenchTranslation.word(word.id),added:Date()),at:0);persist()
    }
    func remove(_ id:String) { guard error==nil else { return };words.removeAll {$0.id==id};persist() }
    func importData(_ data:Data)throws {
        let incoming=try JSONDecoder().decode([VocabularyWord].self,from:data)
        guard error==nil,incoming.count<100_000,incoming.allSatisfy({(1...604).contains($0.page) && !$0.arabic.isEmpty}) else { throw CocoaError(.fileReadCorruptFile) }
        var ids=Set(words.map(\.id));words+=incoming.filter {ids.insert($0.id).inserted};persist()
    }
    struct Snapshot { let words:[VocabularyWord];let error:String?;let data:Data? }
    func snapshot()->Snapshot { .init(words:words,error:error,data:UserDefaults.standard.data(forKey:"vocabulary.v1")) }
    func restore(_ value:Snapshot) { words=value.words;error=value.error;if let data=value.data { UserDefaults.standard.set(data,forKey:"vocabulary.v1") } else { UserDefaults.standard.removeObject(forKey:"vocabulary.v1") } }
    private func persist() { if let data=try? JSONEncoder().encode(words) { UserDefaults.standard.set(data,forKey:"vocabulary.v1") } }
}
