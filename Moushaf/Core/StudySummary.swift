import Foundation

enum JuzStudyStatus:String {
    case memorized="Mémorisé",learning="En cours",fragile="À consolider",unstarted="Non commencé"
}
struct ChapterStudySummary:Identifiable {
    let id:Int
    let total:Int
    let acquired:Int
    let page:Int
    let firstVerse:Int
    let lastReview:Date?
    var fraction:Double {total==0 ? 0 : Double(acquired)/Double(total)}
}
struct JuzStudySummary:Identifiable {
    let id:Int
    let fraction:Double
    let acquiredVerses:Int
    let totalVerses:Int
    let status:JuzStudyStatus
    let chapters:[ChapterStudySummary]
    let lastReview:Date?
    let page:Int
    let reference:String
    var title:String {id==30 ? "Juz 30 · ’Amma" : id==29 ? "Juz 29 · Tabarak" : "Juz \(id)"}
}
struct StudySummary {
    var acquiredVerses=0
    var memorizedPages=0
    var completedJuzs=0
    var quarters=0
    static func divisionLabel(_ count:Int)->String {
        let whole=count/4
        let suffix=["","1 roubou’","1 nisf","3 roubou’"][count%4]
        if whole==0 {return count==0 ? "0 hizb":suffix}
        return "\(whole) hizb"+(suffix.isEmpty ? "":" et "+suffix)
    }
    var juzs:[JuzStudySummary]=[]
    var chapters:[ChapterStudySummary]=[]
    static func build(words:[LearningWord],archive:LearningArchive,now:Date,navigation:QuranNavigation)->StudySummary {
        guard !words.isEmpty else {return .init()}
        let index=StudyWordIndex(archive),known=index.known
        let verseWords=Dictionary(grouping:words,by:{"\($0.chapter):\($0.verse)"})
        let full=Set(verseWords.filter {$0.value.allSatisfy {known.contains($0.id)}}.keys)
        let records=archive.results.filter {$0.profileID==archive.profileID && $0.block != .sabaq}
        var reviewed:[String:Date]=[:]
        for result in records {for word in result.passage.words {reviewed[word.id]=max(reviewed[word.id] ?? .distantPast,result.completed)}}
        let fragile=Set(archive.errors.filter {$0.profileID==archive.profileID && !$0.corrected && $0.recognitionError != true}.map(\.wordID))
        func chapter(_ id:Int,_ portion:[LearningWord])->ChapterStudySummary {
            let verses=Set(portion.map {"\($0.chapter):\($0.verse)"})
            return .init(id:id,total:verses.count,acquired:verses.intersection(full).count,page:portion.first?.page ?? 1,firstVerse:portion.first?.verse ?? 1,lastReview:portion.compactMap {reviewed[$0.id]}.max())
        }
        var result=StudySummary()
        result.acquiredVerses=full.count
        let verseKeys=Set(words.map{$0.chapter*1000+$0.verse}).sorted()
        var quarter=0,valid=verseKeys.count==6236
        for key in verseKeys {
            while quarter+1<ExamDivision.starts.count && key>=ExamDivision.starts[quarter+1] {
                if valid {result.quarters+=1}
                quarter+=1;valid=verseKeys.count==6236
            }
            if !full.contains("\(key/1000):\(key%1000)") {valid=false}
        }
        if valid {result.quarters+=1}
        result.memorizedPages=Dictionary(grouping:words,by:{$0.page}).values.filter {$0.allSatisfy {known.contains($0.id)}}.count
        result.chapters=Dictionary(grouping:words,by:{$0.chapter}).map {chapter($0.key,$0.value)}.sorted {$0.id<$1.id}
        let verseJuz=verseWords.mapValues {portion in let w=portion[0];return navigation.divisions(chapter:w.chapter,verse:w.verse).juz}
        let grouped=Dictionary(grouping:words,by:{verseJuz["\($0.chapter):\($0.verse)"] ?? 1})
        result.juzs=(1...30).compactMap {number in
            guard let portion=grouped[number],let first=portion.first else {return nil}
            let count=portion.filter {known.contains($0.id)}.count
            let fraction=Double(count)/Double(max(1,portion.count))
            let risk=portion.contains {word in
                guard known.contains(word.id) else {return false}
                let last=index.latest[word.id]
                return fragile.contains(word.id) || last?.grade == .difficult || last?.grade == .forgotten || (last?.due ?? .distantFuture)<Calendar.current.startOfDay(for:now)
            }
            let status:JuzStudyStatus=count==0 ? .unstarted : risk ? .fragile : fraction>=1 ? .memorized : .learning
            let chapterGroups=Dictionary(grouping:portion,by:{$0.chapter}).map {chapter($0.key,$0.value)}.sorted {$0.id<$1.id}
            let verses=Set(portion.map {"\($0.chapter):\($0.verse)"})
            return .init(id:number,fraction:fraction,acquiredVerses:verses.intersection(full).count,totalVerses:verses.count,status:status,chapters:chapterGroups,lastReview:portion.compactMap {reviewed[$0.id]}.max(),page:first.page,reference:"\(first.chapter):\(first.verse)")
        }
        result.completedJuzs=result.juzs.filter {$0.fraction>=1}.count
        return result
    }
}
