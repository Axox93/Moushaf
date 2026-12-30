import SwiftUI
import SwiftData
import Charts

@MainActor struct BilanView:View {
    var open:(Int,String?)->Void={_,_ in}
    @State private var store=LearningProgramStore.shared
    @Query(sort:\ReadingDay.date,order:.reverse) private var days:[ReadingDay]
    @State private var section="Lecture"
    var initialSection:String="Lecture"
    @State private var period="Aujourd’hui"
    @State private var summary=StudySummary()
    @State private var history=false
    @State private var practice=false
    private var start:Date {let cal=Calendar.current;return period=="Total" ? .distantPast : cal.date(byAdding:.day,value:period=="Aujourd’hui" ? 0 : period=="7 j" ? -6 : -29,to:cal.startOfDay(for:Date())) ?? Date()}
    private var reading:[ReadingDay] {days.filter {$0.date>=start && $0.date<=Date()}}
    private var records:[LearningResult] {store.archive.results.filter {$0.profileID==store.archive.profileID && !$0.wasDeclared}}
    private var signals:[LearningPersonalError] {store.archive.errors.filter {$0.profileID==store.archive.profileID}}
    private var practices:[RecitationPractice] {(store.archive.recitationPractices ?? []).filter {$0.profileID==store.archive.profileID && $0.date>=start}}
    private var recited:Set<String> {Set(practices.flatMap(\.wordIDs))}
    private var recitedVerses:Int {let observed=recited;return Dictionary(grouping:store.words,by:{"\($0.chapter):\($0.verse)"}).values.filter {$0.allSatisfy {observed.contains($0.id)}}.count}
    private func duration(_ value:Double)->String {ActiveTime.label(value)}
    var body:some View {
        ScrollView {VStack(alignment:.leading,spacing:18) {
            Picker("Bilan",selection:$section) {ForEach(["Lecture","Mémorisation","Révisions"],id:\.self) {Text($0)}}.pickerStyle(.segmented)
            if section=="Lecture" {lecture} else if section=="Mémorisation" {memorization} else {reviews}
        }.padding(16)}.background(Palette.ivory).navigationTitle("Mon bilan").navigationBarTitleDisplayMode(.inline)
        .onAppear {section=initialSection}
        .task(id:"\(store.revision)-\(store.words.count)") {await store.prepare();if let nav=try? QuranNavigation.bundled() {summary=StudySummary.build(words:store.words,archive:store.archive,now:Date(),navigation:nav)}}
        .fullScreenCover(isPresented:$practice) {VersePracticeSession(words:retryWords,title:"Retravailler les versets")}
    }
    private var lecture:some View {Group {
        Picker("Période",selection:$period) {ForEach(["Aujourd’hui","7 j","30 j","Total"],id:\.self) {Text($0)}}.pickerStyle(.segmented)
        StudyMetricsBar(values:[("\(recitedVerses)","Versets récités"),("\(recited.reduce(0) {$0+(VerifiedVoiceWords.words[$1]?.filter {$0.isLetter}.count ?? 0)})","Lettres repérées"),(duration(reading.reduce(0) {$0+$1.activeSeconds}),"Temps actif")])
        VStack(alignment:.leading,spacing:14) {
            let stats=ProgressStatistics(words:store.words,archive:store.archive,readingDates:days.filter {$0.activeSeconds>0}.map(\.date),readPages:Set(days.flatMap(\.consulted)),now:Date())
            Label("\(stats.streak) jour(s) de suite",systemImage:"flame.fill").font(.headline)
            HStack {ForEach(0..<7,id:\.self) {offset in let day=Calendar.current.date(byAdding:.day,value:offset-6,to:Date()) ?? Date();VStack(spacing:10) {Text(day,format:.dateTime.weekday(.narrow)).font(.caption);Text(day,format:.dateTime.day()).font(.caption.bold()).frame(width:30,height:30).background(stats.activeDates.contains(Calendar.current.startOfDay(for:day)) ? Palette.gold.opacity(0.35) : Color.clear,in:Circle())}.frame(maxWidth:.infinity)}}
        }.studyCard()
        ActivityMinutesCard(title:"Temps de lecture",values:activity(learning:false))
        if let position=ReadingHistoryStore.shared.positions.first {Button {open(position.page,position.wordID ?? position.reference)} label:{HStack {Label("Dernière lecture",systemImage:"book");Spacer();Text("Page \(position.page)");Image(systemName:"chevron.right")}.font(.subheadline.bold()).studyCard()}}
        VStack(alignment:.leading,spacing:12) {Button {history.toggle()} label:{HStack {Label("Historique des séances",systemImage:"clock.arrow.circlepath").font(.headline);Spacer();Image(systemName:history ? "chevron.up" : "chevron.down")}}
            let sessions=(store.archive.readingSessions ?? []).filter {$0.profileID==store.archive.profileID}.sorted {$0.started>$1.started}
            if sessions.isEmpty {Text("Historique antérieur regroupé par journée").font(.caption).foregroundStyle(.secondary);ForEach(Array(days.prefix(history ? 200 : 3))) {day in HStack {Text(day.date,style:.date);Spacer();Text(duration(day.activeSeconds))}.font(.caption)}}
            else {ForEach(Array(sessions.prefix(history ? 200 : 3))) {item in HStack {VStack(alignment:.leading) {Text(item.started.formatted(date:.abbreviated,time:.shortened));Text("\(item.pages.count) page(s) consultée(s)").foregroundStyle(.secondary)};Spacer();Text(duration(item.seconds))}.font(.caption)}}
        }.studyCard()
    }}
    private var memorization:some View {Group {
        StudyMetricsBar(values:[("\(summary.acquiredVerses)","Versets mémorisés"),("\(summary.chapters.filter {$0.fraction>=1}.count)","Sourates maîtrisées"),(duration(records.filter {$0.block == .sabaq}.reduce(0) {$0+$1.activeSeconds}),"Temps d’apprentissage")])
        VStack(alignment:.leading,spacing:16) {Label("Progression par sourate",systemImage:"square.3.layers.3d").font(.headline)
            if summary.chapters.allSatisfy({$0.acquired==0}) {Text("Valide un apprentissage pour suivre tes acquis.").font(.subheadline).foregroundStyle(.secondary)}
            ForEach(summary.chapters.filter {$0.acquired>0}) {chapter in VStack(spacing:8) {HStack {Text(ChapterNames.name(chapter.id)).font(.subheadline.bold());Spacer();Text("\(chapter.acquired) / \(chapter.total) versets").font(.caption)};ProgressView(value:chapter.fraction).tint(Palette.gold)}}
        }.studyCard()
        ActivityMinutesCard(title:"Activité de mémorisation",values:activity(learning:true))
    }}
    private var reviews:some View {Group {
        StudyMetricsBar(values:[("\(Set(signals.filter {$0.status == .unchecked}.map(\.reference)).count)","Versets à retravailler"),("\(records.filter {$0.block != .sabaq && Calendar.current.isDateInToday($0.completed)}.count)","Révisions du jour")])
        VStack(alignment:.leading,spacing:12) {
            NavigationLink {ErrorsScreen(open:open)} label:{HStack {Label("Versets avec signalements",systemImage:"exclamationmark.circle").font(.headline);Spacer();Image(systemName:"chevron.right")}}
            ForEach(Array(signals.filter {$0.status == .unchecked}.prefix(5))) {signal in NavigationLink {SignalDetailView(signalID:signal.id,open:open)} label:{HStack {Text("\(ChapterNames.name(signal.chapter)) · v. \(signal.verse)");Spacer();Text("\(signal.dates.count) signalement(s)").font(.caption).padding(5).background(.orange.opacity(0.18),in:Capsule())}.font(.subheadline)}}
            if !retryWords.isEmpty {Button("Retravailler",systemImage:"play") {practice=true}.buttonStyle(StudyPrimaryButton())}
        }.studyCard()
        VStack(alignment:.leading,spacing:12) {Label("Historique des corrections",systemImage:"clock.arrow.circlepath").font(.headline)
            let corrections=signals.flatMap {signal in signal.corrections.map {(signal,$0)}}.sorted {$0.1>$1.1}
            if corrections.isEmpty {Text("Aucune correction enregistrée.").font(.subheadline).foregroundStyle(.secondary)}
            ForEach(Array(corrections.prefix(50).enumerated()),id:\.offset) {_,item in NavigationLink {SignalDetailView(signalID:item.0.id,open:open)} label:{VStack(alignment:.leading,spacing:5) {Text("\(ChapterNames.name(item.0.chapter)) · v. \(item.0.verse)");Text(item.1.formatted(date:.abbreviated,time:.shortened)).font(.caption).foregroundStyle(.secondary)}}}
        }.studyCard()
    }}
    private var retryWords:[LearningWord] {let refs=Set(signals.filter {$0.status == .unchecked}.map(\.reference));return store.words.filter {refs.contains("\($0.chapter):\($0.verse)")}}
    private func activity(learning:Bool)->[ActivityMinutes] {(0..<7).map {offset in let date=Calendar.current.startOfDay(for:Calendar.current.date(byAdding:.day,value:offset-6,to:Date()) ?? Date());let seconds=learning ? records.filter {$0.block == .sabaq && Calendar.current.isDate($0.completed,inSameDayAs:date)}.reduce(0) {$0+$1.activeSeconds} : days.filter {Calendar.current.isDate($0.date,inSameDayAs:date)}.reduce(0) {$0+$1.activeSeconds};return ActivityMinutes(date:date,minutes:seconds/60)}}
}
struct ActivityMinutes:Identifiable {let date:Date;let minutes:Double;var id:Date {date}}
struct ActivityMinutesCard:View {
    let title:String
    let values:[ActivityMinutes]
    var body:some View {VStack(alignment:.leading,spacing:16) {Text(title).font(.headline);Chart(values) {item in BarMark(x:.value("Jour",item.date,unit:.day),y:.value("Minutes",item.minutes)).foregroundStyle(Palette.burgundy.opacity(0.24)).cornerRadius(4).annotation(position:.top) {if item.minutes>0 {Text("\(Int(item.minutes)) min").font(.system(size:9))}}}.chartYScale(domain:0...max(1,(values.map(\.minutes).max() ?? 1)*1.2)).chartXAxis {AxisMarks(values:.stride(by:.day)) {value in AxisValueLabel(format:.dateTime.weekday(.narrow))}}.frame(height:155)}.studyCard()}
}

enum ActiveTime {
    static func label(_ seconds:Double)->String {
        let total=max(0,Int(seconds)),minutes=total/60
        if minutes==0 {return "\(total) s"}
        return minutes<60 ? "\(minutes) min" : String(format:"%d h %02d",minutes/60,minutes%60)
    }
}
