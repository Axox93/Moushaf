import SwiftUI

struct StudySessionDestination:Identifiable {
    let id=UUID();let words:[LearningWord];let block:LearningBlock
    var scheduledDate:Date?=nil
    var isRecovery=false
    var title:String {isRecovery ? "Réapprentissage" : block == .sabaq ? "Mon apprentissage" : "Ma révision"}
    var wordIDs:Set<String> {Set(words.map(\.id))}
    var chapters:[Int] {var seen:Set<Int>=[];return words.map(\.chapter).filter {seen.insert($0).inserted}}
    func passage(chapter:Int)->RecitationPassage? {
        let segment=words.filter {$0.chapter==chapter}.sorted {($0.verse,$0.position)<($1.verse,$1.position)}
        guard let first=segment.first,let last=segment.last else {return nil}
        return .init(chapter:chapter,firstVerse:first.verse,lastVerse:last.verse,firstWord:first.position,lastWord:last.position)
    }
    func nextChapter(after chapter:Int)->Int? {guard let index=chapters.firstIndex(of:chapter),chapters.indices.contains(index+1) else {return nil};return chapters[index+1]}
}
enum PlanningScope:String,Identifiable {
    case all="Mon planning",learning="Apprendre",review="Réviser",recent="Acquis récents"
    var id:String {rawValue}
}
@MainActor struct WeeklyPlanningView:View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var store:LearningProgramStore
    let open:(Int)->Void
    var scope:PlanningScope = .all
    var inlineReader=false
    @State private var selecting=false
    @State private var picked=Set<String>()
    @State private var undoIDs=Set<UUID>()
    @State private var batch=false
    private func resetSelection(){selecting=false;picked=[];batch=false}
    private func submit(_ part:StudySessionDestination,_ grade:ManualAssessment)throws {
        if batch {
            let recent=Set(words(.sabqi).map(\.id))
            var groups=[(Set<String>,LearningBlock)]()
            for item in parts(part.words,block:.manzil) {
                groups.append((item.wordIDs.intersection(recent),.sabqi))
                groups.append((item.wordIDs.subtracting(recent),.manzil))
            }
            undoIDs=try store.validateReviews(groups,on:selected,assessment:grade)
            resetSelection()
        }else{try store.validatePlanning(wordIDs:part.wordIDs,block:part.block,assessment:grade,scheduled:selected)}
    }
    @State private var selected=Calendar.current.startOfDay(for:Date())
    @State private var week=Calendar.current.dateInterval(of:.weekOfYear,for:Date())?.start ?? Date()
    @State private var forecast:[DailyStudyGroup]=[]
    @State private var session:StudySessionDestination?
    @State private var learningFilter=0
    @State private var reviewFilter=0
    @State private var recentFilter=0
    @State private var selectedBlock:LearningBlock = .manzil
    @State private var validationPart:StudySessionDestination?
    @State private var undoPart:StudySessionDestination?
    @State private var undoPresented=false
    @State private var actionError:String?
    @State private var message:String?

    private var fingerprint:String {"\(store.revision)-\(store.words.count)-\(store.dayKey(store.clock.now()))"}
    private var days:[Date] {(0..<7).compactMap {Calendar.current.date(byAdding:.day,value:$0,to:week)}}
    private func words(_ block:LearningBlock)->[LearningWord] {
        let cal=store.clock.calendar
        if let plan=(store.archive.dailyPlans ?? []).last(where:{$0.profileID==store.archive.profileID && cal.isDate($0.date,inSameDayAs:selected)}) {let ids=Set(plan.ids(block));let lookup=Dictionary(uniqueKeysWithValues:store.words.filter{ids.contains($0.id)}.map{($0.id,$0)});return plan.ids(block).compactMap{lookup[$0]}}
        if selected<cal.startOfDay(for:store.clock.now()) {var seen:Set<String>=[];return store.archive.results.filter {$0.profileID==store.archive.profileID && $0.block==block && !$0.wasDeclared && cal.isDate($0.completed,inSameDayAs:selected)}.flatMap(\.passage.words).filter {seen.insert($0.id).inserted}}
        return forecast.filter {$0.block==block && cal.isDate($0.date,inSameDayAs:selected)}.flatMap(\.words)
    }
    private func completed(_ ids:Set<String>,review:Bool)->Int {let done=store.planningCompleted(on:selected,review:review);let verses=Dictionary(grouping:store.words.filter {ids.contains($0.id)},by:{"\($0.chapter):\($0.verse)"});return verses.values.filter {$0.allSatisfy {done.contains($0.id)}}.count}
    var body:some View {
        ScrollView {VStack(alignment:.leading,spacing:18) {
            MemoryTestEntry(store:store)
            VStack(spacing:16) {
                HStack {Button {moveWeek(-7)} label:{Image(systemName:"chevron.left").frame(width:40,height:36)};Spacer();Text(week.formatted(.dateTime.month(.wide).year())).font(.headline);Spacer();Button {moveWeek(7)} label:{Image(systemName:"chevron.right").frame(width:40,height:36)}}
                HStack(spacing:4) {ForEach(days,id:\.self) {date in let active=Calendar.current.isDate(date,inSameDayAs:selected);Button {selected=date} label:{VStack(spacing:10) {Text(date,format:.dateTime.weekday(.narrow)).font(.caption);Text(date,format:.dateTime.day()).font(.headline)}.frame(maxWidth:.infinity).padding(.vertical,10).background(active ? .white.opacity(0.18) : Color.clear,in:RoundedRectangle(cornerRadius:13))}.accessibilityLabel(date.formatted(date:.complete,time:.omitted))}}
            }.padding(12).background(Palette.brand,in:RoundedRectangle(cornerRadius:20)).foregroundStyle(.white)
            Text(selected.formatted(date:.complete,time:.omitted).capitalized).studyHeading()
            if scope == .all || scope == .learning {dayCard(title:"Apprendre",block:.sabaq,items:words(.sabaq))}
            if scope != .learning {revisionCard}
            if selected>store.clock.calendar.startOfDay(for:store.clock.now()) {Text(scope == .review ? "Le cycle principal suit l’ordre du Moushaf. Les nouveaux acquis sont suivis séparément." : scope == .learning ? "Prévision si les séances précédentes sont terminées." : "Prévision : les passages d’apprentissage supposent les séances précédentes terminées. Le cycle principal suit l’ordre du Moushaf. Les nouveaux acquis sont suivis séparément.").font(.caption).foregroundStyle(.secondary)}
            if selected>store.clock.adding(30,to:store.clock.day(store.clock.now())) {Text("Les prévisions détaillées couvrent les 31 prochains jours.").font(.subheadline).foregroundStyle(.secondary)}
        }.padding(18)}.background(Palette.ivory).navigationTitle(scope.rawValue).navigationBarTitleDisplayMode(.inline)
        .onChange(of:selected){resetSelection();undoIDs=[];message=nil}
        .onChange(of:reviewFilter){picked=[]}
        .safeAreaInset(edge:.bottom){
            if selecting {
                Button("Valider les passages (\(picked.count))"){
                    let rows=parts(words(selectedBlock),block:selectedBlock)
                    let subset=rows.filter{picked.contains(groupKey($0))}.flatMap(\.words)
                    batch=true;validationPart = .init(words:subset,block:selectedBlock)
                }.buttonStyle(StudyPrimaryButton()).disabled(picked.isEmpty).padding().background(Palette.ivory)
            }else if !undoIDs.isEmpty {
                Button("Annuler la validation groupée",systemImage:"arrow.uturn.backward"){
                    do{try store.undoReviews(undoIDs);undoIDs=[];message="Validation annulée"}catch{actionError=error.localizedDescription}
                }.padding().frame(maxWidth:.infinity).background(Palette.ivory)
            }
        }
        .task(id:fingerprint) {await store.prepare();store.ensureCurrentDayPlan();forecast=PlannedLearning.grouped(store.forecast(days:31))}
        .fullScreenCover(item:$session) {target in if let first=target.words.first {ReaderView(initialPage:first.page,initialReference:first.id,studySession:target)}}
        .sheet(item:$validationPart) {part in
            VStack(alignment:.leading,spacing:12) {
                Text(part.block == .sabaq ? "Valider mon apprentissage" : "Valider ma révision").font(.headline)
                ForEach(ManualAssessment.allCases) {assessment in
                    Button(assessment.rawValue) {
                        do {try submit(part,assessment);message=selected>store.clock.day(store.clock.now()) ? "Avance enregistrée pour demain":"Validation enregistrée";validationPart=nil}
                        catch {actionError=error.localizedDescription;validationPart=nil}
                    }.font(.subheadline).padding(10)
                }
            }.padding(20).presentationDetents([.height(310)]).presentationDragIndicator(.visible)
        }
        .confirmationDialog("Annuler la validation de cette partie ?",isPresented:$undoPresented,titleVisibility:.visible) {
            Button("Annuler la validation",role:.destructive) {
                guard let part=undoPart else {return}
                do {try store.undoPlanning(wordIDs:part.wordIDs,review:part.block != .sabaq,on:selected);message="Validation annulée"} catch {actionError=error.localizedDescription}
                undoPart=nil
            }
        }
        .alert("Validation impossible",isPresented:Binding(get:{actionError != nil},set:{if !$0 {actionError=nil}})) {Button("Fermer") {actionError=nil}} message:{Text(actionError ?? "")}
        .onReceive(NotificationCenter.default.publisher(for:Notification.Name("TilawaReturnHome"))) {_ in session=nil;dismiss()}
    }
    private var canWork:Bool {
        let d=store.clock.day(selected),today=store.clock.day(store.clock.now())
        return d==today || d==store.clock.adding(1,to:today)
    }
    private func moveWeek(_ amount:Int) {if let next=Calendar.current.date(byAdding:.day,value:amount,to:week) {week=next;selected=next}}
    private func groupKey(_ part:StudySessionDestination)->String{
        guard let w=part.words.first else{return ""}
        return "\(w.chapter):\(w.page)"
    }
    private func togglePart(_ part:StudySessionDestination){
        let key=groupKey(part)
        if !picked.insert(key).inserted {picked.remove(key)}
    }
    private var revisionCard:some View {
        VStack(spacing:16){
            if scope != .recent {reviewSection(.manzil)}
            if scope != .review {reviewSection(.sabqi)}
        }
    }
    private func reviewSection(_ block:LearningBlock)->some View {
        let recent=block == .sabqi
        let all=store.orderedReviews(words(block),on:selected)
        let editing=selecting && selectedBlock==block
        return VStack(alignment:.leading,spacing:14) {
            HStack{
                Label(recent ? "Révision des apprentissages récents":"Réviser",systemImage:recent ? "clock.arrow.circlepath":"arrow.triangle.2.circlepath")
                    .accessibilityIdentifier(recent ? "heading-Récents":"heading-Réviser")
                    .font(.system(size:recent ? 18:22,weight:.bold,design:.serif))
                Spacer()
                if canWork && !all.isEmpty && (!selecting || editing) {
                    Button(editing ? "Annuler":"Sélectionner"){
                        if editing {resetSelection()}else{
                            selectedBlock=block
                            if recent {recentFilter=1}else{reviewFilter=1}
                            selecting=true
                        }
                    }.font(.subheadline)
                }
            }
            if recent {Text("J+1, J+3, J+7, puis chaque semaine jusqu’au prochain cycle. En plus de ton objectif.").font(.caption).foregroundStyle(.secondary)}
            if editing {
                let done=store.planningCompleted(on:selected,review:true)
                let keys=Set(parts(all,block:block).filter{!$0.wordIDs.isSubset(of:done)}.map{groupKey($0)})
                Button(picked==keys ? "Tout désélectionner":"Tout sélectionner"){picked=picked==keys ? []:keys}.font(.subheadline).disabled(keys.isEmpty)
            }
            totals(all,review:true)
            if !editing {filters(all,review:true,recent:recent)}
            if all.isEmpty {Text(recent ? "Aucun apprentissage récent à revoir ce jour.":"Aucune révision prévue ce jour.").foregroundStyle(.secondary)}
            passages(all,block:block)
            if !selecting {sessionButton(all,block:block)}
        }.studyCard().accessibilityIdentifier(recent ? "daily-recent-card":"daily-revision-card")
    }
    private func dayCard(title:String,block:LearningBlock,items:[LearningWord])->some View {
        VStack(alignment:.leading,spacing:14) {Label(title,systemImage:"book").accessibilityIdentifier("heading-Apprendre").font(.system(size:22,weight:.bold,design:.serif));totals(items,review:false);filters(items,review:false);if items.isEmpty {Text("Aucun nouvel apprentissage prévu ce jour.").foregroundStyle(.secondary)};passages(items,block:block);sessionButton(items,block:block)}.studyCard()
    }
    private func totals(_ items:[LearningWord],review:Bool)->some View {
        let total=Set(items.map {"\($0.chapter):\($0.verse)"}).count
        let done=completed(Set(items.map(\.id)),review:review)
        let ids=store.planningCompleted(on:selected,review:review)
        let pages=Dictionary(grouping:items,by:\.page)
        let count=pages.values.filter {$0.allSatisfy {ids.contains($0.id)}}.count
        return VStack(alignment:.leading,spacing:8) {
            HStack {
                Text("\(done) / \(total) versets").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Text("\(count) / \(pages.count) pages").font(.caption.bold()).foregroundStyle(.green).padding(6).background(.green.opacity(0.08),in:Capsule())
            }
            ProgressView(value:Double(done),total:Double(max(1,total))).tint(Palette.burgundy)
            if let message {Text(message).font(.caption).foregroundStyle(.green)}
        }
    }
    private func parts(_ items:[LearningWord],block:LearningBlock)->[StudySessionDestination] {
        var keys:[String]=[],groups:[String:[LearningWord]]=[:]
        for word in items {
            let key="\(word.chapter):\(word.page)"
            if groups[key]==nil {keys.append(key)}
            groups[key,default:[]].append(word)
        }
        return keys.compactMap {key in groups[key].map {StudySessionDestination(words:$0,block:block,scheduledDate:selected)}}
    }
    private func filters(_ items:[LearningWord],review:Bool,recent:Bool=false)->some View {
        let done=store.planningCompleted(on:selected,review:review)
        let groups=parts(items,block:review ? .manzil : .sabaq)
        let finished=groups.filter {$0.wordIDs.isSubset(of:done)}.count
        let titles=["Toutes (\(groups.count))",review ? "À réviser (\(groups.count-finished))" : "À apprendre (\(groups.count-finished))",review ? "Révisées (\(finished))" : "Apprises (\(finished))"]
        let binding=recent ? $recentFilter:review ? $reviewFilter : $learningFilter
        return Picker("Afficher",selection:binding) {ForEach(0..<3,id:\.self) {Text(titles[$0]).tag($0)}}.pickerStyle(.segmented)
    }
    private func passages(_ items:[LearningWord],block:LearningBlock,recentIDs:Set<String>=[])->some View {
        let review=block != .sabaq
        let ids=store.planningCompleted(on:selected,review:review)
        let filter=block == .sabqi ? recentFilter:review ? reviewFilter : learningFilter
        let groups=parts(items,block:block).map {part -> StudySessionDestination in
            guard review,part.wordIDs.isSubset(of:recentIDs) else {return part}
            return .init(words:part.words,block:.sabqi,scheduledDate:selected)
        }
        return ForEach(groups.indices,id:\.self) {index in
            let part=groups[index]
            let done=part.wordIDs.isSubset(of:ids)
            if filter==0 || (filter==1 && !done) || (filter==2 && done) {
                if let first=part.words.first,let last=part.words.last {
                    HStack(spacing:8) {
                        Button {if review && selecting && selectedBlock==block {togglePart(part)}else if inlineReader || selected>store.clock.day(store.clock.now()) && canWork {session=part}else{open(first.page)}} label:{
                            VStack(alignment:.leading,spacing:5) {
                                HStack{Text(ChapterNames.name(first.chapter)).font(.subheadline.bold());if part.block == .sabqi {Text("Récente").font(.caption2).foregroundStyle(.secondary)}}
                                Text("Versets \(first.verse)–\(last.verse) · p. \(first.page)").font(.caption).foregroundStyle(.secondary)
                                Label(done && selected>store.clock.day(store.clock.now()) ? "Faite en avance":done ? (review ? (store.clock.calendar.isDateInToday(selected) ? "Révisée aujourd’hui" : "Révisée") : "Apprentissage terminé") : (review ? "À réviser" : "À apprendre"),systemImage:done ? "checkmark" : "clock").font(.system(size:10,weight:.medium)).foregroundStyle(done ? .green : .orange)
                            }.frame(maxWidth:.infinity,alignment:.leading)
                        }.buttonStyle(.plain)
                        if review && selecting && selectedBlock==block {
                            Button{togglePart(part)}label:{Image(systemName:picked.contains(groupKey(part)) ? "checkmark.circle.fill":"circle").font(.title2).frame(width:44,height:44)}.accessibilityLabel("Sélectionner ce passage")
                        }else{
                        Button {
                            batch=false
                            if done {undoPart=part;undoPresented=true} else {validationPart=part}
                        } label:{
                            HStack(spacing:-6) {Image(systemName:done ? "checkmark" : "checkmark");if done && review {Image(systemName:"checkmark")}}
                                .font(.system(size:16,weight:.semibold)).foregroundStyle(done ? .green : .white).frame(width:40,height:38).background(done ? Color.green.opacity(0.08) : Palette.brand,in:RoundedRectangle(cornerRadius:11))
                        }.buttonStyle(.plain).disabled(!canWork)
                        .accessibilityLabel(done ? "Annuler la validation" : "Valider cette partie")
                        .accessibilityIdentifier("planning-validate-\(block.rawValue)-\(first.id)")
                        }
                    }.padding(8).background(done ? Color.green.opacity(0.06) : .clear,in:RoundedRectangle(cornerRadius:11))
                    Divider()
                }
            }
        }
    }
    @ViewBuilder private func sessionButton(_ items:[LearningWord],block:LearningBlock)->some View {if !items.isEmpty,canWork {Button("Réciter la séance",systemImage:"mic") {let done=store.planningCompleted(on:selected,review:block != .sabaq);let pending=items.filter {!done.contains($0.id)};session = .init(words:pending.isEmpty ? items : pending,block:block,scheduledDate:selected)}.buttonStyle(StudyPrimaryButton()).accessibilityIdentifier(block == .sabaq ? "planning-recite-learning" : "planning-recite-review")}}
}
