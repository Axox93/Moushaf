import Foundation

enum PageMastery:String,CaseIterable {
    case unstarted="Non apprise",again="À retravailler",fragile="Encore fragile",good="Bien maîtrisée",perfect="Parfaitement maîtrisée"
}
struct PageStudyRecord:Identifiable {
    let id:Int
    let status:PageMastery
    let knownWords:Int
    let totalWords:Int
    let history:[LearningResult]
    var fraction:Double {Double(knownWords)/Double(max(1,totalWords))}
}
/// Built once per archive revision; the 604-cell view never scans the corpus per cell.
struct PageMasteryStatistics {
    let juzPages:[Int:Set<Int>]
    let pages:[PageStudyRecord]
    let results:[LearningResult]
    private let counts:[Date:Int]
    private let calendar:Calendar
    init(words:[LearningWord],archive:LearningArchive,calendar:Calendar = .current) {
        self.calendar=calendar
        var divisions=[Int:Set<Int>]()
        if let navigation=try? QuranNavigation.bundled() {
            var previous=""
            for word in words {
                let key="\(word.page)-\(word.chapter)-\(word.verse)"
                if key==previous {continue}
                previous=key
                divisions[navigation.divisions(chapter:word.chapter,verse:word.verse).juz,default:[]].insert(word.page)
            }
        }
        juzPages=divisions
        let index=StudyWordIndex(archive)
        results=archive.results.filter {$0.profileID==archive.profileID && !$0.wasDeclared}.sorted {$0.completed>$1.completed}
        counts=Dictionary(grouping:results,by:{calendar.startOfDay(for:$0.planningDay)}).mapValues(\.count)
        let byPage=Dictionary(grouping:words,by:\.page)
        var history:[Int:[LearningResult]]=[:]
        for result in results {for page in Set(result.passage.words.map(\.page)) {history[page,default:[]].append(result)}}
        let faults=Set(archive.errors.filter {$0.profileID==archive.profileID && !$0.corrected && $0.recognitionError != true}.map(\.wordID))
        pages=(1...604).map {page in
            let portion=byPage[page] ?? [],known=portion.filter {index.known.contains($0.id)}.count
            let latest=portion.compactMap {index.latest[$0.id]}
            let evaluated=portion.filter {index.known.contains($0.id) || index.latest[$0.id] != nil}.count
            let status:PageMastery
            if latest.contains(where:{$0.grade == .forgotten}) {status = .again}
            else if evaluated==0 {status = .unstarted}
            else if evaluated<portion.count || latest.contains(where:{$0.grade == .difficult}) || portion.contains(where:{faults.contains($0.id)}) {status = .fragile}
            else if !latest.isEmpty && latest.count==portion.count && latest.allSatisfy({$0.grade == .mastered && !$0.wasDeclared}) {status = .perfect}
            else {status = .good}
            return .init(id:page,status:status,knownWords:known,totalWords:portion.count,history:history[page] ?? [])
        }
    }
    func count(on date:Date)->Int {counts[calendar.startOfDay(for:date)] ?? 0}
    func sessions(on date:Date,calendar:Calendar = .current)->[LearningResult] {results.filter {calendar.isDate($0.planningDay,inSameDayAs:date)}}
    func activeDays(in month:Date,calendar:Calendar = .current)->Set<Date> {
        guard let interval=calendar.dateInterval(of:.month,for:month) else {return []}
        return Set(results.filter {interval.contains($0.completed)}.map {calendar.startOfDay(for:$0.completed)})
    }
}
