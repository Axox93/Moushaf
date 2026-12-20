import SwiftUI
import SwiftData
import Charts

@MainActor struct ProgressScreen:View {
    @State private var store=LearningProgramStore.shared
    @Query private var days:[ReadingDay]
    @State private var period:ProgressPeriod = .week
    @State private var graph=false
    @State private var goals=false
    @State private var quiz=false
    @State private var challenge=false
    @State private var juzCount=0
    private var statistics:ProgressStatistics {
        .init(words:store.words,archive:store.archive,readingDates:days.filter {$0.activeSeconds>0 || !$0.validated.isEmpty}.map(\.date),readPages:Set(days.flatMap(\.consulted)),now:Date())
    }
    private var quizzes:[ProgressQuizResult] {(store.archive.quizResults ?? []).filter {$0.profileID==store.archive.profileID}}
    var body:some View {
        NavigationStack {
            dashboard.navigationTitle("Progrès").navigationBarTitleDisplayMode(.inline)
                .task(id:"\(store.words.count)-\(store.archive.results.count)") {await prepareStatistics()}
                .sheet(isPresented:$graph) {chart}
                .sheet(isPresented:$goals) {goalSheet}
                .sheet(isPresented:$quiz) {ProgressQuizView(store:store,challenge:challenge)}
        }.tint(Palette.burgundy).foregroundStyle(Palette.burgundy)
    }
    private var dashboard:some View {
        ScrollView {
            VStack(alignment:.leading,spacing:20) {
                if let error=store.error {Text(error).foregroundStyle(.red)}
                introduction
                overview
                periodPicker
                metrics
                chartButton
                HStack {heading("Mes objectifs");Spacer();Button("Voir tout") {goals=true}.accessibilityIdentifier("progress-all-goals")}
                ProgressGoals(store:store,compact:true)
                quizCard
                totals
                NavigationLink {VocabularyView()} label:{Label("Mon vocabulaire",systemImage:"character.book.closed")}.padding(.vertical,8)
            }.padding(18)
        }.background(Palette.ivory)
    }
    private var introduction:some View {
        VStack(alignment:.leading,spacing:8) {Text("Ma progression").font(.system(size:30,weight:.bold,design:.serif));Text("Suis ton évolution pas à pas.").foregroundStyle(.secondary)}.padding(20).frame(maxWidth:.infinity,alignment:.leading).background(Palette.ivory,in:RoundedRectangle(cornerRadius:22))
    }
    private var periodPicker:some View {Picker("Période",selection:$period) {ForEach(ProgressPeriod.allCases) {Text($0.rawValue).tag($0)}}.pickerStyle(.segmented).accessibilityIdentifier("progress-period")}
    private var chartButton:some View {Button {graph=true} label:{Text("Voir le graphique de la période").font(.headline).frame(maxWidth:.infinity).padding(18).background(Color.white,in:RoundedRectangle(cornerRadius:18))}.accessibilityIdentifier("progress-show-chart")}
    private var totals:some View {
        VStack(alignment:.leading,spacing:14) {
            heading("Statistiques")
            LazyVGrid(columns:[GridItem(.flexible()),GridItem(.flexible())],spacing:12) {
                metric("Juz complétés",juzCount,"book.closed")
                metric("Jours actifs",statistics.activeDates.count,"calendar.badge.checkmark")
                metric("Pages lues",statistics.readPages.count,"doc")
                metric("Versets mémorisés",statistics.verses.count,"chart.bar")
            }
        }
    }
    private var goalSheet:some View {NavigationStack {ScrollView {ProgressGoals(store:store,compact:false).padding()}.background(Palette.ivory).navigationTitle("Mes objectifs").toolbar {Button("Fermer") {goals=false}}}}
    private func prepareStatistics()async {await store.prepare();if let navigation=try? QuranNavigation.bundled() {juzCount=statistics.completedJuzs(navigation:navigation)}}
    private func heading(_ title:String)->some View {Text(title).font(.system(size:23,weight:.bold,design:.serif))}
    private var overview:some View {
        HStack(spacing:24) {
            ZStack {Circle().stroke(.gray.opacity(0.08),lineWidth:10);Circle().trim(from:0,to:Double(statistics.verses.count)/6236).stroke(Palette.burgundy,style:StrokeStyle(lineWidth:10,lineCap:.round)).rotationEffect(.degrees(-90));Text("\(Int(Double(statistics.verses.count)/6236*100)) %").font(.title2.bold())}.frame(width:100,height:100)
            VStack(alignment:.leading,spacing:9) {Text("\(statistics.verses.count) / 6 236").font(.title2.bold());Text("versets mémorisés").font(.subheadline).foregroundStyle(.secondary);Text("Tes acquis enregistrés, sans compter deux fois les révisions.").font(.caption).foregroundStyle(.secondary)}
        }.frame(maxWidth:.infinity,alignment:.leading).dashboardCard()
    }
    private var metrics:some View {
        LazyVGrid(columns:[GridItem(.flexible()),GridItem(.flexible())],spacing:12) {
            metric(period == .day ? "Versets appris aujourd’hui" : period == .week ? "Versets appris cette semaine" : "Versets appris ce mois",statistics.learned(in:period),"chart.bar")
            metric("Jours d’affilée",statistics.streak,"calendar.badge.checkmark")
            metric("Pages mémorisées",statistics.pagesLearned(in:period),"book.closed")
            metric("Révisions faites",statistics.reviews(in:period),"arrow.triangle.2.circlepath")
        }
    }
    private func metric(_ title:String,_ value:Int,_ symbol:String)->some View {
        HStack(alignment:.top,spacing:10) {Image(systemName:symbol).frame(width:32,height:32).background(.pink.opacity(0.07),in:Circle());VStack(alignment:.leading,spacing:7) {Text(title).font(.caption).foregroundStyle(.secondary);Text("\(value)").font(.title2.bold())};Spacer(minLength:0)}.frame(minHeight:78,alignment:.topLeading).dashboardCard()
    }
    private var quizCard:some View {
        let daily=quizzes.filter {!$0.challenge && Calendar.current.isDateInToday($0.date)}
        let challenges=quizzes.filter(\.challenge)
        let correct=daily.reduce(0) {$0+$1.correct},total=daily.reduce(0) {$0+$1.total}
        return VStack(alignment:.leading,spacing:12) {
            heading("Quiz")
            Text("Questions du jour · \(correct) bonnes réponses / \(total)").font(.subheadline)
            Text("Taux de réussite · \(total==0 ? 0 : correct*100/total) %").font(.caption).foregroundStyle(.secondary)
            Text("Défis personnels · \(challenges.count) joués · \(challenges.filter {$0.outcome=="Victoire"}.count) victoires · \(challenges.filter {$0.outcome=="Égalité"}.count) égalités").font(.caption)
            HStack {Button("Questions du jour") {challenge=false;quiz=true}.accessibilityIdentifier("progress-start-quiz");Spacer();Button("Défi personnel") {challenge=true;quiz=true}}
            Text("Les défis comparent ton résultat à ton précédent meilleur score, sans adversaire fictif.").font(.caption).foregroundStyle(.secondary)
        }.frame(maxWidth:.infinity,alignment:.leading).dashboardCard()
    }
    private var chart:some View {
        NavigationStack {
            ScrollView {VStack(alignment:.leading,spacing:20) {
                Text("\(period.rawValue) · apprentissage et révisions").font(.headline)
                Chart(statistics.buckets(period)) {bucket in
                    BarMark(x:.value("Date",bucket.date),y:.value("Nombre",bucket.learned)).foregroundStyle(by:.value("Activité","Versets appris"))
                    BarMark(x:.value("Date",bucket.date),y:.value("Nombre",bucket.reviews)).foregroundStyle(by:.value("Activité","Révisions"))
                }.chartForegroundStyleScale(["Versets appris":Palette.burgundy,"Révisions":Palette.gold]).frame(height:260)
                ForEach(statistics.buckets(period)) {bucket in HStack {Text(bucket.date,format:period == .day ? .dateTime.hour() : .dateTime.day().month());Spacer();Text("\(bucket.learned) appris · \(bucket.reviews) révisions").font(.caption)}}
            }.padding()}.background(Palette.ivory).navigationTitle("Graphique").navigationBarTitleDisplayMode(.inline).toolbar {Button("Fermer") {graph=false}}
        }
    }
}

@MainActor struct ProgressGoals:View {
    @Bindable var store:LearningProgramStore
    var compact:Bool
    @State private var byJuz:[Int:[LearningWord]]=[:]
    private var ids:[String] {compact ? store.archive.progressGoalIDs ?? ["juz-30"] : ["all","juz-30","juz-29"]+(1...28).map {"juz-\($0)"}}
    var body:some View {
        VStack(spacing:12) {
            if store.archive.configuration != nil {goal(store.goalTitle,words:store.archive.configuration!.candidateWords(from:store.words,navigation:try? QuranNavigation.bundled()),id:"programme")}
            ForEach(ids,id:\.self) {id in
                let juz=Int(id.replacingOccurrences(of:"juz-",with:""))
                let words=id=="all" ? store.words : byJuz[juz ?? 1] ?? []
                goal(id=="all" ? "Coran entier" : juz==30 ? "Juz ’Amma" : juz==29 ? "Juz Tabarak" : "Juz \(juz ?? 1)",words:words,id:id)
            }
            if compact,ids.isEmpty {Text("Ajoute un objectif avec Voir tout.").font(.subheadline).foregroundStyle(.secondary)}
        }.task(id:store.words.count) {if let navigation=try? QuranNavigation.bundled() {byJuz=Dictionary(grouping:store.words,by:{navigation.divisions(chapter:$0.chapter,verse:$0.verse).juz})}}
    }
    private func goal(_ title:String,words:[LearningWord],id:String)->some View {
        let known=store.learned,count=words.filter {known.contains($0.id)}.count
        let fraction=words.isEmpty ? 0 : Double(count)/Double(words.count)
        return HStack(spacing:14) {
            Image(systemName:"book.closed").font(.title).frame(width:60,height:64).background(Palette.gold.opacity(0.10),in:RoundedRectangle(cornerRadius:14))
            VStack(alignment:.leading,spacing:8) {Text(title).font(.headline);Text(fraction>=1 ? "Objectif complété" : "Objectif en cours").font(.caption).foregroundStyle(.secondary);ProgressView(value:fraction).tint(Palette.burgundy);Text("\(Int(fraction*100)) %").font(.caption)}
            if !compact,id != "programme" {Button {store.toggleProgressGoal(id)} label:{Image(systemName:(store.archive.progressGoalIDs ?? ["juz-30"]).contains(id) ? "checkmark.circle.fill" : "plus.circle").frame(width:44,height:44)}.accessibilityLabel("Suivre \(title)")}
        }.dashboardCard()
    }
}
