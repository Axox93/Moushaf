import Foundation

enum StudyDateLabel {
    static func date(_ date:Date,now:Date,calendar:Calendar)->String {
        var style=Date.FormatStyle(locale:Locale(identifier:"fr_FR"),calendar:calendar).weekday(.abbreviated).day().month(.abbreviated)
        if calendar.component(.year,from:date) != calendar.component(.year,from:now) {style=style.year()}
        return date.formatted(style)
    }
    static func action(_ action:String,date:Date?,now:Date,calendar:Calendar)->String {
        guard let date else {return action}
        return calendar.isDate(date,inSameDayAs:now) ? action+" aujourd’hui" : action+" · "+Self.date(date,now:now,calendar:calendar)
    }
}

struct ReaderStudyStatus {
    var learned=false
    var due=false
    var reviewedToday=false
    var last:Date?
    var nextLearning:Date?
    var nextReview:Date?
    func label(reviewContext:Bool,now:Date,calendar:Calendar)->String {
        if reviewedToday {return "Révisée aujourd’hui"}
        if due || reviewContext {return StudyDateLabel.action("À réviser",date:nextReview,now:now,calendar:calendar)}
        if learned {
            guard let nextReview else {return "Apprentissage terminé"}
            return "Apprentissage terminé · révision "+(calendar.isDate(nextReview,inSameDayAs:now) ? "aujourd’hui" : StudyDateLabel.date(nextReview,now:now,calendar:calendar))
        }
        return StudyDateLabel.action("À apprendre",date:nextLearning,now:now,calendar:calendar)
    }
}

@MainActor extension LearningProgramStore {
    /// Reuse the same non-mutating monthly preview as the planning screen. A
    /// page outside this preview stays undated rather than inventing a session.
    func readerStatus(wordIDs:Set<String>,block:LearningBlock?=nil,scheduledDate:Date?=nil)->ReaderStudyStatus {
        guard !wordIDs.isEmpty else {return .init()}
        let now=clock.now(),day=clock.day(now),index=reviewWordIndex
        let reviews=archive.results.filter {$0.profileID==archive.profileID && !$0.wasDeclared && $0.block != .sabaq}
        let today=Set(reviews.filter {clock.calendar.isDate($0.planningDay,inSameDayAs:now)}.flatMap {$0.passage.words.map(\.id)})
        let last=reviews.filter {$0.passage.words.contains {wordIDs.contains($0.id)}}.map(\.completed).max()
        if readerScheduleCache?.revision != revision || readerScheduleCache?.day != day || readerScheduleCache?.wordCount != words.count {
            readerScheduleCache=(revision,day,words.count,forecast(days:31))
        }
        let planned=(readerScheduleCache?.items ?? []).filter {$0.passage.words.contains {wordIDs.contains($0.id)}}
        var learning=planned.filter {$0.block == .sabaq}.map(\.date).min()
        var review=planned.filter {$0.block != .sabaq}.map(\.date).min()
        if let scheduledDate,clock.day(scheduledDate)>=day,let block {
            if block == .sabaq {learning=scheduledDate} else {review=scheduledDate}
        }
        // Standalone manual study still has a genuine recorded review due date.
        if archive.configuration==nil {review=wordIDs.compactMap {index.known.contains($0) ? index.latest[$0]?.due : nil}.min().map {max(day,clock.day($0))}}
        return .init(learned:wordIDs.isSubset(of:index.known),due:wordIDs.contains {index.known.contains($0) && (index.latest[$0]?.due ?? .distantFuture)<clock.adding(1,to:day)},reviewedToday:wordIDs.isSubset(of:today),last:last,nextLearning:learning,nextReview:review)
    }
}
