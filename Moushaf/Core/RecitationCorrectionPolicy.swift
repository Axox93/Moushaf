import Foundation
import Tilawa

/// Correction choices are independent of the Mushaf's printed Tajweed colours.
struct RecitationCorrectionPolicy:Equatable,Sendable {
    static let tajweedKey="voiceTajweedCorrections.v1"
    let vowels:Bool
    let tajweed:Bool
    static func load(_ defaults:UserDefaults = .standard)->Self {
        .init(vowels:defaults.object(forKey:"voicePronunciation.v1") as? Bool ?? true,tajweed:defaults.bool(forKey:tajweedKey))
    }
    static let wordRules:Set<String>=["wrong_word","omitted_word","added_word","skipped_passage"]
    static let vowelRules:Set<String>=["short_vowel","long_vowel"]
    static let tajweedRules:Set<String>=["vowel_length","missing_shadda","tafkheem","ghunna","qalqalah","idgham","ikhfa","iqlab","izhar"]
    var verifierEnabled:Bool {vowels || tajweed}
    var pronunciation:SessionPolicy.Pronunciation? {
        if tajweed {return .all}
        return vowels ? .only(Self.vowelRules.sorted().map {ErrorClass(rawValue:$0)}) : nil
    }
    func allows(_ rule:String)->Bool {
        Self.wordRules.contains(rule) || (vowels && Self.vowelRules.contains(rule)) ||
        (tajweed && (Self.tajweedRules.contains(rule) || rule.hasPrefix("consonant_") || rule.hasPrefix("madd_")))
    }
}
