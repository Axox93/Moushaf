import Foundation

enum FrenchTranslation {
    struct Edition:Decodable { let translator:String;let verses:[String:String] }
    static let edition:Edition? = {
        guard let url=Bundle.main.url(forResource:"french-hamidullah",withExtension:"json",subdirectory:"Library"),let data=try? Data(contentsOf:url) else { return nil }
        return try? JSONDecoder().decode(Edition.self,from:data)
    }()
    static func verse(_ reference:String)->String? { edition?.verses[reference] }
    struct Unit:Decodable,Identifiable {let id:String;let wordIDs:[String];let text:String}
    private struct Words:Decodable { let words:[String:String];let verses:[String:[Unit]] }
    private static let wordEdition:Words? = {
        guard let url=Bundle.main.url(forResource:"french-wbw",withExtension:"json",subdirectory:"Library"),let data=try? Data(contentsOf:url),let edition=try? JSONDecoder().decode(Words.self,from:data) else { return nil }
        return edition
    }()
    static func word(_ id:String)->String? { wordEdition?.words[id] }
    static func units(_ reference:String)->[Unit] {wordEdition?.verses[reference] ?? []}
}
