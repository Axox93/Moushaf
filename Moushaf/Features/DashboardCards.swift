import SwiftUI

extension View {
    func dashboardCard()->some View {
        padding(18).background(Palette.surface,in:RoundedRectangle(cornerRadius:20))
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
    var edit:(()->Void)?=nil
    private var config:LearningConfiguration? {store.archive.configuration}
    var body:some View {
        VStack(alignment:.leading,spacing:14) {
            HStack {
                Text(store.goalTitle).font(.system(.title2,design:.serif,weight:.bold))
                Spacer()
                if let edit {Button(action:edit){Image(systemName:"pencil")}.accessibilityLabel("Modifier mon programme")}
            }
            let count=store.acquiredVerseCount
            HStack {
                ZStack {
                    Circle().stroke(.white.opacity(0.2),lineWidth:6)
                    Circle().trim(from:0,to:Double(count)/6236).stroke(.orange,lineWidth:6).rotationEffect(.degrees(-90))
                    Text(String(format:"%.1f %%",Double(count)/6236*100)).font(.caption.bold())
                }.frame(width:72,height:72)
                VStack(alignment:.leading,spacing:4){
            Text("\(config?.quantityLabel ?? "3 lignes") par séance").font(.body)
            Text(config?.reverseChapters==true ? "Des dernières sourates aux premières" : "Des premières sourates aux dernières").font(.subheadline)

            Text("\(store.acquiredVerseCount) / 6 236 versets acquis").font(.caption.bold()).accessibilityIdentifier("programme-acquired-summary")
            GoalFinishLabel(store:store)
                }.font(.caption)
            }
        }.padding(22).frame(maxWidth:.infinity,alignment:.leading)
            .foregroundStyle(.white)
            .background {ZStack {LinearGradient(colors:AppTheme.shared.name=="Bordeaux" ? [Color(red:0.23,green:0.07,blue:0.18),Color(red:0.43,green:0.15,blue:0.27)] : [Palette.brand,Palette.brand.opacity(0.88)],startPoint:.leading,endPoint:.trailing);ProgrammeOrnament()}}
            .clipShape(RoundedRectangle(cornerRadius:24))
    }
}

@MainActor struct PlanningCard:View {
    let store:LearningProgramStore
    let configure:()->Void
    let show:(PlanningScope)->Void
    private var planned:Bool {store.archive.configuration?.weekdays.contains(store.clock.calendar.component(.weekday,from:store.clock.now())) ?? false}
    var body:some View {
        VStack(alignment:.leading,spacing:14) {
            HStack {
                Label("Mon planning",systemImage:"calendar").font(.system(size:19,weight:.bold,design:.serif)).foregroundStyle(Palette.burgundy)
                Spacer()
                Button(action:{show(.all)}) {HStack(spacing:4) {Text("Voir la semaine");Image(systemName:"chevron.right")}.font(.caption.bold())}
            }
            Divider()
            if store.archive.configuration==nil {Button("Créer mon programme",action:configure)}
            else if !planned {Text("Jour de repos").font(.body)}
            else {
                let plan=store.currentDayPlan
                let learning=plan?.learning ?? [],reviews=plan?.acquired ?? []
                dailyRow(.learning,symbol:"book",ids:learning,remaining:store.today(.sabaq)?.words.map(\.id) ?? [])
                Divider()
                dailyRow(.review,symbol:"arrow.triangle.2.circlepath",ids:reviews,remaining:store.today(.manzil)?.words.map(\.id) ?? [])
                Divider()
                dailyRow(.recent,symbol:"clock",ids:plan?.recent ?? [],remaining:store.today(.sabqi)?.words.map(\.id) ?? [])
            }

        }.dashboardCard()
    }
    private func dailyRow(_ scope:PlanningScope,symbol:String,ids:[String],remaining:[String])->some View {
        let groups=Dictionary(grouping:ids,by:{$0.split(separator:":").prefix(2).joined(separator:":")})
        let pending=Set(remaining),total=groups.count,done=groups.values.filter {$0.allSatisfy {!pending.contains($0)}}.count
        return Button(action:{show(scope)}) {HStack {Label(scope.rawValue,systemImage:symbol).font(.subheadline.bold());Spacer();Text("\(done) / \(total) versets").font(.caption).foregroundStyle(.secondary);Image(systemName:"chevron.right").font(.caption)}}.accessibilityIdentifier(scope == .learning ? "open-learning" : scope == .recent ? "open-recent" : "open-review")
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
