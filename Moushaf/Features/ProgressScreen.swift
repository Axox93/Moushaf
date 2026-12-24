import SwiftUI
import SwiftData

@MainActor struct ProgressScreen:View {
    var open:(Int,String?)->Void = {_,_ in}
    @State private var store=LearningProgramStore.shared
    @Query private var days:[ReadingDay]
    @State private var period:ProgressPeriod = .week
    @State private var display="Statistiques"
    @State private var summary=StudySummary()
    @State private var buckets:[ProgressBucket]=[]
    @State private var learned=0
    @State private var reviews=0
    @State private var pages=0
    @State private var streak=0
    @State private var quiz=false
    @State private var challenge=false
    private var fingerprint:String {"\(display)-\(store.revision)-\(store.words.count)-\(period.rawValue)-\(days.reduce(0){$0+$1.activeSeconds})"}
    var body:some View {
        NavigationStack {
            VStack(spacing:0) {
                Picker("Affichage",selection:$display) {ForEach(["Vue pages","Calendrier","Statistiques"],id:\.self) {Text($0).tag($0)}}.pickerStyle(.segmented).font(.caption).padding(.horizontal,18).padding(.vertical,8).accessibilityIdentifier("progress-display")
                if display=="Statistiques" {statistics} else {PageProgressPanel(store:store,mode:display,open:open)}
            }.background(Palette.ivory).navigationTitle("Progrès").navigationBarTitleDisplayMode(.inline)
                .task(id:fingerprint) {await refresh()}
                .sheet(isPresented:$quiz) {ProgressQuizView(store:store,challenge:challenge)}
        }.tint(Palette.burgundy).foregroundStyle(Palette.burgundy)
    }
    private var statistics:some View {
            ScrollView {
                VStack(alignment:.leading,spacing:15) {
                    Text("Ma progression").font(.system(size:28,weight:.bold,design:.serif))
                    globalCard
                    Picker("Période",selection:$period) {ForEach(ProgressPeriod.allCases) {Text($0.rawValue).tag($0)}}.pickerStyle(.segmented).accessibilityIdentifier("progress-period")
                    metrics
                    StudyActivityChart(buckets:buckets,title:period == .total ? "Toute mon activité" : "Activité · \(period.rawValue.lowercased())")
                    juzCard
                    NavigationLink {MemoryTestHistoryView(store:store)} label:{Label("Mes tests de mémorisation",systemImage:"graduationcap")}.font(.subheadline).studyCard()
                    quizCard
                    NavigationLink {VocabularyView()} label:{Label("Mon vocabulaire",systemImage:"character.book.closed")}.padding(.vertical,5)
                    if let error=store.error {Text(error).font(.footnote).foregroundStyle(.red)}
                }.padding(18)
            }
    }
    private var globalCard:some View {
        HStack(spacing:18) {
            ZStack {
                Circle().stroke(.white.opacity(0.13),lineWidth:9)
                Circle().trim(from:0,to:Double(summary.acquiredVerses)/6236).stroke(Color(red:1,green:0.77,blue:0.43),style:.init(lineWidth:9,lineCap:.round)).rotationEffect(.degrees(-90))
                Text(String(format:"%.1f %%",Double(summary.acquiredVerses)/6236*100)).font(.headline).monospacedDigit()
            }.frame(width:88,height:88)
            Rectangle().fill(.white.opacity(0.18)).frame(width:1,height:82)
            VStack(alignment:.leading,spacing:9) {
                Text("\(summary.acquiredVerses) / 6 236").font(.system(size:22,weight:.bold)).minimumScaleFactor(0.8).lineLimit(1)
                Text("versets mémorisés").font(.subheadline)
                Text("\(summary.completedJuzs) juz mémorisés").font(.caption.bold()).foregroundStyle(Palette.burgundy).padding(.horizontal,10).padding(.vertical,6).background(Color(red:1,green:0.77,blue:0.43),in:Capsule())
            }
        }.padding(20).frame(maxWidth:.infinity,alignment:.leading).foregroundStyle(.white).background(Palette.burgundy,in:RoundedRectangle(cornerRadius:20)).accessibilityIdentifier("progress-global-card")
    }
    private var metrics:some View {
        LazyVGrid(columns:[GridItem(.flexible()),GridItem(.flexible())],spacing:10) {
            metric("Nouveaux versets",learned,"chart.bar")
            metric("Jours d’affilée",streak,"calendar.badge.checkmark")
            metric("Pages mémorisées",pages,"book.closed")
            metric("Révisions faites",reviews,"arrow.triangle.2.circlepath")
        }
    }
    private func metric(_ title:String,_ value:Int,_ symbol:String)->some View {
        HStack(spacing:10) {Image(systemName:symbol).font(.system(size:20)).frame(width:31);VStack(alignment:.leading,spacing:4) {Text(title).font(.system(size:12)).lineLimit(2);Text("\(value)").font(.system(size:21,weight:.bold))};Spacer(minLength:0)}.frame(minHeight:43,alignment:.leading).studyCard()
    }
    private var juzCard:some View {
        VStack(alignment:.leading,spacing:12) {
            NavigationLink {JuzGridView(juzs:summary.juzs,open:open)} label:{HStack {Text("Progression par juz").font(.system(size:19,weight:.bold,design:.serif));Spacer();Image(systemName:"chevron.right")}}.accessibilityIdentifier("progress-juz-grid")
            if let juz=summary.juzs.filter({$0.fraction>0}).sorted(by:{$0.fraction>$1.fraction}).first ?? summary.juzs.last {
                NavigationLink {JuzDetailView(juz:juz,open:open)} label:{HStack {Image(systemName:"book.closed");VStack(alignment:.leading,spacing:7) {HStack {Text(juz.title).font(.subheadline.bold());Spacer();Text("\(Int(juz.fraction*100)) %").font(.subheadline.bold())};ProgressView(value:juz.fraction).tint(Palette.burgundy)}}}
            }
        }.studyCard()
    }
    private var quizCard:some View {
        let values=(store.archive.quizResults ?? []).filter {$0.profileID==store.archive.profileID && !$0.challenge && Calendar.current.isDateInToday($0.date)}
        let correct=values.reduce(0){$0+$1.correct},total=values.reduce(0){$0+$1.total}
        return VStack(alignment:.leading,spacing:10) {
            HStack {Text("Quiz").font(.system(size:20,weight:.bold,design:.serif));Spacer();Text("\(correct) / \(total) · \(total==0 ? 0 : correct*100/total) %").font(.caption)}
            HStack {Button("Questions du jour") {challenge=false;quiz=true}.accessibilityIdentifier("progress-start-quiz");Spacer();Button("Défi personnel") {challenge=true;quiz=true}}.font(.subheadline)
        }.studyCard()
    }
    private func refresh()async {
        guard display=="Statistiques" else {return}
        await store.prepare();guard !Task.isCancelled else {return}
        if let navigation=try? QuranNavigation.bundled() {summary=StudySummary.build(words:store.words,archive:store.archive,now:Date(),navigation:navigation)}
        let data=ProgressStatistics(words:store.words,archive:store.archive,readingDates:days.filter {$0.activeSeconds>0 || !$0.validated.isEmpty}.map(\.date),readPages:Set(days.flatMap(\.consulted)),now:Date())
        learned=data.learned(in:period);reviews=data.reviews(in:period);pages=data.pagesLearned(in:period);streak=data.streak;buckets=data.buckets(period)
    }
}

@MainActor struct JuzGridView:View {
    let juzs:[JuzStudySummary]
    let open:(Int,String?)->Void
    var body:some View {
        ScrollView {
            VStack(alignment:.leading,spacing:18) {
                Text("Progression par juz").font(.system(size:27,weight:.bold,design:.serif))
                VStack(alignment:.leading,spacing:14) {
                    Text("\(juzs.filter {$0.fraction>=1}.count) juz mémorisés").font(.headline)
                    LazyVGrid(columns:Array(repeating:GridItem(.flexible()),count:5),spacing:10) {
                        ForEach(juzs) {juz in NavigationLink {JuzDetailView(juz:juz,open:open)} label:{Text("\(juz.id)").font(.headline).frame(maxWidth:.infinity,minHeight:47).background(juz.status.color.opacity(juz.status == .unstarted ? 0.13 : 0.35),in:RoundedRectangle(cornerRadius:11))}.accessibilityLabel("Juz \(juz.id), \(juz.status.rawValue), \(Int(juz.fraction*100)) pour cent").accessibilityIdentifier("juz-cell-\(juz.id)")}
                    }
                    ForEach([JuzStudyStatus.memorized,.learning,.fragile,.unstarted],id:\.rawValue) {status in HStack {RoundedRectangle(cornerRadius:4).fill(status.color.opacity(0.5)).frame(width:13,height:13);Text(status.rawValue).font(.caption)}}
                }.studyCard()
            }.padding(18)
        }.background(Palette.ivory).navigationTitle("Progrès").navigationBarTitleDisplayMode(.inline).foregroundStyle(Palette.burgundy)
    }
}
@MainActor struct JuzDetailView:View {
    let juz:JuzStudySummary
    let open:(Int,String?)->Void
    var body:some View {
        ScrollView {VStack(alignment:.leading,spacing:18) {
            Text(juz.title).font(.system(size:28,weight:.bold,design:.serif))
            HStack(spacing:20) {Image(systemName:juz.fraction>=1 ? "checkmark.circle" : "book.closed").font(.system(size:49)).foregroundStyle(Color(red:1,green:0.77,blue:0.43));VStack(alignment:.leading,spacing:6) {Text("\(Int(juz.fraction*100)) %").font(.largeTitle.bold());Text(juz.status.rawValue);Text("\(juz.acquiredVerses) / \(juz.totalVerses) versets").font(.caption)}}.padding(22).frame(maxWidth:.infinity,alignment:.leading).foregroundStyle(.white).background(Palette.burgundy,in:RoundedRectangle(cornerRadius:20))
            VStack(alignment:.leading,spacing:15) {
                Text("Progression par sourate").font(.system(size:20,weight:.bold,design:.serif))
                ForEach(juz.chapters) {chapter in
                    Button {open(chapter.page,"\(chapter.id):\(chapter.firstVerse)")} label:{VStack(spacing:7) {HStack {Image(systemName:"book");Text(ChapterNames.name(chapter.id)).font(.subheadline.bold());Spacer();Text("\(chapter.acquired) / \(chapter.total)").font(.caption);Image(systemName:"chevron.right").font(.caption)};ProgressView(value:chapter.fraction).tint(Palette.gold)}}
                    Divider()
                }
            }.studyCard()
            HStack {Image(systemName:"calendar");VStack(alignment:.leading,spacing:5) {Text("Dernière révision").font(.headline);if let date=juz.lastReview {Text(date,format:.dateTime.day().month().year()).font(.subheadline)} else {Text("Non renseignée").foregroundStyle(.secondary).font(.subheadline)}}}.frame(maxWidth:.infinity,alignment:.leading).studyCard()
            Button {open(juz.page,juz.reference)} label:{Label("Ouvrir dans le Moushaf",systemImage:"book")}.buttonStyle(StudyPrimaryButton()).accessibilityIdentifier("juz-open-mushaf")
        }.padding(18)}.background(Palette.ivory).navigationTitle("Progrès").navigationBarTitleDisplayMode(.inline).foregroundStyle(Palette.burgundy)
    }
}
