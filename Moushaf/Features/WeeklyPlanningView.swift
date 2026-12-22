import SwiftUI

struct StudySessionDestination:Identifiable {
    let id=UUID();let words:[LearningWord];let block:LearningBlock
    var title:String {block == .sabaq ? "Mon apprentissage" : "Ma révision"}
    var wordIDs:Set<String> {Set(words.map(\.id))}
    var chapters:[Int] {var seen:Set<Int>=[];return words.map(\.chapter).filter {seen.insert($0).inserted}}
    func passage(chapter:Int)->RecitationPassage? {
        let segment=words.filter {$0.chapter==chapter}.sorted {($0.verse,$0.position)<($1.verse,$1.position)}
        guard let first=segment.first,let last=segment.last else {return nil}
        return .init(chapter:chapter,firstVerse:first.verse,lastVerse:last.verse,firstWord:first.position,lastWord:last.position)
    }
    func nextChapter(after chapter:Int)->Int? {guard let index=chapters.firstIndex(of:chapter),chapters.indices.contains(index+1) else {return nil};return chapters[index+1]}
}
@MainActor struct WeeklyPlanningView:View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var store:LearningProgramStore
    let open:(Int)->Void
    @State private var selected=Calendar.current.startOfDay(for:Date())
    @State private var week=Calendar.current.dateInterval(of:.weekOfYear,for:Date())?.start ?? Date()
    @State private var forecast:[DailyStudyGroup]=[]
    @State private var session:StudySessionDestination?
    private var fingerprint:String {"\(store.revision)-\(store.words.count)-\(store.dayKey(store.clock.now()))"}
    private var days:[Date] {(0..<7).compactMap {Calendar.current.date(byAdding:.day,value:$0,to:week)}}
    private func words(_ block:LearningBlock)->[LearningWord] {
        let cal=store.clock.calendar
        if let plan=(store.archive.dailyPlans ?? []).last(where:{$0.profileID==store.archive.profileID && cal.isDate($0.date,inSameDayAs:selected)}) {let ids=Set(plan.ids(block));return store.words.filter {ids.contains($0.id)}}
        if selected<cal.startOfDay(for:store.clock.now()) {var seen:Set<String>=[];return store.archive.results.filter {$0.profileID==store.archive.profileID && $0.block==block && !$0.wasDeclared && cal.isDate($0.completed,inSameDayAs:selected)}.flatMap(\.passage.words).filter {seen.insert($0.id).inserted}}
        return forecast.filter {$0.block==block && cal.isDate($0.date,inSameDayAs:selected)}.flatMap(\.words)
    }
    private func completed(_ ids:Set<String>,review:Bool)->Int {let done=Set(store.archive.results.filter {$0.profileID==store.archive.profileID && ($0.block != .sabaq)==review && $0.grade != .forgotten && store.clock.calendar.isDate($0.completed,inSameDayAs:selected)}.flatMap {$0.passage.words.map(\.id)});let verses=Dictionary(grouping:store.words.filter {ids.contains($0.id)},by:{"\($0.chapter):\($0.verse)"});return verses.values.filter {$0.allSatisfy {done.contains($0.id)}}.count}
    var body:some View {
        ScrollView {VStack(alignment:.leading,spacing:18) {
            VStack(spacing:16) {
                HStack {Button {moveWeek(-7)} label:{Image(systemName:"chevron.left").frame(width:40,height:36)};Spacer();Text(week.formatted(.dateTime.month(.wide).year())).font(.headline);Spacer();Button {moveWeek(7)} label:{Image(systemName:"chevron.right").frame(width:40,height:36)}}
                HStack(spacing:4) {ForEach(days,id:\.self) {date in let active=Calendar.current.isDate(date,inSameDayAs:selected);Button {selected=date} label:{VStack(spacing:10) {Text(date,format:.dateTime.weekday(.narrow)).font(.caption);Text(date,format:.dateTime.day()).font(.headline)}.frame(maxWidth:.infinity).padding(.vertical,10).background(active ? .white.opacity(0.18) : Color.clear,in:RoundedRectangle(cornerRadius:13))}.accessibilityLabel(date.formatted(date:.complete,time:.omitted))}}
            }.padding(12).background(Palette.burgundy,in:RoundedRectangle(cornerRadius:20)).foregroundStyle(.white)
            Text(selected.formatted(date:.complete,time:.omitted).capitalized).studyHeading()
            dayCard(title:"Apprendre",block:.sabaq,items:words(.sabaq))
            revisionCard
            if selected>store.clock.calendar.startOfDay(for:store.clock.now()) {Text("Prévision : les passages d’apprentissage supposent les séances précédentes terminées. Les révisions utilisent tes échéances enregistrées.").font(.caption).foregroundStyle(.secondary)}
            if selected>store.clock.adding(30,to:store.clock.day(store.clock.now())) {Text("Les prévisions détaillées couvrent les 31 prochains jours.").font(.subheadline).foregroundStyle(.secondary)}
        }.padding(18)}.background(Palette.ivory).navigationTitle("Mon planning").navigationBarTitleDisplayMode(.inline)
        .task(id:fingerprint) {await store.prepare();store.ensureCurrentDayPlan();forecast=PlannedLearning.grouped(store.forecast(days:31))}
        .fullScreenCover(item:$session) {target in if let first=target.words.first {ReaderView(initialPage:first.page,initialReference:first.id,studySession:target)}}
        .onReceive(NotificationCenter.default.publisher(for:Notification.Name("TilawaReturnHome"))) {_ in session=nil;dismiss()}
    }
    private func moveWeek(_ amount:Int) {if let next=Calendar.current.date(byAdding:.day,value:amount,to:week) {week=next;selected=next}}
    private var revisionCard:some View {
        let recent=words(.sabqi),acquired=words(.manzil)
        var seen:Set<String>=[]
        let all=(recent+acquired).filter {seen.insert($0.id).inserted}
        return VStack(alignment:.leading,spacing:14) {
            Label("Réviser",systemImage:"arrow.triangle.2.circlepath").font(.system(size:22,weight:.bold,design:.serif))
            totals(all,review:true)
            if all.isEmpty {Text("Aucune révision prévue ce jour.").foregroundStyle(.secondary)}
            if !recent.isEmpty {Text("Révision récente").font(.headline);passages(recent)}
            if !acquired.isEmpty {Text("Révision des acquis").font(.headline);passages(acquired)}
            sessionButton(all,block:.manzil)
        }.studyCard().accessibilityIdentifier("daily-revision-card")
    }
    private func dayCard(title:String,block:LearningBlock,items:[LearningWord])->some View {
        VStack(alignment:.leading,spacing:14) {Label(title,systemImage:"book").font(.system(size:22,weight:.bold,design:.serif));totals(items,review:false);if items.isEmpty {Text("Aucun nouvel apprentissage prévu ce jour.").foregroundStyle(.secondary)};passages(items);sessionButton(items,block:block)}.studyCard()
    }
    private func totals(_ items:[LearningWord],review:Bool)->some View {let total=Set(items.map {"\($0.chapter):\($0.verse)"}).count;let done=completed(Set(items.map(\.id)),review:review);return VStack(alignment:.leading,spacing:8) {Text("\(done) / \(total) versets · \(Set(items.map(\.page)).count) page(s)").font(.caption).foregroundStyle(.secondary);ProgressView(value:Double(done),total:Double(max(1,total))).tint(Palette.burgundy)}}
    private func passages(_ items:[LearningWord])->some View {let chapters=Dictionary(grouping:items,by:\.chapter);return ForEach(chapters.keys.sorted(),id:\.self) {chapter in if let first=chapters[chapter]?.first,let last=chapters[chapter]?.last {Button {open(first.page)} label:{HStack {VStack(alignment:.leading,spacing:5) {Text(ChapterNames.name(chapter)).font(.subheadline.bold());Text("Versets \(first.verse)–\(last.verse) · p. \(first.page)").font(.caption).foregroundStyle(.secondary)};Spacer();Image(systemName:"chevron.right")}.padding(.vertical,7)};Divider()}}}
    @ViewBuilder private func sessionButton(_ items:[LearningWord],block:LearningBlock)->some View {if !items.isEmpty,store.clock.calendar.isDateInToday(selected) {Button("Réciter la séance",systemImage:"mic") {let done=Set(store.archive.results.filter {$0.profileID==store.archive.profileID && ($0.block == .sabaq)==(block == .sabaq) && $0.grade != .forgotten && store.clock.calendar.isDateInToday($0.completed)}.flatMap {$0.passage.words.map(\.id)});let pending=items.filter {!done.contains($0.id)};session = .init(words:pending.isEmpty ? items : pending,block:block)}.buttonStyle(StudyPrimaryButton()).accessibilityIdentifier(block == .sabaq ? "planning-recite-learning" : "planning-recite-review")}}
}
