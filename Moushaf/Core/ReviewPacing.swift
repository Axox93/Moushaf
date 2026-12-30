import Foundation

enum ReviewPacing {
    static func dailyPages(configuration:LearningConfiguration,words:[LearningWord],index:StudyWordIndex,clock:LearningClock)->Int {
        let cycle=max(1,min(365,configuration.reviewCycleDays ?? 7))
        let sessions=(0..<cycle).filter {configuration.weekdays.contains(clock.calendar.component(.weekday,from:clock.adding($0,to:clock.now())))}.count
        let pages=Set(words.filter {index.known.contains($0.id)}.map(\.page)).count
        return max(1,Int(ceil(Double(pages)/Double(max(1,sessions)))))
    }
    // Sort adjacent runs by the earliest deadline in each run, preserving Mushaf order inside it.
    static func grouped(_ words:[LearningWord],deadlines:[Int:Date])->[LearningWord]{
        let pages=Dictionary(grouping:words,by:\.page)
        var runs=[(start:Int,last:Int,due:Date)]()
        for p in pages.keys.sorted(){
            let due=deadlines[p] ?? .distantFuture
            if let prev=runs.last,prev.last+1==p {
                runs[runs.count-1]=(prev.start,p,min(prev.due,due))
            } else {runs.append((p,p,due))}
        }
        let sorted=runs.sorted{$0.due==$1.due ? $0.start<$1.start:$0.due<$1.due}
        return sorted.flatMap{run in (run.start...run.last).flatMap{p in
            (pages[p] ?? []).sorted{($0.chapter,$0.verse,$0.position)<($1.chapter,$1.verse,$1.position)}
        }}
    }
    static func select(words:[LearningWord],index:StudyWordIndex,date:Date,clock:LearningClock,limit:Int,done:Set<String>,excluded:Set<String>=[],carry:[String]=[])->[LearningWord] {
        let completedPages=Set(words.filter {done.contains($0.id)}.map(\.page))
        let due=index.dueWords(words,before:clock.adding(1,to:date)).filter {!done.contains($0.id) && !excluded.contains($0.id)}
        let groups=Dictionary(grouping:due,by:\.page)
        let priority=Dictionary(carry.enumerated().map {($0.element,$0.offset)},uniquingKeysWith:min)
        let deadlines=groups.mapValues {group in group.compactMap{index.latest[$0.id]?.due}.min().map{clock.day($0)} ?? .distantFuture}
        let pages=groups.keys.sorted {a,b in
            let x=groups[a] ?? [],y=groups[b] ?? []
            let cx=x.compactMap {priority[$0.id]}.min() ?? Int.max,cy=y.compactMap {priority[$0.id]}.min() ?? Int.max
            if cx != cy {return cx<cy}
            let da=deadlines[a] ?? .distantFuture,db=deadlines[b] ?? .distantFuture
            if da != db {return da<db}
            let dx=x.compactMap {index.latest[$0.id]?.completed}.min() ?? .distantPast,dy=y.compactMap {index.latest[$0.id]?.completed}.min() ?? .distantPast
            return dx==dy ? a<b : dx<dy
        }
        var selected=completedPages,result:[LearningWord]=[]
        for page in pages {
            if !selected.contains(page),selected.count>=max(1,limit) {continue}
            selected.insert(page);result += groups[page] ?? []
        }
        return grouped(result,deadlines:deadlines)
    }
}

@MainActor extension LearningProgramStore {
    func orderedReviews(_ items:[LearningWord],on date:Date)->[LearningWord]{
        guard !items.isEmpty else {return []}
        let start=clock.day(date),ids=Set(items.map(\.id))
        var seen=Set<String>(),deadlines=[Int:Date]()
        // Freeze order for the day even after a validation changes the next deadline.
        let prior=archive.results.filter{$0.profileID==archive.profileID && $0.completed<start}.sorted{$0.completed>$1.completed}
        for r in prior {
            for w in r.passage.words where ids.contains(w.id) && seen.insert(w.id).inserted {
                deadlines[w.page]=min(deadlines[w.page] ?? .distantFuture,r.due)
            }
            if seen.count==ids.count {break}
        }
        return ReviewPacing.grouped(items,deadlines:deadlines.mapValues{clock.day($0)})
    }
    var reviewDailyPages:Int {
        guard let configuration=archive.configuration else {return 1}
        return max(1,configuration.reviewPagesPerDay ?? ReviewPacing.dailyPages(configuration:configuration,words:words,index:reviewWordIndex,clock:clock))
    }
    func pacedReviewWords(on date:Date,excluded:Set<String>=[])->[LearningWord] {
        guard let configuration=archive.configuration,configuration.weekdays.contains(clock.calendar.component(.weekday,from:date)) else {return []}
        let previous=(archive.dailyPlans ?? []).filter {$0.profileID==archive.profileID && $0.date<clock.day(date) && $0.schedulerVersion==2}.max {$0.date<$1.date}
        let carry:[String]=previous.map {plan -> [String] in
            let completed=planningCompleted(on:plan.date,review:true)
            return (plan.recent+plan.acquired).filter {!completed.contains($0)}
        } ?? []
        return ReviewPacing.select(words:words,index:reviewWordIndex,date:date,clock:clock,limit:reviewLimit(on:date),done:planningCompleted(on:date,review:true),excluded:excluded,carry:carry)
    }
}
