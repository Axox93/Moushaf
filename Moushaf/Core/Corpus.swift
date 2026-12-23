import Foundation
import SQLite3

struct QuranWord: Identifiable, Hashable, Sendable {
    let id: String
    let page: Int
    let line: Int
    let chapter: Int
    let verse: Int
    let position: Int
    let kind: String
    let glyph: String
    let unicode: String?
    let french: String?
    var verseKey: String { "\(chapter):\(verse)" }
    var isMarker: Bool { kind == "end" }
}

struct QuranLine: Identifiable, Sendable {
    let number: Int
    let kind: String
    let centered: Bool
    let chapter: Int?
    let words: [QuranWord]
    var id: Int { number }
}

struct QuranPage: Identifiable, Sendable {
    let id: Int
    let lines: [QuranLine]
    var words: [QuranWord] { lines.flatMap(\.words) }
    var title: String {
        guard let chapter = words.first?.chapter else { return "Coran" }
        return ChapterNames.name(chapter)
    }
}

enum ChapterNames {
    private static let navigation=try? QuranNavigation.bundled()
    static func name(_ id: Int) -> String {
        if let name=navigation?.chapter(id)?.name { return name }
        return switch id {
        case 1: "Al-Fatiha"
        case 2: "Al-Baqara"
        case 50: "Qaf"
        case 51: "Adh-Dhariyat"
        case 52: "At-Tur"
        case 112: "Al-Ikhlas"
        case 113: "Al-Falaq"
        case 114: "An-Nas"
        default: "Sourate \(id)"
        }
    }
}

enum CorpusError: LocalizedError {
    case missing, database(String), pageMissing(Int)
    var errorDescription: String? {
        switch self {
        case .missing: "Le corpus local est absent. Consultez le guide d’import."
        case .database(let message): "Corpus illisible : \(message)"
        case .pageMissing(let page): "La page \(page) n’est pas encore importée."
        }
    }
}

/// SQLite is confined to this actor. Personal data never enters this database.
actor CorpusRepository {
    static var hasMadina:Bool {
        Bundle.main.url(forResource:"navigation1405",withExtension:"json",subdirectory:"Corpus") != nil
        && Bundle.main.url(forResource:"madina1405",withExtension:"sqlite",subdirectory:"Corpus") != nil
    }
    static var preview1405:Bool { hasMadina && UserDefaults.standard.bool(forKey:"madina1405") }
    private static let standard = CorpusRepository()
    private static let madina = CorpusRepository(url:Bundle.main.url(forResource:"madina1405",withExtension:"sqlite",subdirectory:"Corpus"))
    static var shared:CorpusRepository { preview1405 ? madina : standard }

    private let url: URL?
    init(url: URL? = Bundle.main.url(forResource: "corpus", withExtension: "sqlite", subdirectory: "Corpus")) {
        self.url = url
    }
    private func read<T>(_ action: (OpaquePointer) throws -> T) throws -> T {
        guard let url else { throw CorpusError.missing }
        var db: OpaquePointer?
        guard sqlite3_open_v2(url.path, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK, let db else {
            if let db { sqlite3_close(db) }
            throw CorpusError.database("Ouverture SQLite impossible")
        }
        defer { sqlite3_close(db) }
        return try action(db)
    }
    private func query(_ db: OpaquePointer, _ sql: String, _ body: (OpaquePointer) -> Void) throws {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK, let statement else {
            throw CorpusError.database(String(cString: sqlite3_errmsg(db)))
        }
        defer { sqlite3_finalize(statement) }
        var result = sqlite3_step(statement)
        while result == SQLITE_ROW { body(statement); result = sqlite3_step(statement) }
        guard result == SQLITE_DONE else { throw CorpusError.database(String(cString: sqlite3_errmsg(db))) }
    }
    private func text(_ s: OpaquePointer, _ column: Int32) -> String? {
        sqlite3_column_text(s, column).map { String(cString: $0) }
    }
    func availablePages() throws -> [Int] {
        try read { db in
            var pages: [Int] = []
            try query(db, "SELECT DISTINCT page FROM lines ORDER BY page") { pages.append(Int(sqlite3_column_int($0, 0))) }
            return pages
        }
    }
    func learningWords() throws -> [LearningWord] {
        try read { db in
            var words:[LearningWord]=[]
            try query(db,"SELECT id,page,line,chapter,verse,position FROM words WHERE kind='word' ORDER BY chapter,verse,position") { s in
                words.append(.init(id:text(s,0)!,page:Int(sqlite3_column_int(s,1)),line:Int(sqlite3_column_int(s,2)),chapter:Int(sqlite3_column_int(s,3)),verse:Int(sqlite3_column_int(s,4)),position:Int(sqlite3_column_int(s,5))))
            }
            return words
        }
    }
    func pageForReference(chapter:Int,verse:Int)throws->Int {
        guard (1...114).contains(chapter),verse>0 else { throw CorpusError.missing }
        return try read { db in
            var result:Int?
            try query(db,"SELECT page FROM words WHERE chapter=\(chapter) AND verse=\(verse) ORDER BY position LIMIT 1") { result=Int(sqlite3_column_int($0,0)) }
            guard let result else { throw CorpusError.missing };return result
        }
    }
    func page(_ number: Int) throws -> QuranPage {
        guard (1...604).contains(number) else { throw CorpusError.pageMissing(number) }
        return try read { db in
            var words: [QuranWord] = []
            try query(db, "SELECT id,page,line,chapter,verse,position,kind,glyph,unicode,french FROM words WHERE page=\(number) ORDER BY line,chapter,verse,position") { s in
                words.append(QuranWord(id: text(s,0)!, page: Int(sqlite3_column_int(s,1)), line: Int(sqlite3_column_int(s,2)), chapter: Int(sqlite3_column_int(s,3)), verse: Int(sqlite3_column_int(s,4)), position: Int(sqlite3_column_int(s,5)), kind: text(s,6)!, glyph: text(s,7)!, unicode: text(s,8), french: text(s,9)))
            }
            var lines: [QuranLine] = []
            try query(db, "SELECT number,kind,centered,chapter FROM lines WHERE page=\(number) ORDER BY number") { s in
                let line = Int(sqlite3_column_int(s,0))
                lines.append(QuranLine(number: line, kind: text(s,1)!, centered: sqlite3_column_int(s,2) == 1, chapter: sqlite3_column_type(s,3) == SQLITE_NULL ? nil : Int(sqlite3_column_int(s,3)), words: words.filter { $0.line == line }))
            }
            guard !lines.isEmpty else { throw CorpusError.pageMissing(number) }
            return QuranPage(id: number, lines: lines)
        }
    }
    func search(_ input: String) throws -> [QuranWord] {
        let value = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return [] }
        // The small bootstrap corpus is bounded; full import should use an FTS index.
        return try availablePages().flatMap { try page($0).words }.filter {
            $0.id.hasPrefix(value) || ($0.unicode?.localizedStandardContains(value) ?? false) || ($0.french?.localizedStandardContains(value) ?? false)
        }.prefix(100).map { $0 }
    }
}
