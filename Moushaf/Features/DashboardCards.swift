import SwiftUI

extension View {
    func dashboardCard()->some View {
        padding(18).background(Color.white,in:RoundedRectangle(cornerRadius:20))
            .overlay(RoundedRectangle(cornerRadius:20).stroke(.gray.opacity(0.10)))
            .shadow(color:.black.opacity(0.025),radius:12,y:4)
    }
}

@MainActor struct ProgrammeOrnament:View {
    var body:some View {
        Canvas {context,size in
            let center=CGPoint(x:size.width*0.94,y:size.height*0.5)
            for ring in 0..<3 {
                var path=Path()
                let outerRadius:CGFloat=108+CGFloat(ring)*25
                let innerRadius:CGFloat=62+CGFloat(ring)*19
                for n in 0...24 {
                    let angle=Double(n)*Double.pi/12
                    let radius:CGFloat=n.isMultiple(of:2) ? outerRadius : innerRadius
                    let dx=CGFloat(cos(angle))*radius
                    let dy=CGFloat(sin(angle))*radius
                    let p=CGPoint(x:center.x+dx,y:center.y+dy)
                    if n==0 {path.move(to:p)} else {path.addLine(to:p)}
                }
                context.stroke(path,with:.color(Palette.gold.opacity(0.25)),lineWidth:0.7)
            }
        }.accessibilityHidden(true)
    }
}

@MainActor struct ProgrammeSummaryCard:View {
    let store:LearningProgramStore
    private var config:LearningConfiguration? {store.archive.configuration}
    var body:some View {
        VStack(alignment:.leading,spacing:14) {
            Text(store.goalTitle).font(.system(size:26,weight:.bold,design:.serif))
            Text("\(config?.quantityLabel ?? "3 lignes") par séance").font(.body)
            Text(config?.reverseChapters==true ? "Des dernières sourates aux premières" : "Des premières sourates aux dernières").font(.subheadline)
            ProgressView(value:Double(store.acquiredVerseCount),total:6236).tint(Color(red:1,green:0.76,blue:0.44))
            Text("\(store.acquiredVerseCount) / 6 236 versets acquis").font(.caption.bold()).accessibilityIdentifier("programme-acquired-summary")
        }.padding(22).frame(maxWidth:.infinity,alignment:.leading)
            .foregroundStyle(.white)
            .background {ZStack {LinearGradient(colors:[Color(red:0.23,green:0.07,blue:0.18),Color(red:0.43,green:0.15,blue:0.27)],startPoint:.leading,endPoint:.trailing);ProgrammeOrnament()}}
            .clipShape(RoundedRectangle(cornerRadius:24))
    }
}

@MainActor struct PlanningCard:View {
    let store:LearningProgramStore
    let openDay:()->Void
    let openWeek:()->Void
    private var planned:Bool {store.archive.configuration?.weekdays.contains(store.clock.calendar.component(.weekday,from:store.clock.now())) ?? false}
    var body:some View {
        VStack(alignment:.leading,spacing:14) {
            HStack {
                Label("Mon planning",systemImage:"calendar").font(.system(size:19,weight:.bold,design:.serif)).foregroundStyle(Palette.burgundy)
                Spacer()
                Button(action:openWeek) {HStack(spacing:4) {Text("Voir la semaine");Image(systemName:"chevron.right")}.font(.caption.bold())}
            }
            Divider()
            if store.archive.configuration==nil {Button("Créer mon programme",action:openDay)}
            else if !planned {Text("Jour de repos").font(.body)}
            else {Button(action:openDay) {HStack {Text(store.today(.sabaq)?.label ?? "Mes révisions du jour").multilineTextAlignment(.leading);Spacer();Image(systemName:"chevron.right")}}}
        }.dashboardCard()
    }
}

@MainActor extension LearningProgramStore {
    var acquiredVerseCount:Int {
        let known=learned
        return Dictionary(grouping:words,by:{"\($0.chapter):\($0.verse)"}).values.filter {!$0.isEmpty && $0.allSatisfy {known.contains($0.id)}}.count
    }
    var goalTitle:String {
        guard let c=archive.configuration else {return "Mon programme"}
        if c.juz==30 {return "Juz ’Amma"};if c.juz==29 {return "Juz Tabarak"}
        if let chapter=c.chapter {return ChapterNames.name(chapter)}
        if let chapters=c.selectedChapters,!chapters.isEmpty {return chapters.count==1 ? ChapterNames.name(chapters[0]) : "Mes sourates"}
        if let juzs=c.selectedJuzs,!juzs.isEmpty {return "Mes juz"}
        return c.startPage==1 && c.endPage==604 ? "Coran entier" : "Mon passage"
    }
    var reviewCycleLabel:String {
        let days=archive.configuration?.reviewCycleDays ?? 7
        if days%30==0 {return "\(days/30) mois"}
        if days%7==0 {return "\(days/7) semaine\(days==7 ? "" : "s")"}
        return "\(days) jour\(days==1 ? "" : "s")"
    }
}
