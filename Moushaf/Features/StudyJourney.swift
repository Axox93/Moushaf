import SwiftUI
import SwiftData

struct DualCalendarLabel:View {
    let date:Date
    @Environment(\.scenePhase) private var phase
    @State private var refreshed=Date.distantPast
    static func hijri(_ date:Date)->String {
        let f=DateFormatter()
        f.locale=Locale(identifier:"fr_FR")
        f.calendar=Calendar(identifier:.islamicUmmAlQura)
        f.timeZone = .autoupdatingCurrent
        f.dateFormat="d MMMM y"
        return f.string(from:date)
    }
    var body:some View {
        let day=max(refreshed,date)
        let a=day.formatted(.dateTime.weekday(.wide).day().month(.wide)),b=Self.hijri(day)
        ViewThatFits(in:.horizontal) {
            Text(a+" · "+b).fixedSize()
            VStack(alignment:.leading,spacing:1) {Text(a);Text(b)}
        }.font(.caption2.bold()).foregroundStyle(.secondary)
        .onChange(of:phase) {_,v in if v == .active {refreshed=Date()}}
        .onReceive(NotificationCenter.default.publisher(for:.NSCalendarDayChanged)){_ in refreshed=Date()}
    }
}
extension LearningWord {
    var verseRef:String {"\(chapter):\(verse)"}
}
struct PlannedPage:Identifiable {
    let words:[LearningWord]
    let block:LearningBlock
    let completed:Set<String>
    var id:String {block.rawValue+(words.first?.id ?? "")}
    var pending:[LearningWord] {words.filter {!completed.contains($0.id)}}
}
@MainActor struct StudyStrip:View {
    let store:LearningProgramStore
    let open:(StudySessionDestination)->Void
    @State private var all=false
    @State private var pages:[PlannedPage]=[]
    @State private var full=[PlannedPage]()
    @State private var search=""
    private func loadAll(){
        guard let config=store.archive.configuration else {full=pages;return}
        let targets=config.candidateWords(from:store.words,navigation:try? QuranNavigation.bundled())
        let learned=store.learned
        var result=pages
        for review in [false,true] {
            let shown=Set(pages.filter{($0.block != .sabaq)==review}.flatMap{$0.words.map(\.id)})
            let pool=(review ? store.words:targets).filter{learned.contains($0.id)==review && !shown.contains($0.id)}
            let groups=Dictionary(grouping:pool,by:\.page)
            var seen=Set<Int>()
            for w in pool where seen.insert(w.page).inserted {
                let row=(groups[w.page] ?? []).sorted{($0.chapter,$0.verse,$0.position)<($1.chapter,$1.verse,$1.position)}
                result.append(.init(words:row,block:review ? .manzil:.sabaq,completed:[]))
            }
        }
        full=result
    }
    var body:some View {
        VStack(spacing:6) {
            if store.archive.configuration != nil {
                HStack {Text("Mon programme").font(.headline);Spacer();Button("Tout voir ›"){all=true}.font(.caption.bold())}
                ScrollView(.horizontal,showsIndicators:false) {
                    HStack {ForEach(pages) {p in card(p).frame(width:164)}}
                }
            }
        }.foregroundStyle(Palette.burgundy).padding(.bottom,pages.isEmpty ? 0:8)
        .task(id:"\(store.revision)-\(store.dayKey(store.clock.now()))") {
            await store.prepare();store.ensureCurrentDayPlan()
            guard let plan=store.currentDayPlan else {pages=[];return}
            let map=Dictionary(uniqueKeysWithValues:store.words.map {($0.id,$0)})
            var result=[PlannedPage]()
            for block in [LearningBlock.sabaq,.sabqi,.manzil] {
                let words=plan.ids(block).compactMap {map[$0]}
                let done=store.planningCompleted(on:plan.date,review:block != .sabaq)
                var seen=Set<Int>()
                for w in words where seen.insert(w.page).inserted {
                    result.append(.init(words:words.filter {$0.page==w.page}.sorted {($0.chapter,$0.verse,$0.position)<($1.chapter,$1.verse,$1.position)},block:block,completed:done))
                }
            }
            pages=result
        }
        .sheet(isPresented:$all) {NavigationStack {ScrollView {LazyVStack {ForEach(full.filter{p in search.isEmpty || p.words.first.map{String($0.page)==search || ChapterNames.name($0.chapter).localizedStandardContains(search)}==true}) {card($0)}}.padding()}.task{loadAll()}.searchable(text:$search).navigationTitle("Mon programme").toolbar {Button("Fermer"){all=false}}}}
    }
    @ViewBuilder private func card(_ page:PlannedPage)->some View {
        if let w=page.pending.first ?? page.words.first {
            let study=page.block == .sabaq
            Button {all=false;open(.init(words:page.pending.isEmpty ? page.words:page.pending,block:page.block,scheduledDate:store.clock.now()))} label:{
                VStack(alignment:.leading,spacing:4) {
                    HStack {Label(study ? "À apprendre":"À réviser",systemImage:study ? "book":"arrow.triangle.2.circlepath");Spacer();if page.pending.isEmpty {Image(systemName:"checkmark.circle.fill").foregroundStyle(.green)}}
                    Text(ChapterNames.name(w.chapter)).font(.subheadline.bold()).lineLimit(1)
                    Text("Page \(w.page) · v. \(w.verse)").foregroundStyle(.secondary)
                }.font(.caption).padding(10).background((study ? Palette.brand:Color.green).opacity(0.13),in:RoundedRectangle(cornerRadius:13))
            }
        }
    }
}

@MainActor struct PageJourney:View {
    let number:Int
    let open:(Int,String?)->Void
    @Environment(\.dismiss) private var dismiss
    @State private var store=LearningProgramStore.shared
    @Query private var annotations:[Annotation]
    @State private var practice=false
    private struct Event:Identifiable {
        let id=UUID()
        let date:Date
        let title,detail,word:String
    }
    private var words:[LearningWord] {store.words.filter {$0.page==number}}
    private var results:[LearningResult] {store.archive.results.filter {$0.profileID==store.archive.profileID && $0.passage.words.contains {$0.page==number}}.sorted {$0.completed>$1.completed}}
    private var errors:[LearningPersonalError] {store.archive.errors.filter {$0.profileID==store.archive.profileID && $0.page==number && $0.recognitionError != true}}
    private var events:[Event] {
        let first=results.last {$0.block == .sabaq}?.id
        var entries=results.compactMap {r->Event? in
            let part=r.passage.words.filter {$0.page==number}
            guard let start=part.first,let end=part.last else {return nil}
            let label=r.block != .sabaq ? "Révisée" : r.id==first ? "Première mémorisation":"Apprentissage"
            let detail=start.verseRef+" – "+end.verseRef+(r.unrated==true ? "" : " · "+r.grade.rawValue)
            return Event(date:r.completed,title:label,detail:detail,word:start.id)
        }
        for e in errors {for d in e.dates {entries.append(Event(date:d,title:"Erreur confirmée",detail:e.category+" · "+e.wordID,word:e.wordID))}}
        for a in annotations where a.page==number && a.category==0 && !errors.contains(where:{$0.wordID==a.startID && $0.category==a.note}) {
            entries.append(Event(date:a.created,title:"Erreur annotée",detail:a.startID+" · "+a.note,word:a.startID))
        }
        return entries.sorted {$0.date>$1.date}
    }
    private var targets:[LearningWord] {
        var ids=Set(errors.filter {!$0.corrected}.map(\.wordID))
        ids.formUnion(annotations.filter {$0.page==number && !$0.corrected && ($0.category<=1 || $0.review)}.map(\.startID))
        let refs=Set(ids.map {$0.split(separator:":").prefix(2).joined(separator:":")})
        return words.filter {refs.contains($0.verseRef)}
    }
    var body:some View {
        let list=events,parts=targets
        let status=store.readerStatus(wordIDs:Set(words.map(\.id)))
        ScrollView {VStack(alignment:.leading,spacing:14) {
            if let w=words.first {
                let juz=(try? QuranNavigation.bundled().divisions(chapter:w.chapter,verse:w.verse).juz) ?? 1
                ZStack(alignment:.leading) {
                    SunsetMosque(hour:21).opacity(0.52)
                    VStack(alignment:.leading,spacing:6) {
                        Text(ChapterNames.name(w.chapter)).studyHeading()
                        Text("Page \(number) · Juz \(juz)")
                        Text(status.label(reviewContext:false,now:store.clock.now(),calendar:store.clock.calendar)).font(.caption.bold())
                    }.padding(12).background(.regularMaterial,in:RoundedRectangle(cornerRadius:14))
                }.frame(height:110).clipShape(RoundedRectangle(cornerRadius:18))
            }
            HStack {
                metric(String(results.filter {$0.block != .sabaq}.count),"Révisions")
                metric(String(Set(parts.map(\.verseRef)).count),"À revoir")
                metric(results.first.map {$0.activeSeconds>0 ? "\(Int($0.activeSeconds)/60) min \(Int($0.activeSeconds)%60) s":"—"} ?? "—","Dernière séance")
            }
            let ranked=results.filter{$0.unrated != true}.prefix(8)
            if !ranked.isEmpty {
                VStack(alignment:.leading){
                    Text("Évolution des dernières séances").font(.caption.bold())
                    HStack(alignment:.bottom){
                        ForEach(Array(ranked.reversed())){r in
                            let i=LearningGrade.allCases.firstIndex(of:r.grade) ?? 0
                            RoundedRectangle(cornerRadius:4).fill([Color.red,.orange,.mint,.green][i]).frame(height:CGFloat(i+1)*12).accessibilityLabel(r.grade.rawValue)
                        }
                    }
                }.studyCard()
            }
            Text("Parcours de la page").font(.headline)
            if list.isEmpty {Text("Aucune séance ni erreur sur cette page.").studyCard()}
            ForEach(list) {e in
                Button {dismiss();open(number,e.word)} label:{
                    HStack {VStack(alignment:.leading,spacing:4){Text(e.title).bold();Text(e.detail).foregroundStyle(.secondary)};Spacer();Text(e.date.formatted(date:.abbreviated,time:.shortened)).font(.caption2);Image(systemName:"chevron.right")}.font(.subheadline).studyCard()
                }
            }
            if let next=status.nextReview ?? results.first?.due {Label("Prochaine révision · "+next.formatted(date:.long,time:.omitted),systemImage:"calendar").font(.subheadline).studyCard()}
        }.padding()}.background(Palette.ivory).navigationTitle("Historique de la page").navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge:.bottom) {
            Button(parts.isEmpty ? "Réviser maintenant":"Revoir les passages") {if parts.isEmpty {dismiss();open(number,nil)} else {practice=true}}.buttonStyle(StudyPrimaryButton()).padding().accessibilityIdentifier("page-history-open")
        }.task {await store.prepare()}
        .fullScreenCover(isPresented:$practice){VersePracticeSession(words:parts,title:"Page \(number)")}
    }
    private func metric(_ value:String,_ label:String)->some View {VStack {Text(value).font(.headline);Text(label).font(.caption2)}.frame(maxWidth:.infinity)}
}
