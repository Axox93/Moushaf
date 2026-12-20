import Foundation

enum LearningExerciseKind:String,CaseIterable,Identifiable {
    case next="Retrouver la suite",previous="Verset précédent",complete="Compléter des mots",random="Passage aléatoire",chain="Enchaînement"
    var id:String { rawValue }
}
struct LearningExercise {
    let passage:LearningPassage
    let cueReference:String?
    let mask:Double
    /// Only complete, already acquired verses are eligible. No exercise can
    /// silently add unknown words to the reader's memorized corpus.
    static func choices(kind:LearningExerciseKind,words:[LearningWord],learned:Set<String>)->[LearningExercise] {
        let groups=Dictionary(grouping:words,by:{ "\($0.chapter):\($0.verse)" })
        let complete=Set(groups.filter { !$0.value.isEmpty && $0.value.allSatisfy { learned.contains($0.id) } }.map(\.key))
        let ordered=groups.values.compactMap { $0.first }.sorted { ($0.chapter,$0.verse)<($1.chapter,$1.verse) }
        var result:[LearningExercise]=[]
        for (index,first) in ordered.enumerated() {
            let reference="\(first.chapter):\(first.verse)"
            guard complete.contains(reference),let target=groups[reference] else { continue }
            let previous=index>0 ? ordered[index-1] : nil
            let next=index+1<ordered.count ? ordered[index+1] : nil
            switch kind {
            case .next:
                guard let previous,previous.chapter==first.chapter else { continue }
                result.append(.init(passage:.init(words:target),cueReference:"\(previous.chapter):\(previous.verse)",mask:100))
            case .previous:
                guard let next,next.chapter==first.chapter else { continue }
                result.append(.init(passage:.init(words:target),cueReference:"\(next.chapter):\(next.verse)",mask:100))
            case .chain:
                guard let next,next.chapter==first.chapter,let following=groups["\(next.chapter):\(next.verse)"],complete.contains("\(next.chapter):\(next.verse)") else { continue }
                result.append(.init(passage:.init(words:target+following),cueReference:nil,mask:100))
            case .complete,.random:
                result.append(.init(passage:.init(words:target),cueReference:nil,mask:kind == .complete ? 50 : 100))
            }
        }
        return result
    }
}
