import Foundation

struct RecoveryPlan:Codable {
    enum Scope:String,Codable,CaseIterable {
        case pages="Pages",surahs="Sourates",verses="Versets",juz="Juz",hizb="Hizb",half="Nisf",quarter="Roubou’",custom="Sélection libre"
        var quarters:Int {switch self {case .juz:8;case .hizb:4;case .half:2;case .quarter:1;default:0}}
    }
    var scope=Scope.pages
    var from=1,to=1,verse=1,endVerse=1
    var custom=""
    var reverse=false,paused=false
    var weekdays=Set(1...7)
    var quota=2
    var ids=[String]()
    var history=[String:[Date]]()
    var restored=[String:Date]()
    static let steps=[0,1,2,4,7,14]

    func selection(_ words:[LearningWord])->[LearningWord] {
        let pages=Set(custom.split(whereSeparator:{!$0.isNumber}).compactMap{Int($0)})
        let range=scope.quarters>0 ? ExamDivision.range(from,quarters:scope.quarters):0..<0
        return words.filter {w in
            switch scope {
            case .custom:return pages.contains(w.page)
            case .pages:return w.page>=from && w.page<=to
            case .surahs:return w.chapter>=from && w.chapter<=to
            case .verses:return (w.chapter,w.verse)>=(from,verse) && (w.chapter,w.verse)<=(to,endVerse)
            default:return range.contains(w.chapter*1000+w.verse)
            }
        }.sorted {a,b in
            if a.chapter != b.chapter {return reverse ? a.chapter>b.chapter:a.chapter<b.chapter}
            return (a.verse,a.position)<(b.verse,b.position)
        }
    }

    struct Today {
        var all=[LearningPassage]()
        var portions=[LearningPassage]()
        var reviews=[LearningPassage]()
        var finish:Date?
        var total=0,completed=0
    }

    func schedule(_ words:[LearningWord],clock:LearningClock)->Today {
        let d=clock.day(clock.now())
        let byID=Dictionary(words.map{($0.id,$0)},uniquingKeysWith:{a,_ in a})
        var state=Today()
        var groups=[Int:[LearningWord]](),order=[Int]()
        for id in ids {
            guard let w=byID[id] else{continue}
            let key=w.page*2+(quota==0 && w.line>7 ? 1:0)
            if groups[key]==nil {order.append(key)}
            groups[key,default:[]].append(w)
        }
        let active = !paused && weekdays.contains(clock.calendar.component(.weekday,from:d))
        let limit=max(1,quota)
        var remaining=0,todayCount=0
        for key in order {
            guard let unit=groups[key] else{continue}
            state.all.append(.init(words:unit))
            state.total+=1
            let pending=unit.filter{history[$0.id]?.isEmpty != false}
            if pending.isEmpty {state.completed+=1}
            if unit.contains(where:{history[$0.id]?.first==d}) {todayCount+=1}
            if !pending.isEmpty {
                remaining+=1
                if active && state.portions.count+todayCount<limit {state.portions.append(.init(words:pending))}
            }
            let due=unit.filter {w in
                guard let dates=history[w.id],let first=dates.first,dates.count<Self.steps.count,dates.last != d else{return false}
                return clock.adding(Self.steps[dates.count],to:first)<=d
            }
            if active && !due.isEmpty {state.reviews.append(.init(words:due))}
        }
        remaining-=state.portions.count
        if !paused && !weekdays.isEmpty {
            var end=d
            while remaining>0 && !weekdays.isDisjoint(with:1...7) {
                let next=clock.adding(1,to:end)
                guard next>end else{break}
                end=next
                if weekdays.contains(clock.calendar.component(.weekday,from:end)){remaining-=limit}
            }
            if state.completed<state.total {state.finish=end}
        }
        return state
    }
}

@MainActor extension LearningProgramStore {
    func saveRecovery(_ plan:RecoveryPlan)throws {
        var next=archive
        next.recoveryPlan=plan
        let held=Set(plan.ids),profile=next.profileID,now=clock.day(clock.now())
        var plans=next.dailyPlans ?? []
        for i in plans.indices where plans[i].profileID==profile && plans[i].date>=now {
            let item=plans[i]
            plans[i]=DailyStudyPlan(profileID:profile,date:item.date,learning:item.learning.filter{!held.contains($0)},recent:item.recent.filter{!held.contains($0)},acquired:item.acquired.filter{!held.contains($0)},schedulerVersion:item.schedulerVersion,rotationStart:item.rotationStart)
        }
        next.dailyPlans=plans
        try commit(next)
        ensureCurrentDayPlan(refreshReview:true)
    }
    func stopRecovery()throws {
        var next=archive
        next.recoveryPlan=nil
        try commit(next)
        ensureCurrentDayPlan(refreshReview:true)
    }
    func validateRecovery(_ passage:LearningPassage)throws {
        guard var plan=archive.recoveryPlan,!plan.paused else{return}
        let today=clock.day(clock.now())
        let due=plan.schedule(words,clock:clock)
        guard (due.portions+due.reviews).contains(passage) else{return}
        var next=archive
        let known=learned
        var newWords=[LearningWord]()
        for w in passage.words {
            plan.history[w.id,default:[]].append(today)
            if plan.history[w.id]?.count==RecoveryPlan.steps.count {
                plan.restored[w.id]=today
                if !known.contains(w.id){newWords.append(w)}
            }
        }
        if !newWords.isEmpty {
            let item=LearningResult(id:UUID(),profileID:next.profileID,passage:.init(words:newWords),block:.sabaq,grade:.correct,completed:clock.now(),due:clock.adding(7,to:today),interval:7,activeSeconds:0,hints:[],note:"Réapprentissage terminé",declared:true)
            next.results.append(item)
        }
        next.recoveryPlan=plan
        try commit(next)
    }
    func restartReviews(page:Int)throws {
        var next=archive
        next.restartAt=clock.now()
        next.firstReviewPage=page
        let now=clock.day(clock.now())
        let profile=next.profileID
        next.dailyPlans=next.dailyPlans?.filter{$0.profileID != profile || $0.date<=now}
        try commit(next)
        ensureCurrentDayPlan(refreshReview:true)
    }
}
