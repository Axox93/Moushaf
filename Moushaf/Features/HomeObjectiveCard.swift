import SwiftUI

struct LearningObjectiveSummary {
    let pages:Int
    let totalPages:Int
    let juzs:Int
    let fraction:Double
    let estimatedEnd:Date?

    static func make(configuration:LearningConfiguration,words:[LearningWord],known:Set<String>,clock:LearningClock,navigation:QuranNavigation?,todayCompleted:Bool=false)->Self {
        let target=configuration.candidateWords(from:words,navigation:navigation)
        let pages=Dictionary(grouping:target,by:\.page)
        let completed=pages.values.filter {$0.allSatisfy {known.contains($0.id)}}.count
        let targetIDs=Set(target.map(\.id))
        let juzs=navigation.map {nav in
            Dictionary(grouping:words,by:{nav.divisions(chapter:$0.chapter,verse:$0.verse).juz}).values.filter {group in
                !group.isEmpty && group.allSatisfy {targetIDs.contains($0.id) && known.contains($0.id)}
            }.count
        } ?? 0
        let remaining=target.filter {!known.contains($0.id)}
        let unit=configuration.effectiveQuantityMode
        let count=unit=="Pages" || unit=="Fraction de page" ? Set(remaining.map(\.page)).count : unit=="Versets" ? Set(remaining.map {"\($0.chapter):\($0.verse)"}).count : Set(remaining.map(\.lineKey)).count
        let quantity=unit=="Lignes" ? Double(configuration.dailyLines) : configuration.quantity ?? 1
        var sessions=count==0 ? 0 : Int(ceil(Double(count)/max(0.25,quantity)))
        // Today's completed lesson consumes today's slot; missed dates consume none.
        var date=clock.day(clock.now()),end:Date?=sessions==0 ? date : nil
        if todayCompleted,sessions>0 {date=clock.adding(1,to:date)}
        if !configuration.weekdays.isEmpty,quantity>0 {
            for _ in 0..<50_000 where sessions>0 {
                if configuration.weekdays.contains(clock.calendar.component(.weekday,from:date)) {sessions-=1;if sessions==0 {end=date;break}}
                date=clock.adding(1,to:date)
            }
        }
        return .init(pages:completed,totalPages:pages.count,juzs:juzs,fraction:target.isEmpty ? 0 : Double(target.filter {known.contains($0.id)}.count)/Double(target.count),estimatedEnd:end)
    }
}

@MainActor struct HomeObjectiveCard:View {
    let store:LearningProgramStore
    let open:()->Void
    @State private var summary:LearningObjectiveSummary?
    var body:some View {
        Group {
            if let summary {
                Button(action:open) {
                    VStack(alignment:.leading,spacing:12) {
                        Text(store.goalTitle).font(.system(size:12,weight:.medium)).opacity(0.85)
                        HStack(alignment:.firstTextBaseline) {
                            Text("\(summary.pages)").font(.system(size:25,weight:.bold))
                            Text("/ \(summary.totalPages) pages").font(.system(size:14))
                            Spacer(minLength:4)
                            Text("\(summary.juzs) juz complété\(summary.juzs==1 ? "" : "s")").font(.system(size:11))
                        }
                        GeometryReader {geometry in
                            HStack(spacing:3) {
                                ForEach(0..<30,id:\.self) {i in
                                    RoundedRectangle(cornerRadius:3).fill(.white.opacity(0.14))
                                        .overlay(alignment:.leading) {RoundedRectangle(cornerRadius:3).fill(Color(red:1,green:0.77,blue:0.43)).frame(width:max(0,(geometry.size.width-87)/30)*CGFloat(min(1,max(0,summary.fraction*30-Double(i)))))}
                                }
                            }
                        }.frame(height:18).accessibilityHidden(true)
                        if let end=summary.estimatedEnd,summary.fraction<1 {
                            Text("Fin estimée · \(end.formatted(date:.abbreviated,time:.omitted))").font(.system(size:11)).opacity(0.8)
                        }
                    }.padding(17).foregroundStyle(.white).background(Palette.brand,in:RoundedRectangle(cornerRadius:20))
                }.buttonStyle(.plain).accessibilityIdentifier("home-learning-objective")
            }
        }.task(id:"\(store.revision)-\(store.words.count)-\(store.dayKey(store.clock.now()))") {
            guard let config=store.archive.configuration,!store.words.isEmpty else {summary=nil;return}
            let completed = !store.planningCompleted(on:store.clock.now(),review:false).isEmpty && store.currentDayPlan.map {store.remainingWords(in:$0,block:.sabaq).isEmpty}==true
            summary=LearningObjectiveSummary.make(configuration:config,words:store.words,known:store.learned,clock:store.clock,navigation:try? QuranNavigation.bundled(),todayCompleted:completed)
        }
    }
}
