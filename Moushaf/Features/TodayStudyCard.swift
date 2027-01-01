import SwiftUI

struct DailyTask:Identifiable {
    let title:String
    let icon:String
    let color:Color
    let scope:PlanningScope?
    let block:LearningBlock
    let pending:[LearningWord]
    let count:String
    let complete:Bool
    var id:String {title}
}

@MainActor struct TodayStudyCard:View {
    let store:LearningProgramStore
    let plan:()->Void
    let read:()->Void
    var home=true
    @State private var scope:PlanningScope?
    @State private var destination:StudySessionDestination?
    @State private var recovering=false
    @State private var failure=""
    private var last:String {UserDefaults.standard.string(forKey:"studyResume."+store.archive.profileID.uuidString) ?? ""}
    private var tasks:[DailyTask] {
        let d=store.currentDayPlan
        let now=store.clock.now()
        let completed=store.planningCompleted(on:now,review:true)
        let learned=store.learned
        let byID=Dictionary(store.words.map{($0.id,$0)},uniquingKeysWith:{a,_ in a})
        func task(_ title:String,_ icon:String,_ color:Color,_ kind:PlanningScope,_ block:LearningBlock)->DailyTask {
            let all=(d?.ids(block) ?? []).compactMap{byID[$0]}
            let done=block == .sabaq ? learned:completed
            let groups=Dictionary(grouping:all,by:\.page)
            let n=groups.values.filter{$0.allSatisfy{done.contains($0.id)}}.count
            return DailyTask(title:title,icon:icon,color:color,scope:kind,block:block,pending:all.filter{!done.contains($0.id)},count:all.isEmpty ? "Repos":"\(n) / \(groups.count) p.",complete:n>0 && n==groups.count)
        }
        let recovery=store.archive.recoveryPlan
        let day=recovery?.schedule(store.words,clock:store.clock)
        let rows=(day?.reviews ?? [])+(day?.portions ?? [])
        let firstRecovery=rows.first{$0.words.contains{$0.id==last}} ?? rows.first
        let today=store.clock.day(now)
        let validated=day?.all.filter{unit in unit.words.contains{recovery?.history[$0.id]?.last==today}}.count ?? 0
        let count=recovery==nil ? "Commencer":recovery?.paused==true ? "En pause":rows.isEmpty && validated==0 ? "Repos":"\(validated) / \(validated+rows.count)"
        return [
            task("Apprendre","book",.green,.learning,.sabaq),
            DailyTask(title:"Réapprendre",icon:"arrow.counterclockwise",color:.orange,scope:nil,block:.sabqi,pending:firstRecovery?.words ?? [],count:count,complete:validated>0 && rows.isEmpty),
            task("Réviser","arrow.triangle.2.circlepath",.blue,.review,.manzil),
            task("Acquis récents","clock",.purple,.recent,.sabqi)
        ]
    }
    var body:some View {
        let rows=tasks
        VStack(alignment:.leading,spacing:12) {
            if home {banner(rows)}
            HStack {
                Text(home ? "Ma séance du jour":"Aujourd’hui").font(.system(.title2,design:.serif,weight:.bold))
                Spacer()
                Button(home ? "Programme ›":"Voir la semaine ›"){plan()}.font(.caption.bold())
            }
            VStack(spacing:0) {
                ForEach(rows){item in
                    Button {
                        if let kind=item.scope {if store.archive.configuration==nil {plan()} else {scope=kind}}
                        else {recovering=true}
                    }label:{
                        HStack(spacing:9) {
                            Image(systemName:item.icon).foregroundStyle(item.color).frame(width:30,height:30).background(item.color.opacity(0.1),in:Circle())
                            VStack(alignment:.leading){
                                Text(item.title).font(.subheadline.bold())
                                if item.scope==nil && !home {Text("Hors révisions classiques").font(.caption2).foregroundStyle(.secondary)}
                            }
                            Spacer()
                            Text(item.count).font(.caption.monospacedDigit())
                            if item.complete {Image(systemName:"checkmark.circle.fill").foregroundStyle(.green)}
                            Image(systemName:"chevron.right").font(.caption2)
                        }.frame(minHeight:49).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                    if item.id != rows.last?.id {Divider()}
                }
            }.padding(.horizontal,12).background(Palette.surface,in:RoundedRectangle(cornerRadius:18))
            if !failure.isEmpty {Text(failure).foregroundStyle(.red)}
        }.foregroundStyle(Palette.burgundy)
        .sheet(item:$scope){kind in NavigationStack {
            WeeklyPlanningView(store:store,open:{_ in},scope:kind,inlineReader:true).toolbar{Button("Fermer"){scope=nil}}
        }}
        .navigationDestination(isPresented:$recovering){RecoveryScreen(store:store)}
        .fullScreenCover(item:$destination){session in
            if let first=session.words.first(where:{$0.id==last}) ?? session.words.first {
                ReaderView(initialPage:first.page,initialReference:first.id,studySession:session,recoveryCompletion:session.isRecovery ? {
                    do {try store.validateRecovery(.init(words:session.words))}catch{failure=error.localizedDescription}
                    destination=nil
                }:nil)
            }
        }
    }
    private func banner(_ rows:[DailyTask])->some View {
        let waiting=rows.filter{!$0.pending.isEmpty}
        let resume=waiting.first{$0.pending.contains{$0.id==last}}
        let next=resume ?? waiting.first
        return VStack(alignment:.leading,spacing:6) {
            if let next {
                Text(resume==nil ? "Prochaine séance":"Séance en cours").font(.caption.bold())
                Text(next.title).font(.system(.title,design:.serif,weight:.bold))
                Text(next.count).font(.subheadline)
                Button {
                    destination=StudySessionDestination(words:next.pending,block:next.block,isRecovery:next.scope==nil)
                }label:{Label(resume==nil ? "Commencer":"Reprendre",systemImage:"play.fill").font(.subheadline.bold()).padding(.horizontal,16).padding(.vertical,9).foregroundStyle(Palette.brand).background(Color(red:1,green:0.83,blue:0.54),in:Capsule())}
            } else {
                Text(rows.contains{$0.complete} ? "Bravo, objectif atteint !":store.archive.configuration==nil ? "Créer mon programme":"Jour de repos").font(.system(.title2,design:.serif,weight:.bold))
                if store.archive.configuration==nil {Button("Configurer",action:plan).buttonStyle(.bordered)}
                else {Button("Reprendre ma lecture",action:read).buttonStyle(.bordered)}
            }
        }.padding(18).frame(maxWidth:.infinity,alignment:.leading).foregroundStyle(.white)
            .background{ZStack{Palette.brand;ProgrammeOrnament()}}.clipShape(RoundedRectangle(cornerRadius:20))
    }
}
