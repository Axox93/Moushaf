import Foundation

enum VerifiedVoiceWords {
    private struct Map:Decodable { let words:[String:String] }
    static let words:[String:String] = {
        guard let url=Bundle.main.url(forResource:"voice-word-map",withExtension:"json",subdirectory:"Library"),let data=try? Data(contentsOf:url),let map=try? JSONDecoder().decode(Map.self,from:data) else { return [:] }
        return map.words
    }()
}

