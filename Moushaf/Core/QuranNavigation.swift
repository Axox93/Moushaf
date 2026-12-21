import Foundation
import Observation

struct NavigationChapter:Decodable,Identifiable,Sendable {
    let id:Int
    let name:String
    let frenchName:String
    let arabicName:String
    let verseCount:Int
    let startPage:Int
}
struct ReadingDivision:Decodable,Identifiable,Sendable {
    let number:Int
    let chapter:Int
    let verse:Int
    let page:Int
    var id:Int { number }
}
struct QuranNavigation:Decodable,Sendable {
    let chapters:[NavigationChapter]
    let juzs:[ReadingDivision]
    let hizbs:[ReadingDivision]
    let pageStarts:[ReadingDivision]
    private static let cached:Result<QuranNavigation,Error> = Result {
        guard let url=Bundle.main.url(forResource:"navigation",withExtension:"json",subdirectory:"Library") else { throw CorpusError.missing }
        return try JSONDecoder().decode(Self.self,from:Data(contentsOf:url))
    }
    static func bundled()throws->QuranNavigation {try cached.get()}
    func chapter(_ id:Int)->NavigationChapter? { chapters.first {$0.id==id} }
    func pageForReference(chapter:Int,verse:Int)->Int? { pageStarts.last { ($0.chapter,$0.verse)<=(chapter,verse) }?.page }
    func divisions(chapter:Int,verse:Int)->(juz:Int,hizb:Int) {
        let juz=juzs.last { ($0.chapter,$0.verse)<=(chapter,verse) }?.number ?? 1
        let hizb=hizbs.last { ($0.chapter,$0.verse)<=(chapter,verse) }?.number ?? 1
        return (juz,hizb)
    }
}

struct ReadingPosition:Codable,Identifiable,Equatable,Sendable {
    let id:UUID
    let chapter:Int
    let verse:Int
    let page:Int
    let updatedAt:Date
    var wordID:String?=nil
    var reference:String { "\(chapter):\(verse)" }
}

/// One position per reading session; paging within a session updates its card.
@MainActor @Observable final class ReadingHistoryStore {
    static let shared=ReadingHistoryStore()
    private let defaults:UserDefaults
    private let key="recentReadingPositions.v1"
    private(set) var positions:[ReadingPosition]=[]
    init(defaults:UserDefaults = .standard) {
        self.defaults=defaults
        if let data=defaults.data(forKey:key),let saved=try? JSONDecoder().decode([ReadingPosition].self,from:data) {
            positions=Array(saved.filter { (1...114).contains($0.chapter) && $0.verse>0 && (1...604).contains($0.page) }.prefix(20))
        }
        if positions.isEmpty,defaults.bool(forKey:"hasRead") {
            let word=defaults.string(forKey:"lastWord") ?? ""
            let saved=word.isEmpty ? (defaults.string(forKey:"unicodeLastReference") ?? "") : word
            let parts=saved.split(separator:":").compactMap { Int($0) }
            if parts.count>=2 {
                let page=(try? QuranNavigation.bundled().pageForReference(chapter:parts[0],verse:parts[1])) ?? defaults.integer(forKey:"lastPage")
                record(chapter:parts[0],verse:parts[1],page:page,session:UUID())
            }
        }
    }
    func remove(_ id:UUID) {
        positions.removeAll { $0.id==id }
        persist()
    }
    private func persist() {
        if let data=try? JSONEncoder().encode(positions) { defaults.set(data,forKey:key) }
    }
    func record(chapter:Int,verse:Int,page:Int,session:UUID,date:Date=Date(),wordID:String?=nil) {
        guard (1...114).contains(chapter),verse>0,(1...604).contains(page) else { return }
        positions.removeAll { $0.id==session || ($0.chapter==chapter && $0.verse==verse && $0.page==page) }
        positions.insert(.init(id:session,chapter:chapter,verse:verse,page:page,updatedAt:date,wordID:wordID),at:0)
        positions=Array(positions.prefix(20))
        if let data=try? JSONEncoder().encode(positions) { defaults.set(data,forKey:key) }
    }
}
