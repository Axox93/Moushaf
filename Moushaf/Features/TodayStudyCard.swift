import SwiftUI

@MainActor struct TodayStudyCard:View {
    let store:LearningProgramStore
    let plan:()->Void
    let read:()->Void
    @State private var scope:PlanningScope?
    @State private var preview=""
    var body:some View {
        let now=store.clock.now()
        let today=store.archive.dailyPlans?.last {$0.profileID==store.archive.profileID && store.clock.calendar.isDate($0.date,inSameDayAs:now)}
        let learn=Set(today?.learning ?? [])
        let recent=Set(today?.recent ?? [])
        let review=recent.union(today?.acquired ?? [])
        let learned=store.planningCompleted(on:now,review:false)
        let revised=store.planningCompleted(on:now,review:true)
        VStack(alignment:.leading,spacing:10) {
            Button(action:plan) {Label("Ma séance du jour",systemImage:"calendar").font(.system(.headline,design:.serif))}
            HStack(spacing:8) {
                Button{scope = .recent}label:{
                    Label("Acquis récents · \(recent.subtracting(revised).isEmpty ? "à jour":"à revoir")",systemImage:"clock").frame(maxWidth:.infinity,minHeight:52).background(Palette.burgundy.opacity(0.06),in:RoundedRectangle(cornerRadius:12))
                }
                NavigationLink{RecoveryScreen(store:store)}label:{
                    Label("Réapprentissage",systemImage:"arrow.counterclockwise").frame(maxWidth:.infinity,minHeight:52).background(Color.purple.opacity(0.09),in:RoundedRectangle(cornerRadius:12))
                }
            }.font(.caption.bold())
            if store.archive.configuration == nil {
                Button("Créer mon programme",action:plan).buttonStyle(StudyPrimaryButton())
            } else if learn.isEmpty && review.isEmpty {
                Label("Jour de repos",systemImage:"moon").font(.headline)
                if !preview.isEmpty {Text(preview).font(.caption)}
                Button("Révision libre",action:read).buttonStyle(StudyPrimaryButton())
                    .task(id:store.dayKey(now)) {
                        let future=store.forecast(days:8).filter {$0.date > store.clock.day(now) && !store.clock.calendar.isDate($0.date,inSameDayAs:now)}
                        guard let date=future.first?.date else {preview="";return}
                        let next=future.filter {$0.date==date}
                        let a=Set(next.filter {$0.block == .sabaq}.flatMap {$0.passage.words.map(\.page)})
                        let b=Set(next.filter {$0.block != .sabaq}.flatMap {$0.passage.words.map(\.page)})
                        preview="\(date.formatted(.dateTime.weekday(.wide).day().month())) · \(a.count) p. à apprendre et \(b.count) à réviser"
                    }
            } else {
                if today != nil {
                    HStack(spacing:8){
                    row("Apprentissage","book",learn,learned,review:false)
                    row("Révision","arrow.triangle.2.circlepath",review.subtracting(recent),revised,review:true)
                    }
                }
            if store.archive.recoveryPlan==nil && learn.isSubset(of:learned) && review.isSubset(of:revised) {
                Label("Objectif atteint",systemImage:"checkmark.circle").font(.headline)
                Text("Toutes tes séances sont terminées").font(.caption)
                NavigationLink {MemoryTestSetup(store:store)} label:{Label("Tester ma mémoire",systemImage:"brain")}.buttonStyle(StudyPrimaryButton())
            }
            }
        }.dashboardCard()
        .sheet(item:$scope){kind in
            NavigationStack {
                WeeklyPlanningView(store:store,open:{_ in},scope:kind,inlineReader:true)
                    .toolbar{Button("Fermer"){scope=nil}}
            }
        }
    }
    private func row(_ title:String,_ icon:String,_ ids:Set<String>,_ done:Set<String>,review:Bool)->some View {
        let pages=Dictionary(grouping:store.words.filter {ids.contains($0.id)},by:\.page)
        let count=pages.values.filter {$0.allSatisfy {done.contains($0.id)}}.count
        let complete = !ids.isEmpty && ids.isSubset(of:done)
        return Button {
            scope=review ? .review:.learning
        } label: {
            VStack(alignment:.leading,spacing:6){
                HStack{
                    Image(systemName:icon)
                    Spacer()
                    Image(systemName:complete ? "checkmark.circle.fill":"play.circle.fill").foregroundStyle(complete ? Color.green:Palette.brand)
                }.font(.title3)
                Text(title).font(.system(.headline,design:.serif)).lineLimit(1).minimumScaleFactor(0.65)
                Text(ids.isEmpty ? "Repos":"\(count)/\(pages.count) pages").font(.caption)
                ProgressView(value:Double(count)/Double(max(1,pages.count))).tint(review ? Color.orange:Palette.brand)
            }.frame(maxWidth:.infinity).padding(10).background((review ? Color.orange:Palette.brand).opacity(0.10),in:RoundedRectangle(cornerRadius:13)).contentShape(Rectangle())
        }.buttonStyle(.plain)
        .accessibilityIdentifier(review ? "today-review" : "today-learning")
    }
}
