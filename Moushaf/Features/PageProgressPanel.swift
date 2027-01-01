import SwiftUI

extension PageMastery {
    var color:Color {switch self {case .unstarted:Color.gray.opacity(0.10);case .again:Color.red.opacity(0.25);case .fragile:Color.orange.opacity(0.30);case .good:Color.green.opacity(0.24);case .perfect:Color(red:0.31,green:0.59,blue:0.27)}}
}
extension LearningGrade {
    var masteryTitle:String {switch self {case .forgotten:ManualAssessment.again.rawValue;case .difficult:ManualAssessment.hesitant.rawValue;case .correct:ManualAssessment.good.rawValue;case .mastered:ManualAssessment.fluent.rawValue}}
}
private struct StudyDaySelection:Identifiable {let id:Date;let results:[LearningResult]}
@MainActor struct PageProgressPanel:View {
    let store:LearningProgramStore
    let mode:String
    let open:(Int,String?)->Void
    var acquired:Int=0
    @State private var juz=0
    @State private var levels=Set<String>()
    @State private var condition=0
    @State private var practice=[LearningWord]()
    @State private var practicing=false
    @State private var data:PageMasteryStatistics?
    @State private var month=Date()
    @State private var query=""
    @State private var selectedPage:PageStudyRecord?
    @State private var selectedDay:StudyDaySelection?
    private var calendar:Calendar {var value=store.clock.calendar;value.firstWeekday=2;return value}
    private var fingerprint:String {"\(store.revision)-\(store.words.count)"}
    var body:some View {
        ScrollView {
            VStack(alignment:.leading,spacing:14) {
                Text("Ma progression").font(.system(size:23,weight:.bold,design:.serif))
                if let data {
                    if mode=="Calendrier" {calendarCard(data)} else {pageGrid(data)}
                } else {ProgressView().frame(maxWidth:.infinity).padding(25)}
            }.padding(18)
        }.background(Palette.ivory).font(.system(size:13)).foregroundStyle(Palette.burgundy)
            .task(id:fingerprint) {await store.prepare();guard !Task.isCancelled else {return};data=PageMasteryStatistics(words:store.words,archive:store.archive,calendar:calendar)}
            .fullScreenCover(isPresented:$practicing) {VersePracticeSession(words:practice,title:"Pages fragiles",block:.manzil)}
            .sheet(item:$selectedPage) {page in NavigationStack {PageJourney(number:page.id,open:open).toolbar {Button("Fermer"){selectedPage=nil}}}}
            .sheet(item:$selectedDay) {day in NavigationStack {StudyHistoryList(results:day.results,open:open).navigationTitle(day.id.formatted(.dateTime.day().month(.wide).year().locale(Locale(identifier:"fr_FR")))).navigationBarTitleDisplayMode(.inline).toolbar {Button("Fermer") {selectedDay=nil}}}.tint(Palette.burgundy).presentationDetents([.medium,.large])}
    }
    private var recurringPages:Set<Int>{
        Set(store.archive.errors.filter{$0.profileID==store.archive.profileID && !$0.corrected && $0.recognitionError != true && $0.dates.count>1}.map(\.page))
    }
    private func matches(_ p:PageStudyRecord,_ recurring:Set<Int>)->Bool{
        guard (levels.isEmpty || levels.contains(p.status.rawValue)), query.isEmpty || Int(query)==p.id else{return false}
        switch condition {
        case 1:return p.history.contains{calendar.isDateInToday($0.completed)}
        case 2:return !p.history.contains{$0.block != .sabaq}
        case 3:return recurring.contains(p.id)
        default:return true
        }
    }
    private func pageGrid(_ data:PageMasteryStatistics)->some View {
        VStack(alignment:.leading,spacing:13) {
            HStack(spacing:16) {
                ZStack {
                    Circle().stroke(.white.opacity(0.18),lineWidth:7)
                    Circle().trim(from:0,to:CGFloat(acquired)/6236).stroke(.orange,lineWidth:7).rotationEffect(.degrees(-90))
                    Text(String(format:"%.1f %%",Double(acquired)/62.36)).bold()
                }.frame(width:74,height:74)
                VStack(alignment:.leading) {
                    Text("Ma mémorisation").font(.system(size:17,weight:.bold,design:.serif))
                    Text("\(acquired)").font(.title.bold())
                    Text("versets mémorisés").font(.caption)
                }
                Spacer()
            }.padding().foregroundStyle(.white).background(Palette.brand,in:RoundedRectangle(cornerRadius:16))
            HStack {
                Picker("Juz",selection:$juz) {Text("Tous les juz").tag(0);ForEach(1...30,id:\.self) {Text("Juz \($0)").tag($0)}}
                Spacer()
                Menu {
                    Button("Toutes les pages"){levels.removeAll()}
                    ForEach(PageMastery.allCases,id:\.rawValue){ level in
                        Button{if !levels.insert(level.rawValue).inserted {levels.remove(level.rawValue)}}label:{Label(level.rawValue,systemImage:levels.contains(level.rawValue) ? "checkmark.circle.fill":"circle")}
                    }
                } label:{Text(levels.isEmpty ? "Toutes les pages":"\(levels.count) niveaux ▾")}
            }.pickerStyle(.menu).font(.caption)
            let scope=data.pages.filter {juz==0 || data.juzPages[juz]?.contains($0.id)==true}
            let fragilePages=Set(scope.filter {$0.status == .fragile || $0.status == .again}.map(\.id))
            if !fragilePages.isEmpty {
                Button("Réviser les pages fragiles (\(fragilePages.count))") {
                    practice=store.words.filter {fragilePages.contains($0.page)}
                    practicing = !practice.isEmpty
                }.buttonStyle(StudyPrimaryButton())
            }
            TextField("Rechercher une page (1 à 604)",text:$query).keyboardType(.numberPad).textFieldStyle(.roundedBorder).accessibilityIdentifier("progress-page-search")
            Picker("Historique",selection:$condition){
                Text("Tout").tag(0);Text("Aujourd’hui").tag(1);Text("Jamais révisées").tag(2);Text("Récidives").tag(3)
            }.pickerStyle(.menu)
            let repeated=recurringPages
            let plan=store.archive.recoveryPlan
            let held=Set(plan?.ids ?? []).subtracting(plan?.restored.keys.map{$0} ?? [])
            let recovering=Set(store.words.filter{held.contains($0.id)}.map(\.page))
            if !recovering.isEmpty {Label("En réapprentissage",systemImage:"circle.fill").font(.caption).foregroundStyle(.purple)}
            let filtered=scope.filter { matches($0,repeated) }
            Text("\(filtered.count) pages · \(filtered.filter{$0.status == .good || $0.status == .perfect}.count) solides · \(filtered.filter{repeated.contains($0.id)}.count) avec erreurs récurrentes").font(.caption)
            if filtered.isEmpty {Text("Aucune page pour ces filtres.").font(.caption).foregroundStyle(.secondary)}
            LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:5),count:6),spacing:6) {
                ForEach(filtered) {page in
                    Button {selectedPage=page} label:{Text("\(page.id)").font(.system(size:11,weight:.medium)).frame(maxWidth:.infinity,minHeight:34).background(recovering.contains(page.id) ? Color.purple.opacity(0.35) : repeated.contains(page.id) ? Color.red.opacity(0.35) : page.status.color,in:RoundedRectangle(cornerRadius:7)).foregroundStyle(page.status == .perfect && !repeated.contains(page.id) ? .white : Palette.burgundy)}.buttonStyle(.plain).accessibilityIdentifier("page-mastery-\(page.id)").accessibilityLabel("Page \(page.id)").accessibilityValue(page.status.rawValue)
                }
            }
            LazyVGrid(columns:Array(repeating:GridItem(.flexible(),alignment:.leading),count:3),alignment:.leading,spacing:9) {ForEach(PageMastery.allCases,id:\.rawValue) {status in HStack(spacing:4) {Circle().fill(status.color).frame(width:9,height:9);Text(status.rawValue).font(.system(size:10)).lineLimit(2)}}}
            Text("Les couleurs reflètent les dernières validations. Une page partiellement travaillée reste fragile.").font(.system(size:11)).foregroundStyle(.secondary)
        }.studyCard()
    }
    private func calendarCard(_ data:PageMasteryStatistics)->some View {
        let start=calendar.dateInterval(of:.month,for:month)?.start ?? month
        let offset=(calendar.component(.weekday,from:start)-calendar.firstWeekday+7)%7
        let count=calendar.range(of:.day,in:.month,for:month)?.count ?? 30
        return VStack(spacing:15) {
            HStack {Button {moveMonth(-1)} label:{Image(systemName:"chevron.left").frame(width:34,height:34)};Spacer();Text(month.formatted(.dateTime.month(.wide).year().locale(Locale(identifier:"fr_FR"))).capitalized).font(.system(size:15,weight:.semibold,design:.serif));Spacer();Button {moveMonth(1)} label:{Image(systemName:"chevron.right").frame(width:34,height:34)}}
            LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:4),count:7),spacing:7) {
                ForEach(Array(["Lun","Mar","Mer","Jeu","Ven","Sam","Dim"].enumerated()),id:\.offset) {_,name in Text(name).font(.system(size:10)).foregroundStyle(.secondary)}
                ForEach(0..<(offset+count),id:\.self) {slot in
                    if slot<offset {Color.clear.frame(height:39)}
                    else if let date=calendar.date(byAdding:.day,value:slot-offset,to:start) {
                        let number=data.count(on:date),today=calendar.isDate(date,inSameDayAs:store.clock.now())
                        Button {selectedDay=StudyDaySelection(id:date,results:data.sessions(on:date,calendar:calendar))} label:{VStack(spacing:2) {Text("\(slot-offset+1)").font(.system(size:12,weight:.medium));if number>0 {Image(systemName:"checkmark.circle.fill").font(.system(size:10)).foregroundStyle(today ? .white : .green)} else {Color.clear.frame(height:10)}}.frame(maxWidth:.infinity,minHeight:39).background(today ? Palette.brand : Palette.ivory,in:RoundedRectangle(cornerRadius:8)).foregroundStyle(today ? .white : Palette.burgundy)}.buttonStyle(.plain).accessibilityLabel(date.formatted(date:.complete,time:.omitted)).accessibilityValue("\(number) séance\(number==1 ? "" : "s")").accessibilityIdentifier("calendar-day-\(dateKey(date))")
                    }
                }
            }
            Text("Touche une date pour consulter les séances validées.").font(.system(size:11)).foregroundStyle(.secondary)
        }.studyCard()
    }
    private func dateKey(_ date:Date)->String {String(format:"%04d-%02d-%02d",calendar.component(.year,from:date),calendar.component(.month,from:date),calendar.component(.day,from:date))}
    private func moveMonth(_ value:Int) {if let date=calendar.date(byAdding:.month,value:value,to:calendar.dateInterval(of:.month,for:month)?.start ?? month) {month=date}}
}
@MainActor private struct PageStudyHistoryView:View {
    let page:PageStudyRecord
    let open:(Int,String?)->Void
    let store:LearningProgramStore
    private var recurring:Int {
        let errors=store.archive.errors.filter {$0.profileID==store.archive.profileID && $0.page==page.id && $0.recognitionError != true}
        return Dictionary(grouping:errors,by:\.wordID).values.filter {$0.flatMap(\.dates).count>1}.count
    }
    private var evolution:some View {
        VStack(alignment:.leading,spacing:6) {
            Text("\(page.history.filter {$0.block != .sabaq}.count) révisions · \(recurring) erreurs récurrentes").font(.caption.bold())
            if !page.history.isEmpty {
                Text("Évolution des dernières séances").font(.subheadline.bold())
                HStack(alignment:.bottom,spacing:5) {
                    ForEach(Array(page.history.prefix(8).reversed())) {result in
                        let rank=LearningGrade.allCases.firstIndex(of:result.grade) ?? 0
                        RoundedRectangle(cornerRadius:4).fill([Color.red,.orange,.mint,.green][rank]).frame(height:CGFloat(rank+1)*13)
                            .accessibilityLabel(result.grade.masteryTitle)
                    }
                }
                Text("Du plus ancien au plus récent · 4 niveaux").font(.caption2)
            }
            if let date=store.readerStatus(wordIDs:Set(store.words.filter {$0.page==page.id}.map(\.id))).nextReview {
                Text("Prochaine révision · "+StudyDateLabel.date(date,now:store.clock.now(),calendar:store.clock.calendar)).font(.caption.bold())
            }
        }.frame(maxWidth:.infinity,alignment:.leading).padding(.horizontal)
    }
    @Environment(\.dismiss) private var dismiss
    var body:some View {
        NavigationStack {
            VStack(spacing:10) {
                HStack {Circle().fill(page.status.color).frame(width:12,height:12);Text(page.status.rawValue).font(.system(size:14,weight:.semibold));Spacer()}.padding(.horizontal,18).padding(.top,12)
                evolution
                StudyHistoryList(results:page.history,page:page.id,open:open)
                Button {dismiss();open(page.id,nil)} label:{Label("Réviser maintenant",systemImage:"book").font(.system(size:14,weight:.semibold)).frame(maxWidth:.infinity).padding(12).background(Palette.brand,in:RoundedRectangle(cornerRadius:11)).foregroundStyle(.white)}.padding(.horizontal,18).padding(.bottom,12).accessibilityIdentifier("page-history-open")
            }.background(Palette.ivory).navigationTitle("Page \(page.id)").navigationBarTitleDisplayMode(.inline).toolbar {Button("Fermer") {dismiss()}}
        }.tint(Palette.burgundy).presentationDetents([.large])
    }
}
@MainActor private struct StudyHistoryList:View {
    let results:[LearningResult]
    var page:Int?=nil
    let open:(Int,String?)->Void
    @Environment(\.dismiss) private var dismiss
    var body:some View {
        List {
            if results.isEmpty {Text("Aucune séance validée pour le moment.").font(.system(size:13)).foregroundStyle(.secondary)}
            ForEach(results) {result in
                Button {if let first=result.passage.words.first(where:{page==nil || $0.page==page}) {dismiss();open(first.page,first.id)}} label:{VStack(alignment:.leading,spacing:5) {
                    HStack {Text(result.block == .sabaq ? "Apprentissage terminé" : "Révision terminée").font(.system(size:12,weight:.semibold));Spacer();Text(result.completed,format:.dateTime.day().month().hour().minute()).font(.system(size:10)).foregroundStyle(.secondary)}
                    Text(result.passage.label).font(.system(size:13)).lineLimit(2)
                    Text(result.grade.masteryTitle).font(.system(size:11)).foregroundStyle(.secondary)
                    Text("Révision prévue : \(result.due.formatted(date:.abbreviated,time:.omitted))").font(.system(size:10)).foregroundStyle(.secondary)
                }.padding(.vertical,3).foregroundStyle(Palette.burgundy)}.accessibilityIdentifier("validated-session-\(result.id)")
            }
        }.scrollContentBackground(.hidden).background(Palette.ivory)
    }
}
