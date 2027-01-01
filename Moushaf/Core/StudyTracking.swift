import Foundation

enum ManualAssessment:String,CaseIterable,Identifiable {
    case again="À retravailler",hesitant="Encore fragile",good="Bien maîtrisée",fluent="Parfaitement maîtrisée"
    var id:String {rawValue}
    var grade:LearningGrade {switch self {case .fluent:.mastered;case .good:.correct;case .hesitant:.difficult;case .again:.forgotten}}
    var detail:String {switch self {case .again:"Plusieurs oublis ou hésitations";case .hesitant:"Quelques erreurs ou aides";case .good:"Récitation fluide, presque sans erreur";case .fluent:"Récitation sans aide ni erreur"}}
}
struct ReadingSessionRecord:Codable,Identifiable {
    let id:UUID
    let profileID:UUID
    let started:Date
    var updated:Date
    var pages:[Int]
    var seconds:Double
}
struct DailyStudyPlan:Codable,Identifiable {
    let profileID:UUID
    let date:Date
    let learning:[String]
    var recent:[String]
    let acquired:[String]
    var schedulerVersion:Int?=nil
    var rotationStart:Date?=nil
    var id:String {"\(profileID)-\(date.timeIntervalSince1970)"}
    func pendingWords(review:Bool,completed:Set<String>,words:[LearningWord])->[LearningWord]{
        let pending=Set(review ? recent+acquired:learning).subtracting(completed)
        if review {return words.filter{pending.contains($0.id)}}
        let lookup=Dictionary(uniqueKeysWithValues:words.filter{pending.contains($0.id)}.map{($0.id,$0)})
        return learning.compactMap{lookup[$0]}
    }
    func nextSession(review:Bool,completed:Set<String>)->(block:LearningBlock,ids:Set<String>)? {
        let blocks:[LearningBlock]=review ? [.manzil,.sabqi] : [.sabaq]
        for block in blocks {
            let remaining=Set(ids(block)).subtracting(completed)
            if !remaining.isEmpty {return (block,remaining)}
        }
        return nil
    }
    func ids(_ block:LearningBlock)->[String] {switch block {case .sabaq:learning;case .sabqi:recent;case .manzil:acquired}}
}
enum SignalReviewStatus:String,CaseIterable,Identifiable {
    case unchecked="Signalement non vérifié",success="Verset récité à nouveau avec succès",falseAlarm="Erreur de reconnaissance vocale"
    var id:String {rawValue}
}
extension LearningPersonalError {
    var status:SignalReviewStatus {recognitionError==true ? .falseAlarm : corrected || successfulVerse==true || (manualCorrection==true && (successfulReads ?? 0)>0) ? .success : .unchecked}
    var reference:String {wordID.split(separator:":").prefix(2).joined(separator:":")}
    var chapter:Int {Int(wordID.split(separator:":").first ?? "") ?? 1}
    var verse:Int {Int(wordID.split(separator:":").dropFirst().first ?? "") ?? 1}
}

/// One canonical latest result per word handles overlapping manual page/verse
/// validations without counting an old passage as overdue after it was revised.
struct StudyWordIndex {
    let known:Set<String>
    let latest:[String:LearningResult]
    let acquired:[String:Date]
    init(_ archive:LearningArchive) {
        var known:Set<String>=[],latest:[String:LearningResult]=[:],dates:[String:Date]=[:]
        for result in archive.results.filter({$0.profileID==archive.profileID}).sorted(by:{$0.completed<$1.completed}) {
            for word in result.activeWords {
                latest[word.id]=result
                if result.block == .sabaq && result.grade != .forgotten {known.insert(word.id);if dates[word.id]==nil {dates[word.id]=result.completed}}
            }
        }
        self.known=known;self.latest=latest;acquired=dates
    }
    func dueWords(_ words:[LearningWord],before date:Date)->[LearningWord] {words.filter {known.contains($0.id) && (latest[$0.id]?.due ?? .distantFuture)<date}}
}
struct DailyStudyGroup:Identifiable {
    let date:Date
    let block:LearningBlock
    let words:[LearningWord]
    var id:String {"\(date.timeIntervalSince1970)-\(block.rawValue)"}
    var passage:LearningPassage {.init(words:words)}
    var verses:Int {Set(words.map {"\($0.chapter):\($0.verse)"}).count}
}
extension PlannedLearning {
    static func grouped(_ items:[PlannedLearning],calendar:Calendar = .current)->[DailyStudyGroup] {
        let grouped=Dictionary(grouping:items,by:{"\(calendar.startOfDay(for:$0.date).timeIntervalSince1970)-\($0.block.rawValue)"})
        return grouped.values.compactMap {items in
            guard let first=items.first else {return nil}
            var seen:Set<String>=[]
            let ordered=items.flatMap(\.passage.words).filter {seen.insert($0.id).inserted}
            let words=first.block == .sabaq ? ordered:ordered.sorted {($0.chapter,$0.verse,$0.position)<($1.chapter,$1.verse,$1.position)}
            return DailyStudyGroup(date:calendar.startOfDay(for:first.date),block:first.block,words:words)
        }.sorted {($0.date,$0.block.rawValue)<($1.date,$1.block.rawValue)}
    }
}
@MainActor extension LearningProgramStore {
    func planningCompleted(on date:Date,review:Bool)->Set<String> {
        Set(archive.results.filter {
            $0.profileID==archive.profileID && !$0.wasDeclared && ($0.block != .sabaq)==review &&
            (!review || clock.day(date)<clock.day(archive.restartAt ?? date) || $0.completed >= (archive.restartAt ?? .distantPast)) && (review || $0.grade != .forgotten) && clock.calendar.isDate($0.planningDay,inSameDayAs:date)
        }.flatMap {$0.passage.words.map(\.id)})
    }
    func validatePlanning(wordIDs:Set<String>,block:LearningBlock,assessment:ManualAssessment,scheduled:Date?=nil)throws {
        try validateManual(wordIDs:wordIDs,block:block,assessment:assessment,scheduled:scheduled,fromPlanning:true)
    }
    private func reserveNextDay(_ ids:Set<String>,block:LearningBlock,scheduled:Date?,next:inout LearningArchive)->Date?{
        let tomorrow=clock.adding(1,to:clock.now())
        if let scheduled,clock.day(scheduled) != tomorrow {return nil}
        if scheduled==nil,let today=currentDayPlan {
            let todayIDs=Set(block == .sabaq ? today.learning:today.recent+today.acquired)
            if !todayIDs.isDisjoint(with:ids){return nil}
        }
        var plan=(archive.dailyPlans ?? []).last{$0.profileID==archive.profileID && clock.day($0.date)==tomorrow}
        if plan==nil {
            let preview=forecast(days:2).filter{clock.day($0.date)==tomorrow}
            func keys(_ b:LearningBlock)->[String]{preview.filter{$0.block==b}.flatMap{$0.passage.words.map(\.id)}}
            plan=DailyStudyPlan(profileID:archive.profileID,date:tomorrow,learning:keys(.sabaq),recent:keys(.sabqi),acquired:keys(.manzil),schedulerVersion:2)
        }
        guard let plan,ids.isSubset(of:Set(block == .sabaq ? plan.learning:plan.recent+plan.acquired)) else{return nil}
        next.dailyPlans=(next.dailyPlans ?? []).filter{$0.id != plan.id}+[plan]
        return tomorrow
    }
    func validateReviews(_ groups:[(Set<String>,LearningBlock)],on date:Date,assessment:ManualAssessment)throws ->Set<UUID>{
        ensureCurrentDayPlan()
        var next=archive,seen=planningCompleted(on:date,review:true),created=Set<UUID>()
        let lookup=Dictionary(uniqueKeysWithValues:words.map{($0.id,$0)})
        for (ids,block) in groups {
            guard block != .sabaq else{throw CocoaError(.fileReadCorruptFile)}
            let pending=ids.subtracting(seen)
            if pending.isEmpty {continue}
            let part=pending.compactMap{lookup[$0]}.sorted{($0.chapter,$0.verse,$0.position)<($1.chapter,$1.verse,$1.position)}
            guard part.count==pending.count else{throw CocoaError(.fileReadCorruptFile)}
            let planned=reserveNextDay(pending,block:block,scheduled:date,next:&next)
            guard clock.day(date)==clock.day(clock.now()) || planned != nil else{throw CocoaError(.fileReadCorruptFile)}
            let interval=manualReviewInterval(wordIDs:pending,assessment:assessment)
            let id=UUID()
            next.results.append(.init(id:id,profileID:archive.profileID,passage:.init(words:part),block:block,grade:assessment.grade,completed:clock.now(),due:clock.adding(interval,to:planned ?? clock.now()),interval:interval,activeSeconds:0,hints:[],note:"Validation depuis le planning",manualValidation:true,unrated:false,plannedFor:planned))
            seen.formUnion(pending)
            created.insert(id)
        }
        if !created.isEmpty {try commit(next)}
        return created
    }
    func undoReviews(_ ids:Set<UUID>)throws {
        var next=archive
        next.results.removeAll{ids.contains($0.id) && $0.profileID==archive.profileID && $0.block != .sabaq && $0.manualValidation==true}
        try commit(next)
    }
    func undoPlanning(wordIDs:Set<String>,review:Bool,on date:Date)throws {
        var next=archive
        next.results=archive.results.compactMap {result in
            guard result.profileID==archive.profileID,!result.wasDeclared,(result.block != .sabaq)==review,
                  clock.calendar.isDate(result.planningDay,inSameDayAs:date),
                  result.passage.words.contains(where:{wordIDs.contains($0.id)}) else {return result}
            let remaining=result.passage.words.filter {!wordIDs.contains($0.id)}
            guard !remaining.isEmpty else {return nil}
            let fraction=Double(remaining.count)/Double(max(1,result.passage.words.count))
            return LearningResult(id:result.id,profileID:result.profileID,passage:.init(words:remaining),block:result.block,grade:result.grade,completed:result.completed,due:result.due,interval:result.interval,activeSeconds:result.activeSeconds*fraction,hints:result.hints,note:result.note,localizedWords:result.localizedWords?.filter {!wordIDs.contains($0)},declared:result.declared,manualValidation:result.manualValidation,unrated:result.unrated,retired:result.retired,plannedFor:result.plannedFor)
        }
        try commit(next)
    }
    func manualReviewInterval(wordIDs:Set<String>,assessment:ManualAssessment)->Int {
        let index=reviewWordIndex
        let previous=wordIDs.compactMap {index.latest[$0]?.interval}
        return LearningSchedule.interval(grade:assessment.grade,previous:previous.count==wordIDs.count ? previous.min() : nil,overrides:archive.configuration?.reviewIntervals)
    }
    func validateManual(wordIDs:Set<String>,block:LearningBlock,assessment:ManualAssessment,minutes:Int=0,activeSeconds:Double?=nil,id:UUID=UUID(),unrated:Bool=false,scheduled:Date?=nil,fromPlanning:Bool=false)throws {
        guard error==nil else {throw CocoaError(.fileWriteUnknown)}
        guard !archive.results.contains(where:{$0.id==id}) else {return}
        let selected=words.filter {wordIDs.contains($0.id)}
        let seconds=activeSeconds ?? Double(minutes*60)
        guard !selected.isEmpty,selected.count==wordIDs.count,(0...1440).contains(minutes),seconds.isFinite,(0...86400).contains(seconds) else {throw CocoaError(.fileReadCorruptFile)}
        ensureCurrentDayPlan()
        var next=archive
        let interval=manualReviewInterval(wordIDs:wordIDs,assessment:assessment)
        let planned=reserveNextDay(wordIDs,block:block,scheduled:scheduled,next:&next)
        if let scheduled,clock.day(scheduled)>clock.day(clock.now()),planned==nil {throw CocoaError(.fileReadCorruptFile)}
        next.results.append(.init(id:id,profileID:archive.profileID,passage:.init(words:selected),block:block,grade:assessment.grade,completed:clock.now(),due:clock.adding(interval,to:planned ?? clock.now()),interval:interval,activeSeconds:seconds,hints:[],note:fromPlanning ? "Validation depuis le planning":unrated ? "Validation sans évaluation":"Validation manuelle · \(assessment.rawValue)",manualValidation:true,unrated:unrated,plannedFor:planned))
        if !fromPlanning,!unrated,block != .sabaq,(assessment == .fluent || assessment == .good) {
            for i in next.errors.indices where next.errors[i].profileID==archive.profileID && wordIDs.contains(next.errors[i].wordID) && next.errors[i].recognitionError != true && !next.errors[i].corrected {
                next.errors[i].successfulReads=min(2,(next.errors[i].successfulReads ?? 0)+1);next.errors[i].corrected=next.errors[i].successfulReads==2;next.errors[i].manualCorrection=true;next.errors[i].corrections.append(clock.now())
            }
        }
        try commit(next)
        if let error {throw CorpusError.database(error)}
    }
    func markFalseAlarm(_ id:UUID) {
        guard error==nil,let i=archive.errors.firstIndex(where:{$0.id==id && $0.profileID==archive.profileID}) else {return}
        var next=archive;next.errors[i].recognitionError=true
        do {try commit(next)} catch {self.error=error.localizedDescription}
    }
    func recordReading(id:UUID,started:Date,page:Int,seconds:Double) {
        guard error==nil,(1...604).contains(page),seconds.isFinite,seconds>=0 else {return}
        var next=archive,values=archive.readingSessions ?? []
        if let i=values.firstIndex(where:{$0.id==id}) {values[i].seconds+=seconds;values[i].updated=clock.now();if !values[i].pages.contains(page) {values[i].pages.append(page)}}
        else {values.append(.init(id:id,profileID:archive.profileID,started:started,updated:clock.now(),pages:[page],seconds:seconds))}
        next.readingSessions=values
        do {try commit(next)} catch {self.error=error.localizedDescription}
    }
    var reviewWordIndex:StudyWordIndex {StudyWordIndex(archive)}
    var currentDayPlan:DailyStudyPlan? {(archive.dailyPlans ?? []).last {$0.profileID==archive.profileID && clock.calendar.isDate($0.date,inSameDayAs:clock.now())}}
    func remainingWords(in plan:DailyStudyPlan,block:LearningBlock)->[LearningWord] {
        let all=Set(plan.ids(block)),done:Set<String>
        if block == .sabaq {done=learned}
        else {done=planningCompleted(on:plan.date,review:true)}
        if block == .sabaq {return plan.pendingWords(review:false,completed:done,words:words)}
        return orderedReviews(words.filter {all.contains($0.id) && !done.contains($0.id)},on:plan.date)
    }
    func ensureCurrentDayPlan(refreshReview:Bool=false) {
        guard error==nil,refreshReview || currentDayPlan?.schedulerVersion != 4,!words.isEmpty,let config=archive.configuration else {return}
        let date=clock.day(clock.now()),enabled=config.weekdays.contains(clock.calendar.component(.weekday,from:date))
        let held=Set(archive.recoveryPlan?.ids ?? [])
        let previousLearning=currentDayPlan?.learning.filter{!held.contains($0)}
        let already=archive.results.filter {$0.profileID==archive.profileID && $0.block == .sabaq && !$0.wasDeclared && $0.grade != .forgotten && clock.calendar.isDate($0.planningDay,inSameDayAs:date)}.flatMap {$0.activeWords.map(\.id)}
        let passage=enabled && todayType != .busy ? LearningSchedule.nextPassage(config:config,words:words,acquired:learned.union(archive.recoveryPlan?.ids ?? []),navigation:try? QuranNavigation.bundled(),settings:todaySettings) : nil
        var rotation=ReviewRotation(archive,clock:clock)
        let split=rotation.day(date,words:ReviewRotation.ordered(words),limit:enabled ? reviewLimit(on:date):0)
        let completed=planningCompleted(on:date,review:true)
        let recent=enabled ? split.recent.map(\.id):split.recent.map(\.id).filter{completed.contains($0)}
        let main=split.main.map(\.id)
        let plan=DailyStudyPlan(profileID:archive.profileID,date:date,learning:previousLearning ?? (already.isEmpty ? passage?.words.map(\.id) ?? [] : Array(Set(already)).sorted()),recent:recent,acquired:main,schedulerVersion:4,rotationStart:rotation.start)
        var next=archive
        if next.configuration?.reviewPagesPerDay==nil {next.configuration?.reviewPagesPerDay=reviewDailyPages}
        next.dailyPlans=(next.dailyPlans ?? []).filter {$0.id != plan.id}+[plan]
        do {try commit(next)} catch {self.error=error.localizedDescription}
    }
    func reviewPassage(_ block:LearningBlock,on date:Date)->LearningPassage? {
        let day=clock.day(date)
        let due:[LearningWord]
        if let plan=archive.dailyPlans?.last(where:{$0.profileID==archive.profileID && clock.day($0.date)==day}){
            due=remainingWords(in:plan,block:block)
        }else{
            due=forecast(days:31).filter{$0.date==day && $0.block==block}.flatMap(\.passage.words)
        }
        return due.isEmpty ? nil : .init(words:due)
    }
}
