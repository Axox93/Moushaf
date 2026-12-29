import SwiftUI

@MainActor struct TodayStudyCard:View {
    let store:LearningProgramStore
    let plan:()->Void
    let read:()->Void
    @State private var session:StudySessionDestination?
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
            } else if learn.isSubset(of:learned) && review.isSubset(of:revised) {
                Label("Objectif atteint",systemImage:"checkmark.circle").font(.headline)
                Text("Toutes tes séances sont terminées").font(.caption)
                NavigationLink {MemoryTestSetup(store:store)} label:{Label("Tester ma mémoire",systemImage:"brain")}.buttonStyle(StudyPrimaryButton())
            } else {
                if let today {
                    row("Continuer mon apprentissage","book",learn,learned,plan:today,review:false)
                    row("Continuer ma révision","arrow.triangle.2.circlepath",review,revised,plan:today,review:true)
                }
            }
        }.dashboardCard()
        .fullScreenCover(item:$session) {target in if let first=target.words.first {ReaderView(initialPage:first.page,initialReference:first.id,studySession:target)}}
    }
    private func row(_ title:String,_ icon:String,_ ids:Set<String>,_ done:Set<String>,plan day:DailyStudyPlan,review:Bool)->some View {
        let pages=Dictionary(grouping:store.words.filter {ids.contains($0.id)},by:\.page)
        let count=pages.values.filter {$0.allSatisfy {done.contains($0.id)}}.count
        let complete = !ids.isEmpty && ids.isSubset(of:done)
        return Button {
            guard let next=day.nextSession(review:review,completed:done) else {return}
            let remaining=day.pendingWords(review:review,completed:review ? []:done,words:store.words)
            let words=review ? store.orderedReviews(remaining,on:day.date).filter{!done.contains($0.id)}:remaining
            if words.isEmpty {plan()} else {session = .init(words:words,block:review && !day.acquired.isEmpty ? .manzil:next.block,scheduledDate:day.date)}
        } label: {
            HStack(spacing:8) {
            Image(systemName:icon).foregroundStyle(Palette.brand).frame(width:30,height:30).background(Palette.brand.opacity(0.08),in:Circle())
            VStack(spacing:3) {
                HStack {Text(complete ? (review ? "Révision terminée" : "Apprentissage terminé") : ids.isEmpty ? (review ? "Aucune révision prévue" : "Aucun apprentissage prévu") : title).bold().multilineTextAlignment(.leading);Spacer();Text("\(count)/\(pages.count) pages")}.font(.caption)
                ProgressView(value:Double(ids.intersection(done).count)/Double(max(1,ids.count))).tint(Palette.brand)
            }
            if complete {Image(systemName:"checkmark.circle.fill").foregroundStyle(.green)}
            else if !ids.isEmpty {Image(systemName:"play.circle.fill").foregroundStyle(Palette.brand)}
            }.frame(minHeight:44).padding(.horizontal,9).background(Palette.brand.opacity(0.06),in:RoundedRectangle(cornerRadius:13)).contentShape(Rectangle())
        }.buttonStyle(.plain).disabled(complete || ids.isEmpty)
        .accessibilityIdentifier(review ? "today-review" : "today-learning")
    }
}
