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

// Day boundaries use planningDay, including work reserved for tomorrow.
struct ReviewRotation {
    var start:Date
    let clock:LearningClock
    let duration:Int
    var firstPage=1
    var excluded=Set<String>()
    var restored=[String:Date]()
    var learned=[String:Date]()
    var reviewed=[String:Date]()
    var scheduled=[Date:Set<String>]()
    init(_ archive:LearningArchive,clock:LearningClock){
        self.clock=clock
        let today=clock.day(clock.now())
        duration=max(1,archive.configuration?.reviewCycleDays ?? 7)
        let saved=(archive.dailyPlans ?? []).filter{$0.profileID==archive.profileID && $0.date<=today}.compactMap(\.rotationStart).max()
        let firstPlan=(archive.dailyPlans ?? []).filter{$0.profileID==archive.profileID && $0.rotationStart != nil}.map(\.date).min() ?? today
        let weekday=clock.calendar.component(.weekday,from:today)
        start=saved ?? clock.adding(-min(duration-1,(weekday+5)%7),to:today)
        if let reset=archive.restartAt {
            start=max(start,clock.day(reset))
            firstPage=archive.firstReviewPage ?? 1
        }
        if let plan=archive.recoveryPlan {
            excluded=Set(plan.ids)
            restored=plan.restored
        }
        for result in archive.results where result.profileID==archive.profileID {
            let day=clock.day(result.planningDay)
            if result.block == .sabaq {
                guard result.grade != .forgotten else{continue}
                let acquired=result.wasDeclared && day<=firstPlan ? min(day,clock.adding(-1,to:start)):day
                for w in result.passage.words {learned[w.id]=min(learned[w.id] ?? .distantFuture,acquired)}
            }else if !result.wasDeclared && result.completed >= (archive.restartAt ?? .distantPast) {
                if day>=today {scheduled[day,default:[]].formUnion(result.passage.words.map(\.id))}
                else {for w in result.passage.words {reviewed[w.id]=max(reviewed[w.id] ?? .distantPast,day)}}
            }
        }
    }
    static func ordered(_ words:[LearningWord])->[LearningWord]{
        words.sorted{($0.page,$0.chapter,$0.verse,$0.position)<($1.page,$1.chapter,$1.verse,$1.position)}
    }
    static func milestone(_ age:Int)->Int {
        if age<1 {return 0}
        if age<3 {return 1}
        return age<7 ? 3:age/7*7
    }
    mutating func day(_ date:Date,words:[LearningWord],limit:Int)->(main:[LearningWord],recent:[LearningWord]){
        let d=clock.day(date)
        if d>=clock.adding(duration,to:start) && !learned.contains(where:{
            $0.value<start && (!excluded.contains($0.key) || (restored[$0.key] ?? .distantFuture)<start) && (reviewed[$0.key] ?? .distantPast)<start
        }) {start=d}
        excluded=excluded.filter{(restored[$0] ?? .distantFuture)>=start}
        let done=scheduled[d] ?? []
        var pages=Set<Int>()
        var reachedBookmark=false
        var boundary=start
        var pageEnd=start
        var lastPage:Int?
        let pivot=words.firstIndex{$0.page>=firstPage} ?? 0
        let sequence=Array(words[pivot...])+Array(words[..<pivot])
        var main=[LearningWord](),recent=[LearningWord]()
        var milestones=[Date:Date]()
        for w in sequence {
            guard !excluded.contains(w.id),let since=learned[w.id],since<d else{continue}
            let last=reviewed[w.id] ?? .distantPast
            if since<start {
                // Reviews done out of order before the previous page was reached
                // remain in history but cannot advance tomorrow's bookmark.
                if lastPage != w.page {boundary=pageEnd;lastPage=w.page}
                if last<boundary {reachedBookmark=true}
                if !reachedBookmark {pageEnd=max(pageEnd,last)}
                if reachedBookmark && (pages.contains(w.page) || pages.count<limit) {
                    main.append(w);pages.insert(w.page)
                }
            }else{
                if milestones[since]==nil {
                    let age=clock.calendar.dateComponents([.day],from:since,to:d).day ?? 0
                    milestones[since]=clock.adding(Self.milestone(age),to:since)
                }
                if done.contains(w.id) || last<(milestones[since] ?? since){recent.append(w)}
            }
        }
        for id in done {reviewed[id]=d}
        return (main,recent)
    }
}

@MainActor extension LearningProgramStore {
    func orderedReviews(_ items:[LearningWord],on date:Date)->[LearningWord]{
        let sorted=ReviewRotation.ordered(items)
        let first=archive.firstReviewPage ?? 1
        return sorted.filter{$0.page>=first}+sorted.filter{$0.page<first}
    }
    var reviewDailyPages:Int {
        guard let configuration=archive.configuration else {return 1}
        return max(1,configuration.reviewPagesPerDay ?? ReviewPacing.dailyPages(configuration:configuration,words:words,index:reviewWordIndex,clock:clock))
    }
}
