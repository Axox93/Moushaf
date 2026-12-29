import SwiftUI

struct WakePreference:View {
    @AppStorage("keepReading.v1") private var on=true
    var body:some View {Toggle("Maintenir l’écran allumé pendant la lecture",isOn:$on)}
}
@MainActor final class ReadingWake {
    static let shared=ReadingWake()
    private var owners=Set<UUID>()
    private var saved=false
    func update(_ id:UUID,_ enable:Bool){
        if enable {
            if owners.isEmpty {saved=UIApplication.shared.isIdleTimerDisabled}
            owners.insert(id);UIApplication.shared.isIdleTimerDisabled=true
        }else if owners.remove(id) != nil && owners.isEmpty {UIApplication.shared.isIdleTimerDisabled=saved}
    }
}
private struct KeepReading:ViewModifier {
    @AppStorage("keepReading.v1") private var on=true
    @Environment(\.scenePhase) private var phase
    @State private var key=UUID()
    func body(content:Content)->some View {
        content.onAppear{ReadingWake.shared.update(key,on && phase == .active)}
            .onChange(of:on){ReadingWake.shared.update(key,on && phase == .active)}
            .onChange(of:phase){ReadingWake.shared.update(key,on && phase == .active)}
            .onDisappear{ReadingWake.shared.update(key,false)}
    }
}
extension View {func keepReading()->some View {modifier(KeepReading())}}

struct GoalFinish {
    let date:Date
    let pages:Int
    let sessions:Int
    let percent:Int
    static func calculate(config:LearningConfiguration,candidates:[LearningWord],known:Set<String>,clock:LearningClock,skipToday:Bool,overrides:[String:LearningDayType]=[:])->Self?{
        guard !candidates.isEmpty else{return nil}
        let remaining=candidates.filter{!known.contains($0.id)}
        let refs=Set(candidates.map{"\($0.chapter):\($0.verse)"})
        let pending=Set(remaining.map{"\($0.chapter):\($0.verse)"})
        let percent=100*(refs.count-pending.count)/refs.count
        let pages=Set(remaining.map(\.page)).count
        let today=clock.day(clock.now())
        if remaining.isEmpty {return .init(date:today,pages:0,sessions:0,percent:100)}
        guard !config.weekdays.isEmpty else{return nil}
        let pageLines=Dictionary(grouping:candidates,by:\.page).mapValues{Set($0.map(\.lineKey)).count}
        var sessions=0,i=0,date=skipToday ? clock.adding(1,to:today):today,blocked=0
        while i<remaining.count {
            let parts=clock.calendar.dateComponents([.year,.month,.day],from:date)
            let type=overrides["\(parts.year ?? 0)-\(parts.month ?? 0)-\(parts.day ?? 0)"] ?? config.dayType
            let lines=config.days?[type.rawValue]?.lines ?? config.dailyLines
            if !config.weekdays.contains(clock.calendar.component(.weekday,from:date)) || type == .busy || lines<=0 {
                blocked+=1;if blocked>366 {return nil}
                date=clock.adding(1,to:date);continue
            }
            blocked=0
            let first=remaining[i]
            var limit=max(1,lines)
            let mode=config.effectiveQuantityMode
            if mode=="Pages" || mode=="Versets" {limit=max(1,Int(config.quantity ?? 1))}
            if mode=="Fraction de page" {
                let count=pageLines[first.page] ?? 1
                limit=max(1,Int(ceil((config.quantity ?? 0.25)*Double(count))))
            }
            var units=Set<String>()
            while i<remaining.count {
                let w=remaining[i]
                let key=mode=="Pages" ? "\(w.page)":mode=="Versets" ? "\(w.chapter):\(w.verse)":w.lineKey
                if !units.contains(key),units.count>=limit {break}
                units.insert(key);i+=1
            }
            if config.finishVerse==true {while i<remaining.count && remaining[i].chapter==remaining[i-1].chapter && remaining[i].verse==remaining[i-1].verse {i+=1}}
            sessions+=1
            if i<remaining.count {date=clock.adding(1,to:date)}
        }
        return .init(date:date,pages:pages,sessions:sessions,percent:percent)
    }
}
struct GoalFinishLabel:View {
    let store:LearningProgramStore
    @State private var estimate:GoalFinish?
    var body:some View {
        VStack(alignment:.leading,spacing:4){
            if let e=estimate {
                if e.pages==0 {Text("Objectif atteint")}
                else {Text("Fin estimée · \(e.date.formatted(.dateTime.day().month(.wide).year().locale(Locale(identifier:"fr_FR"))))").bold()}
                Text("\(e.sessions) séances · \(e.pages) pages restantes · \(e.percent) % acquis")
            }
        }.font(.caption).task(id:"\(store.revision)-\(store.words.count)-\(store.dayKey(store.clock.now()))"){
            guard let config=store.archive.configuration else {estimate=nil;return}
            let words=config.candidateWords(from:store.words,navigation:try? QuranNavigation.bundled())
            let done=store.currentDayPlan.map{!$0.learning.isEmpty && Set($0.learning).isSubset(of:store.learned)} ?? false
            estimate=GoalFinish.calculate(config:config,candidates:words,known:store.learned,clock:store.clock,skipToday:done,overrides:store.archive.dayOverrides)
        }
    }
}
