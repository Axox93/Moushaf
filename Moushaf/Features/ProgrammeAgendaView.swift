import SwiftUI

@MainActor struct ProgrammeAgendaView:View {
    @Bindable var store:LearningProgramStore
    let start:(LearningBlock,LearningPassage)->Void
    let preview:(Int)->Void
    let calendar:()->Void
    @State private var period:ProgressPeriod = .week
    @State private var planned:[PlannedLearning]=[]
    @State private var history=false
    private var fingerprint:String {
        let encoder=JSONEncoder();encoder.outputFormatting=[.sortedKeys]
        let configuration=(try? encoder.encode(store.archive.configuration).base64EncodedString()) ?? ""
        return "\(store.words.count)-\(store.archive.results.count)-\(store.archive.postponed.count)-\(configuration)-\(store.archive.dayOverrides)-\(store.dayKey(store.clock.now()))-\(period.rawValue)"
    }
    var body:some View {
        VStack(alignment:.leading,spacing:22) {
            VStack(alignment:.leading,spacing:16) {
                Label("Aujourd’hui",systemImage:"calendar").font(.system(size:23,weight:.bold,design:.serif))
                Text(store.clock.now(),style:.date).font(.subheadline).foregroundStyle(.secondary)
                ForEach(LearningBlock.allCases) {block in
                    VStack(alignment:.leading,spacing:8) {
                        Text(block.title).font(.headline)
                        Text(block.explanation).font(.caption).foregroundStyle(.secondary)
                        if let passage=store.today(block) {
                            Text(passage.label).font(.subheadline)
                            Button {start(block,passage)} label:{Label("Ouvrir cette séance",systemImage:"play.fill").foregroundStyle(.white)}.buttonStyle(.borderedProminent).tint(Palette.brand)
                        } else {Text(block == .sabaq ? "Aucun nouveau passage prévu aujourd’hui." : "Aucun passage dû dans cette catégorie.").font(.subheadline).foregroundStyle(.secondary)}
                        if block != .manzil {Divider()}
                    }
                }
                Button("Voir le calendrier",action:calendar)
            }.dashboardCard()
            HStack {Text("À venir").font(.system(size:23,weight:.bold,design:.serif));Spacer()}
            Picker("Planning à venir",selection:$period) {ForEach([ProgressPeriod.day,.week,.month]) {Text($0.rawValue).tag($0)}}.pickerStyle(.segmented).accessibilityIdentifier("programme-upcoming-period")
            Text("Prévision indicative : les nouveaux passages supposent les séances précédentes terminées. Les révisions affichées utilisent les échéances déjà enregistrées.").font(.caption).foregroundStyle(.secondary)
            ForEach(LearningBlock.allCases) {block in
                let limit=store.clock.adding(period == .day ? 1 : period == .week ? 7 : 31,to:store.clock.now())
                let items=planned.filter {$0.block==block && $0.date<limit}
                VStack(alignment:.leading,spacing:12) {
                    Text(block.title).font(.headline)
                    if items.isEmpty {Text("Aucune séance prévue sur cette période.").font(.subheadline).foregroundStyle(.secondary)}
                    ForEach(items) {item in
                        Button {if let page=item.passage.pages.first {preview(page)}} label:{
                            HStack(alignment:.top,spacing:12) {
                                VStack {Text(item.date,format:.dateTime.weekday(.abbreviated)).font(.caption);Text(item.date,format:.dateTime.day()).font(.title2.bold())}.frame(width:44).padding(8).background(Palette.ivory,in:RoundedRectangle(cornerRadius:12))
                                VStack(alignment:.leading,spacing:5) {Text(item.passage.label).font(.subheadline.bold());Text("\(Set(item.passage.words.map {"\($0.chapter):\($0.verse)"}).count) versets · \(item.passage.pages.count) page(s)").font(.caption);Text("Aperçu du passage").font(.caption).foregroundStyle(.secondary)}
                                Spacer(minLength:0);Image(systemName:"chevron.right")
                            }
                        }.buttonStyle(.plain)
                        Divider()
                    }
                }.frame(maxWidth:.infinity,alignment:.leading).dashboardCard()
            }
            if let next=planned.first(where:{$0.block == .sabaq}) {
                Button {if let page=next.passage.pages.first {preview(page)}} label:{VStack(alignment:.leading,spacing:9) {Label("Prochaine séance",systemImage:"calendar.badge.clock").font(.headline);Text(next.passage.label).font(.subheadline);Text(next.date,style:.date).font(.caption)}}.frame(maxWidth:.infinity,alignment:.leading).dashboardCard()
            }
            weeklyGoal
            overdue
            HStack {Text("Historique").font(.system(size:23,weight:.bold,design:.serif));Spacer();Button(history ? "Réduire" : "Voir tout") {history.toggle()}}
            ForEach(Array(store.archive.results.filter {$0.profileID==store.archive.profileID && !$0.wasDeclared}.sorted {$0.completed>$1.completed}.prefix(history ? 200 : 3))) {result in
                VStack(alignment:.leading,spacing:7) {Text(result.block.title).font(.headline);Text(result.passage.label).font(.subheadline);Text(result.completed,style:.date).font(.caption).foregroundStyle(.secondary);Text(result.grade.rawValue).font(.caption)}.frame(maxWidth:.infinity,alignment:.leading).dashboardCard()
            }
        }.task(id:fingerprint) {await store.prepare();planned=store.forecast(days:31)}
    }
    private var weeklyGoal:some View {
        let cal=store.clock.calendar,now=store.clock.now()
        let complete=Set(store.archive.results.filter {$0.profileID==store.archive.profileID && $0.block == .sabaq && !$0.wasDeclared && $0.grade != .forgotten && cal.isDate($0.completed,equalTo:now,toGranularity:.weekOfYear)}.map {cal.startOfDay(for:$0.completed)}).count
        let target=max(1,store.archive.configuration?.weekdays.count ?? 1)
        return VStack(alignment:.leading,spacing:12) {
            Text("Objectif de la semaine").font(.headline)
            Text("\(complete) / \(target) séances d’apprentissage terminées").font(.subheadline)
            ProgressView(value:Double(min(complete,target)),total:Double(target)).tint(Palette.burgundy)
        }.frame(maxWidth:.infinity,alignment:.leading).dashboardCard()
    }
    private var overdue:some View {
        let due=store.latest.filter {$0.due<store.clock.day(store.clock.now())}
        return VStack(alignment:.leading,spacing:12) {
            Text("À rattraper").font(.system(size:23,weight:.bold,design:.serif))
            if due.isEmpty {Text("Tes révisions sont à jour.").foregroundStyle(.secondary)}
            ForEach(due) {result in
                Button {start(result.block == .sabaq ? .sabqi : result.block,result.passage)} label:{VStack(alignment:.leading,spacing:5) {Text(result.passage.label);Text("Échéance : \(result.due.formatted(date:.abbreviated,time:.omitted))").font(.caption)}}
            }
        }.frame(maxWidth:.infinity,alignment:.leading).dashboardCard()
    }
}
