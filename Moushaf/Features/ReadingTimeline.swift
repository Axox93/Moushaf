import SwiftUI

struct ReadingTimeline:View {
    let open:(Int,String?)->Void
    @State private var history=ReadingHistoryStore.shared
    @State private var query=""
    private func go(_ p:ReadingPosition){open(p.page,p.wordID ?? p.reference)}
    static func matches(_ p:ReadingPosition,query:String)->Bool {
        let q=query.trimmingCharacters(in:.whitespacesAndNewlines)
        if q.isEmpty {return true}
        if let n=Int(q){return p.verse==n || p.page==n}
        return "\(ChapterNames.name(p.chapter)) · Verset \(p.verse) · Page \(p.page) · p. \(p.page) · \(p.reference)".localizedStandardContains(q)
    }
    private func heading(_ d:Date)->String {
        if Calendar.current.isDateInToday(d){return "Aujourd’hui"}
        if Calendar.current.isDateInYesterday(d){return "Hier"}
        return d.formatted(.dateTime.day().month(.wide).year().locale(Locale(identifier:"fr_FR")))
    }
    var body:some View {
        let positions=history.positions.sorted{$0.updatedAt>$1.updatedAt}
        let rows=query.isEmpty ? Array(positions.dropFirst()):positions.filter{Self.matches($0,query:query)}
        let days=Dictionary(grouping:rows){Calendar.current.startOfDay(for:$0.updatedAt)}
        ScrollView {
            LazyVStack(alignment:.leading,spacing:15){
                HStack {
                    Image(systemName:"magnifyingglass")
                    TextField("Sourate, verset ou page",text:$query).autocorrectionDisabled()
                    if !query.isEmpty {Button("Effacer",systemImage:"xmark.circle.fill"){query=""}.labelStyle(.iconOnly)}
                }.foregroundStyle(.secondary).padding(12).background(Color.secondary.opacity(0.09),in:Capsule())
                if let p=positions.first,query.isEmpty {
                    Button {go(p)} label:{
                        VStack(alignment:.leading,spacing:5){
                            Text("Dernière lecture").font(.subheadline)
                            Text(ChapterNames.name(p.chapter)).font(.system(.title2,design:.serif).bold())
                            Text("Verset \(p.verse) · Page \(p.page)").font(.subheadline)
                            Label("Reprendre",systemImage:"book").font(.subheadline.bold()).padding(.horizontal,15).padding(.vertical,8).foregroundStyle(.black).background(Color.white.opacity(0.95),in:Capsule()).padding(.top,5)
                        }.foregroundStyle(.white).padding(18).frame(maxWidth:.infinity,alignment:.leading)
                        .background {SunsetMosque(hour:22).overlay(LinearGradient(colors:[Palette.brand,.black.opacity(0.58),.clear],startPoint:.leading,endPoint:.trailing))}
                        .clipShape(RoundedRectangle(cornerRadius:20))
                    }.buttonStyle(.plain)
                }
                if positions.isEmpty || (!query.isEmpty && rows.isEmpty){ContentUnavailableView(positions.isEmpty ? "Aucune lecture récente":"Aucun résultat",systemImage:"book")}
                ForEach(days.keys.sorted(by:>),id:\.self){d in
                    Text(heading(d)).studyHeading()
                    VStack(spacing:0){
                        ForEach(days[d] ?? []){p in
                            if p.id != days[d]?.first?.id {Divider()}
                            Button {go(p)} label:{
                                HStack(spacing:11){
                                    Text("\(p.page)").font(.caption.bold()).frame(width:41,height:41).background(SuraRosette().stroke(Color(red:0.81,green:0.61,blue:0.24),lineWidth:1.5))
                                    VStack(alignment:.leading,spacing:3){
                                        Text(ChapterNames.name(p.chapter)).font(.system(.body,design:.serif).bold())
                                        Text("Verset \(p.verse)").font(.caption).foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Text(p.updatedAt,style:.time).foregroundStyle(.secondary).font(.caption.monospacedDigit())
                                    Image(systemName:"chevron.right").font(.caption)
                                }.padding(.vertical,8).contentShape(Rectangle())
                            }.buttonStyle(.plain)
                        }
                    }.studyCard()
                }
            }.padding(16)
        }.background(Palette.ivory).scrollDismissesKeyboard(.interactively)
    }
}

struct QuranDailyLinks:View {
    let store:LearningProgramStore
    let open:(Int)->Void
    @State private var session:StudySessionDestination?
    @State private var planning=false
    @State private var map=[String:LearningWord]()
    @Environment(\.scenePhase) private var phase
    var body:some View {
        VStack(spacing:7){
            if let day=store.currentDayPlan {
                HStack {Text("Ma séance du jour").font(.headline);Spacer();Button("Planning ›"){planning=true}.font(.caption.bold())}
                HStack(spacing:9){card(day,false);card(day,true)}
            }
        }.padding(.bottom,8)
        .task(id:store.revision){await store.prepare();store.ensureCurrentDayPlan();map=Dictionary(uniqueKeysWithValues:store.words.map{($0.id,$0)})}
        .onChange(of:phase){if phase == .active {store.ensureCurrentDayPlan()}}
        .onReceive(NotificationCenter.default.publisher(for:.NSCalendarDayChanged)){_ in store.ensureCurrentDayPlan()}
        .fullScreenCover(item:$session){s in if let first=s.words.first {ReaderView(initialPage:first.page,initialReference:first.id,studySession:s)}}
        .sheet(isPresented:$planning){NavigationStack{WeeklyPlanningView(store:store,open:{p in planning=false;open(p)}).toolbar{Button("Fermer"){planning=false}}}}
    }
    private func card(_ day:DailyStudyPlan,_ review:Bool)->some View {
        let done=store.planningCompleted(on:day.date,review:review)
        let ids=review ? day.recent+day.acquired:day.learning

        let pages=Dictionary(grouping:ids.compactMap{map[$0]},by:\.page)
        let count=pages.values.filter{$0.allSatisfy{done.contains($0.id)}}.count
        let pending=day.nextSession(review:review,completed:done)
        let remaining=day.pendingWords(review:review,completed:review ? []:done,words:store.words)
            let main=Set(day.acquired).subtracting(done)
            let words=review ? store.orderedReviews(remaining,on:day.date).filter{!done.contains($0.id) && (main.isEmpty || main.contains($0.id))}:remaining
        let first=words.first
        let color:Color=review ? .green:Palette.brand
        return Button {
            guard let pending else {planning=true;return}

            if !words.isEmpty {session = .init(words:words,block:review ? (main.isEmpty ? .sabqi:.manzil):pending.block,scheduledDate:day.date)}
        } label:{
            VStack(alignment:.leading,spacing:7){
                HStack(spacing:5){
                    Image(systemName:review ? "arrow.triangle.2.circlepath":"book").foregroundStyle(color)
                    Text(review ? "Réviser":"Apprendre").font(.subheadline.bold())
                    Spacer(minLength:0);Image(systemName:"chevron.right").font(.caption2)
                }
                if let first {Text("\(ChapterNames.name(first.chapter)) · p. \(first.page)").lineLimit(1).minimumScaleFactor(0.72)}
                else if ids.isEmpty {Text("Jour de repos")}
                else {Label("Terminé",systemImage:"checkmark.circle.fill").foregroundStyle(.green)}
                HStack {Text("\(count)/\(pages.count) pages").font(.caption2);ProgressView(value:Double(count)/Double(max(1,pages.count))).tint(color)}
            }.font(.caption).padding(10).frame(maxWidth:.infinity,alignment:.leading).background(color.opacity(0.08),in:RoundedRectangle(cornerRadius:14))
        }.buttonStyle(.plain)
    }
}
