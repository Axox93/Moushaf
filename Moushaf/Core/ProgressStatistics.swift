import Foundation

enum ProgressPeriod:String,CaseIterable,Identifiable {
    case day="Jour",week="Semaine",month="Mois",total="Total"
    var id:String {rawValue}
    var component:Calendar.Component {switch self {case .day:.day;case .week:.weekOfYear;case .month:.month;case .total:.year}}
}
struct ProgressBucket:Identifiable {
    let date:Date
    let learned:Int
    let reviews:Int
    var id:Date {date}
}
struct ProgressQuizResult:Codable,Identifiable {
    let id:UUID
    let profileID:UUID
    let date:Date
    let correct:Int
    let total:Int
    let challenge:Bool
    /// Personal challenge against the previous best score, never a simulated opponent.
    let outcome:String
}
struct ProgressStatistics {
    let words:[LearningWord]
    let archive:LearningArchive
    let readingDates:[Date]
    let readPages:Set<Int>
    let now:Date
    var calendar:Calendar = .current
    private var results:[LearningResult] {archive.results.filter {$0.profileID==archive.profileID && $0.completed<=now}}
    private var groups:[String:[LearningWord]] {Dictionary(grouping:words,by:{"\($0.chapter):\($0.verse)"})}
    var learnedIDs:Set<String> {Set(results.filter {$0.block == .sabaq && $0.grade != .forgotten}.flatMap {$0.passage.words.map(\.id)})}
    func completeVerses(_ ids:Set<String>)->Set<String> {Set(groups.filter {!$0.value.isEmpty && $0.value.allSatisfy {ids.contains($0.id)}}.keys)}
    var verses:Set<String> {completeVerses(learnedIDs)}
    var pages:Int {let known=learnedIDs;return Dictionary(grouping:words,by:{$0.page}).values.filter {!$0.isEmpty && $0.allSatisfy {known.contains($0.id)}}.count}
    func completedJuzs(navigation:QuranNavigation)->Int {
        let known=learnedIDs
        return Dictionary(grouping:words,by:{navigation.divisions(chapter:$0.chapter,verse:$0.verse).juz}).values.filter {!$0.isEmpty && $0.allSatisfy {known.contains($0.id)}}.count
    }
    var activeDates:Set<Date> {Set((readingDates+results.filter {!$0.wasDeclared}.map(\.completed)+(archive.recitationPractices ?? []).filter {$0.profileID==archive.profileID && !$0.wordIDs.isEmpty}.map(\.date)).filter {$0<=now}.map {calendar.startOfDay(for:$0)})}
    var streak:Int {
        var date=calendar.startOfDay(for:now),count=0
        if !activeDates.contains(date) {date=calendar.date(byAdding:.day,value:-1,to:date) ?? date}
        while activeDates.contains(date) {count+=1;guard let prior=calendar.date(byAdding:.day,value:-1,to:date) else {break};date=prior}
        return count
    }
    func interval(_ period:ProgressPeriod)->DateInterval {
        if period == .total {let start=(results.map(\.completed)+readingDates).filter {$0<=now}.min() ?? calendar.startOfDay(for:now);return DateInterval(start:calendar.startOfDay(for:start),end:now.addingTimeInterval(1))}
        return calendar.dateInterval(of:period.component,for:now) ?? DateInterval(start:calendar.startOfDay(for:now),duration:86400)
    }
    private func contains(_ date:Date,in interval:DateInterval)->Bool {date>=interval.start && date<interval.end && date<=now}
    /// Credit a verse once, on the day its last missing word was acquired.
    /// Declared pre-existing knowledge contributes to the total, not new learning this period.
    private var wordAcquisitions:[String:(date:Date,declared:Bool)] {
        var acquired:[String:(date:Date,declared:Bool)]=[:]
        for result in results.filter({$0.block == .sabaq && $0.grade != .forgotten}).sorted(by:{$0.completed<$1.completed}) {
            for word in result.passage.words where acquired[word.id]==nil {acquired[word.id]=(result.completed,result.wasDeclared)}
        }
        return acquired
    }
    var acquisitionDates:[String:Date] {
        let acquired=wordAcquisitions
        var dates:[String:Date]=[:]
        for (reference,words) in groups {
            let entries=words.compactMap {acquired[$0.id]}
            guard entries.count==words.count,let date=entries.map(\.date).max(),entries.contains(where:{$0.date==date && !$0.declared}) else {continue}
            dates[reference]=date
        }
        return dates
    }
    func pagesLearned(in period:ProgressPeriod)->Int {
        if period == .total {return pages}
        let acquired=wordAcquisitions,bounds=interval(period)
        return Dictionary(grouping:words,by:{$0.page}).values.filter {page in
            let entries=page.compactMap {acquired[$0.id]}
            guard !page.isEmpty,entries.count==page.count,let date=entries.map(\.date).max() else {return false}
            return contains(date,in:bounds) && entries.contains {$0.date==date && !$0.declared}
        }.count
    }
    func learned(in period:ProgressPeriod)->Int {if period == .total {return verses.count};let bounds=interval(period);return acquisitionDates.values.filter {contains($0,in:bounds)}.count}
    func reviews(in period:ProgressPeriod)->Int {let bounds=interval(period);return results.filter {$0.block != .sabaq && !$0.wasDeclared && contains($0.completed,in:bounds)}.count}
    func buckets(_ period:ProgressPeriod)->[ProgressBucket] {
        let bounds=interval(period),acquisitions=acquisitionDates
        let reviews=results.filter {$0.block != .sabaq && !$0.wasDeclared}
        let unit:Calendar.Component=period == .day ? .hour : period == .total && bounds.duration>86400*366 ? .year : period == .total && bounds.duration>86400*31 ? .month : .day
        var result:[ProgressBucket]=[],cursor=bounds.start
        while cursor<bounds.end,result.count<120 {
            guard let end=calendar.date(byAdding:unit,value:1,to:cursor) else {break}
            let slice=DateInterval(start:cursor,end:end)
            result.append(.init(date:cursor,learned:acquisitions.values.filter {contains($0,in:slice)}.count,reviews:reviews.filter {contains($0.completed,in:slice)}.count))
            cursor=end
        }
        return result
    }
}

@MainActor extension LearningProgramStore {
    func saveQuiz(correct:Int,total:Int,challenge:Bool,id:UUID=UUID()) {
        guard error==nil,total>0,(0...total).contains(correct),!(archive.quizResults ?? []).contains(where:{$0.id==id}) else {return}
        var next=archive
        let previous=(archive.quizResults ?? []).filter {$0.profileID==archive.profileID && $0.challenge && $0.total==total}.map(\.correct).max() ?? 0
        let outcome=challenge ? (correct>previous ? "Victoire" : correct==previous ? "Égalité" : "Défaite") : "Quiz"
        next.quizResults=(next.quizResults ?? [])+[.init(id:id,profileID:archive.profileID,date:clock.now(),correct:correct,total:total,challenge:challenge,outcome:outcome)]
        do {try commit(next)} catch {self.error=error.localizedDescription}
    }
    func toggleProgressGoal(_ id:String) {
        guard error==nil else {return}
        var next=archive,ids=Set(archive.progressGoalIDs ?? ["juz-30"])
        if ids.contains(id) {ids.remove(id)} else {ids.insert(id)}
        next.progressGoalIDs=ids.sorted()
        do {try commit(next)} catch {self.error=error.localizedDescription}
    }
}
