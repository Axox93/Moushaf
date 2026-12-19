import Foundation

enum FrenchTranslation {
    struct Edition:Decodable { let translator:String;let verses:[String:String] }
    static let edition:Edition? = {
        guard let url=Bundle.main.url(forResource:"french-hamidullah",withExtension:"json",subdirectory:"Library"),let data=try? Data(contentsOf:url) else { return nil }
        return try? JSONDecoder().decode(Edition.self,from:data)
    }()
    static func verse(_ reference:String)->String? { edition?.verses[reference] }
    private struct Words:Decodable { let words:[String:String] }
    private static let words:[String:String] = {
        guard let url=Bundle.main.url(forResource:"french-wbw",withExtension:"json",subdirectory:"Library"),let data=try? Data(contentsOf:url),let edition=try? JSONDecoder().decode(Words.self,from:data) else { return [:] }
        return edition.words
    }()
    static func word(_ id:String)->String? { words[id] }
}
