import Foundation
import Observation

struct LearningWord:Codable,Hashable,Sendable {
    let id:String;let page:Int;let line:Int;let chapter:Int;let verse:Int;let position:Int
    var lineKey:String { "\(page):\(line)" }
}
struct LearningPassage:Codable,Hashable,Identifiable,Sendable {
    let words:[LearningWord]
    var id:String { "\(words.first?.id ?? "")-\(words.last?.id ?? "")" }
    var pages:[Int] { Array(Set(words.map(\.page))).sorted() }
    var lineCount:Int { Set(words.map(\.lineKey)).count }
    var label:String { guard let first=words.first,let last=words.last else { return "Passage" };return "\(ChapterNames.name(first.chapter)) · \(first.chapter):\(first.verse) à \(last.chapter):\(last.verse)" }
}
enum LearningGrade:String,Codable,CaseIterable { case forgotten="Oublié",difficult="Difficile",correct="Correct",mastered="Maîtrisé" }
enum LearningBlock:String,Codable,CaseIterable,Identifiable {
    case sabaq="Sabaq",sabqi="Sabqi",manzil="Manzil"
    var id:String {rawValue}
    var title:String {switch self {case .sabaq:"Nouvel apprentissage";case .sabqi:"Révision récente";case .manzil:"Révision des acquis"}}
    var explanation:String {switch self {case .sabaq:"Les passages que tu ne connais pas encore.";case .sabqi:"Les passages acquis au cours des sept derniers jours.";case .manzil:"Les passages acquis depuis plus de sept jours."}}
}
enum LearningDayType:String,Codable,CaseIterable,Identifiable {
    case morning="Matin",mixed="Mixte",night="Nuit",rest="Repos",busy="Journée chargée"
    var id:String { rawValue }
    var defaultLines:Int { switch self { case .morning:3;case .mixed,.night:5;case .rest:10;case .busy:0 } }
    var defaultReview:Int { switch self { case .morning,.mixed:15;case .night:20;case .rest:30;case .busy:15 } }
}
struct LearningConfiguration:Codable {
    var startPage=1;var endPage=604;var dailyLines=3;var reviewMinutes=15
    var dayType:LearningDayType = .morning
    var weekdays:[Int]=[1,2,3,4,5,6,7]
    var chapter:Int?=nil
    var reciter="Al-Husary"
    var repeats=3
    var finishVerse:Bool?=nil
    var quantityMode:String?=nil
    var quantity:Double?=nil
    var startReference:String?=nil
    var endReference:String?=nil
    var targetDate:Date?=nil
    var availableMinutes:Int?=nil
    var days:[String:LearningDaySettings]?=nil
    var juz:Int?=nil
    var level:String?=nil
    var reverseChapters:Bool?=nil
    var reviewIntervals:[String:Int]?=nil
    var selectedJuzs:[Int]?=nil
    var selectedChapters:[Int]?=nil
    var reviewCycleDays:Int?=nil
    var reviewPagesPerDay:Int?=nil
    var effectiveQuantityMode:String {level=="Intensif" ? "Pages" : quantityMode ?? "Lignes"}
    var quantityLabel:String {
        let value=quantity ?? (effectiveQuantityMode=="Lignes" ? Double(dailyLines) : 1)
        let unit=effectiveQuantityMode=="Fraction de page" ? "page" : effectiveQuantityMode.lowercased()
        return String(format:"%.2g",value)+" "+(value==1 && unit.hasSuffix("s") ? String(unit.dropLast()) : unit)
    }
    mutating func setRhythm(_ name:String,unit:String="Lignes") {
        level=name
        quantityMode=name=="Intensif" ? "Pages" : unit
        quantity=name=="Intensif" ? 1 : name=="Intermédiaire" ? 8 : 3
        dailyLines=name=="Intensif" ? 15 : Int(quantity ?? 3)
        finishVerse=true
        synchronizeDayQuantity()
    }
    mutating func synchronizeDayQuantity() {
        guard var settings=days?[dayType.rawValue] else {return}
        settings.lines=dailyLines
        days?[dayType.rawValue]=settings
    }
    func contains(_ word:LearningWord,navigation:QuranNavigation?)->Bool {
        guard word.page>=startPage,word.page<=endPage,chapter==nil || chapter==word.chapter else { return false }
        if let chapters=selectedChapters,!chapters.isEmpty,!chapters.contains(word.chapter) { return false }
        if let juzs=selectedJuzs,!juzs.isEmpty {
            guard let navigation,juzs.contains(navigation.divisions(chapter:word.chapter,verse:word.verse).juz) else { return false }
        }
        guard let juz,let divisions=navigation?.juzs,let start=divisions.first(where:{$0.number==juz}) else { return self.juz==nil }
        let value=word.chapter*1000+word.verse,lower=start.chapter*1000+start.verse
        let next=divisions.first {$0.number==juz+1}
        return value>=lower && value<(next.map {$0.chapter*1000+$0.verse} ?? 115_000)
    }
    func candidateWords(from words:[LearningWord],navigation:QuranNavigation?,applyReferences:Bool=true)->[LearningWord] {
        var result=words.filter {contains($0,navigation:navigation)}
        if reverseChapters==true {result.sort {$0.chapter != $1.chapter ? $0.chapter>$1.chapter : ($0.verse,$0.position)<($1.verse,$1.position)}}
        if applyReferences {
            if let ref=startReference,let index=result.firstIndex(where:{$0.id==ref || "\($0.chapter):\($0.verse)"==ref}) {result=Array(result[index...])}
            if let ref=endReference,let index=result.lastIndex(where:{$0.id==ref || "\($0.chapter):\($0.verse)"==ref}) {result=Array(result[...index])}
        }
        return result
    }
}
struct LearningDaySettings:Codable { var lines:Int;var reviewMinutes:Int;var reminderHour:Int?=nil;var reminderMinute:Int?=nil }
struct LearningResult:Codable,Identifiable {
    let id:UUID
    let profileID:UUID
    let passage:LearningPassage
    let block:LearningBlock
    var grade:LearningGrade
    let completed:Date
    var due:Date
    var interval:Int
    let activeSeconds:Double
    let hints:[String]
    let note:String
    var localizedWords:[String]?=nil
    var declared:Bool?=nil
    var manualValidation:Bool?=nil
    var unrated:Bool?=nil
    var retired:Set<String>?=nil
    var activeWords:[LearningWord] {
        guard let retired else{return passage.words}
        return passage.words.filter{!retired.contains($0.id)}
    }
    var plannedFor:Date?=nil
    var planningDay:Date {plannedFor ?? completed}
    var wasDeclared:Bool {declared==true || (activeSeconds==0 && note.hasPrefix("Acquis déclarés"))}
}
struct LearningDraft:Codable,Identifiable {
    let id:UUID
    let profileID:UUID
    let passage:LearningPassage
    let block:LearningBlock
    var stage:Int=0
    var page:Int
    var hints:[String]=[]
    var revealed:[String]=[]
    var seconds:Double=0
    var repetitions:Int=0
    var mask:Double?=nil
    var firstWordOnly:Bool?=nil
    var localizedWords:[String]?=nil
}
struct LearningPersonalError:Codable,Identifiable {
    var id:UUID=UUID()
    let profileID:UUID
    let wordID:String
    let page:Int
    let category:String
    var dates:[Date]
    var corrections:[Date]=[]
    var corrected=false
    var successfulReads:Int?=nil
    var lastPracticeTake:String?=nil
    var recognitionError:Bool?=nil
    var recordingFile:String?=nil
    var manualCorrection:Bool?=nil
    var successfulVerse:Bool?=nil
}
struct RecitationPractice:Codable,Identifiable {
    let id:String
    let profileID:UUID
    let date:Date
    let wordIDs:[String]
    var seconds:Double?=nil
    var recording:RecordedTake?=nil
    var guided:Bool?=nil
    var sessionID:UUID?=nil
}
struct VoiceDoubt:Codable,Identifiable {
    let profile:UUID
    let alert:RecitationAlert
    let take:String
    var id:String {alert.id}
    var annotation:UUID?
    var other:String?
    var resolved=false
}
struct LearningArchive:Codable {
    var restartAt:Date?=nil
    var firstReviewPage:Int?=nil
    var recoveryPlan:RecoveryPlan?=nil
    var doubts:[VoiceDoubt]?=nil
    var version=1
    var profileID=UUID()
    var configuration:LearningConfiguration?=nil
    var results:[LearningResult]=[]
    var draft:LearningDraft?=nil
    var suspendedDrafts:[LearningDraft]?=nil
    var errors:[LearningPersonalError]=[]
    var dayOverrides:[String:LearningDayType]=[:]
    var postponed:[String]=[]
    var confirmedVoiceEvents:[String]?=nil
    var recitationPractices:[RecitationPractice]?=nil
    var quizResults:[ProgressQuizResult]?=nil
    var progressGoalIDs:[String]?=nil
    var readingSessions:[ReadingSessionRecord]?=nil
    var dailyPlans:[DailyStudyPlan]?=nil
    var memoryTests:[MemoryTestResult]?=nil
}
struct LearningClock {
    var now:()->Date=Date.init
    var calendar:Calendar = .current
    func day(_ date:Date)->Date { calendar.startOfDay(for:date) }
    func adding(_ days:Int,to date:Date)->Date { calendar.date(byAdding:.day,value:days,to:day(date)) ?? day(date) }
}
enum LearningSchedule {
    static func interval(grade:LearningGrade,previous:Int?,overrides:[String:Int]?=nil)->Int {
        if let value=overrides?[grade.rawValue] { return min(365,max(0,value)) }
        return switch grade {
        case .forgotten:0
        case .difficult:1
        case .correct:3
        case .mastered:previous.map { $0>=14 ? 30 : $0>=7 ? 14 : 7 } ?? 7
        }
    }
    static func passage(from words:[LearningWord],after learned:Set<String>,lines:Int)->LearningPassage? {
        guard lines>0,let first=words.firstIndex(where:{!learned.contains($0.id)}) else { return nil }
        var picked:[LearningWord]=[];var lineKeys:Set<String>=[]
        for word in words[first...] {
            if learned.contains(word.id) { break }
            if !lineKeys.contains(word.lineKey),lineKeys.count>=lines { break }
            lineKeys.insert(word.lineKey);picked.append(word)
        }
        return picked.isEmpty ? nil : .init(words:picked)
    }
    static func completeLastVerse(_ passage:LearningPassage,within words:[LearningWord])->LearningPassage {
        guard let last=passage.words.last,let index=words.firstIndex(of:last) else { return passage }
        let continuation=words.dropFirst(index+1).prefix { $0.chapter==last.chapter && $0.verse==last.verse }
        return .init(words:passage.words+Array(continuation))
    }
}

/// A separate, versioned local document leaves the existing SwiftData V1 store
/// intact. Writes are atomic; unreadable data is retained and never reset.
@MainActor @Observable final class LearningProgramStore {
    static let shared=LearningProgramStore()
    private(set) var archive=LearningArchive()
    private(set) var words:[LearningWord]=[]
    var error:String?
    private(set) var revision=0
    @ObservationIgnored var readerScheduleCache:(revision:Int,day:Date,wordCount:Int,items:[PlannedLearning])?
    private let url:URL
    let clock:LearningClock
    init(url:URL?=nil,clock:LearningClock=LearningClock()) {
        self.url=url ?? URL.applicationSupportDirectory.appending(path:"Tilawa/learning-v1.json")
        self.clock=clock
        if FileManager.default.fileExists(atPath:self.url.path) {
            do { let decoded=try JSONDecoder().decode(LearningArchive.self,from:Data(contentsOf:self.url));guard decoded.version==1 else { throw CocoaError(.fileReadUnknown) };archive=decoded }
            catch { self.error="Le programme enregistré est conservé mais illisible : \(error.localizedDescription)" }
        }
    }
    func prepare() async { if words.isEmpty { do { words=try await CorpusRepository.shared.learningWords() } catch { self.error=error.localizedDescription } } }
    private func persist() {
        guard error==nil else { return }
        revision += 1
        do { try FileManager.default.createDirectory(at:url.deletingLastPathComponent(),withIntermediateDirectories:true);let encoder=JSONEncoder();encoder.outputFormatting=[.sortedKeys];try encoder.encode(archive).write(to:url,options:.atomic) }
        catch { self.error=error.localizedDescription }
    }
    func exportData()throws->Data { try JSONEncoder().encode(archive) }
    func commit(_ next:LearningArchive)throws {guard error==nil else {throw CocoaError(.fileWriteUnknown)};let previous=archive;archive=next;persist();if let message=error {archive=previous;throw CorpusError.database(message)}}
    func restoreSnapshot(_ data:Data)throws {let next=try JSONDecoder().decode(LearningArchive.self,from:data);error=nil;try commit(next)}
    func restoreData(_ data:Data)throws {
        let incoming=try JSONDecoder().decode(LearningArchive.self,from:data)
        guard incoming.version==1,incoming.results.count<100_000,incoming.results.allSatisfy({$0.activeSeconds>=0 && $0.passage.words.allSatisfy {(1...604).contains($0.page)}}) else { throw CocoaError(.fileReadCorruptFile) }
        guard error==nil else { throw CocoaError(.fileWriteUnknown) }
        guard (incoming.memoryTests ?? []).count<100_000,(incoming.memoryTests ?? []).allSatisfy({test in
            (1...20).contains(test.requested) && !test.answers.isEmpty && test.answers.count<=test.requested &&
            test.answers.allSatisfy {!$0.question.prompt.isEmpty && !$0.question.target.isEmpty && ($0.question.prompt+$0.question.target).allSatisfy {(1...604).contains($0.page) && (1...114).contains($0.chapter) && $0.verse>0 && $0.position>0}}
        }) else {throw CocoaError(.fileReadCorruptFile)}
        if archive.configuration==nil && archive.results.isEmpty { archive.recoveryPlan=incoming.recoveryPlan;archive.firstReviewPage=incoming.firstReviewPage;archive.restartAt=incoming.restartAt;archive.profileID=incoming.profileID;archive.configuration=incoming.configuration;archive.draft=incoming.draft;archive.suspendedDrafts=incoming.suspendedDrafts }
        var ids=Set(archive.results.map(\.id));archive.results += incoming.results.filter { ids.insert($0.id).inserted }
        var errors=Set(archive.errors.map(\.id));archive.errors += incoming.errors.filter { errors.insert($0.id).inserted }
        var doubtIDs=Set((archive.doubts ?? []).map(\.id))
        archive.doubts=(archive.doubts ?? [])+(incoming.doubts ?? []).filter {doubtIDs.insert($0.id).inserted}
        var practiceIDs=Set((archive.recitationPractices ?? []).map(\.id))
        var quizIDs=Set((archive.quizResults ?? []).map(\.id))
        archive.quizResults=(archive.quizResults ?? [])+(incoming.quizResults ?? []).filter {quizIDs.insert($0.id).inserted}
        var memoryIDs=Set((archive.memoryTests ?? []).map(\.id))
        archive.memoryTests=(archive.memoryTests ?? [])+(incoming.memoryTests ?? []).filter {memoryIDs.insert($0.id).inserted}
        if archive.progressGoalIDs==nil {archive.progressGoalIDs=incoming.progressGoalIDs}
        var readingIDs=Set((archive.readingSessions ?? []).map(\.id))
        archive.readingSessions=(archive.readingSessions ?? [])+(incoming.readingSessions ?? []).filter {readingIDs.insert($0.id).inserted}
        var planIDs=Set((archive.dailyPlans ?? []).map(\.id));archive.dailyPlans=(archive.dailyPlans ?? [])+(incoming.dailyPlans ?? []).filter {planIDs.insert($0.id).inserted}
        archive.recitationPractices=(archive.recitationPractices ?? [])+(incoming.recitationPractices ?? []).filter {practiceIDs.insert($0.id).inserted}
        for (day,type) in incoming.dayOverrides where archive.dayOverrides[day]==nil { archive.dayOverrides[day]=type }
        persist()
        if error != nil { throw CocoaError(.fileWriteUnknown) }
    }
    func configure(_ configuration:LearningConfiguration) { guard error==nil else { return };archive.configuration=configuration;archive.dailyPlans=(archive.dailyPlans ?? []).filter {!clock.calendar.isDate($0.date,inSameDayAs:clock.now()) || $0.profileID != archive.profileID};persist();replanReminders() }
    func applyProgramme(_ configuration:LearningConfiguration,original:Set<String>,selection:Set<String>)throws {
        var next=archive
        let remove=original.subtracting(selection)
        let ids=Set(words.filter{remove.contains("\($0.chapter):\($0.verse)")}.map(\.id))
        let now=clock.now(),profile=next.profileID
        if !ids.isEmpty {
            for i in next.results.indices where next.results[i].profileID==profile {
                let r=next.results[i]
                let removed=ids.intersection(r.passage.words.map(\.id))
                if !removed.isEmpty {next.results[i].retired=(r.retired ?? []).union(removed)}
            }
        }
        let existing=learned
        let additional=words.filter{selection.contains("\($0.chapter):\($0.verse)") && !existing.contains($0.id)}
        for group in Dictionary(grouping:additional,by:\.page).values {
            next.results.append(.init(id:UUID(),profileID:profile,passage:.init(words:group),block:.sabaq,grade:.correct,completed:now,due:clock.adding(3,to:now),interval:3,activeSeconds:0,hints:[],note:"Acquis déclarés dans mon programme",declared:true))
        }
        next.configuration=configuration
        next.dailyPlans=next.dailyPlans?.filter{$0.profileID != profile || $0.date<clock.day(now)}
        try commit(next)
        replanReminders()
    }
    func declareAcquired(wordIDs:Set<String>) {
        let known=learned;var group:[LearningWord]=[]
        func commit() {
            guard !group.isEmpty else { return }
            archive.results.append(.init(id:UUID(),profileID:archive.profileID,passage:.init(words:group),block:.sabaq,grade:.correct,completed:clock.now(),due:clock.adding(3,to:clock.now()),interval:3,activeSeconds:0,hints:[],note:"Acquis déclarés dans mon programme",declared:true));group=[]
        }
        for word in words {
            guard wordIDs.contains(word.id),!known.contains(word.id) else { commit();continue }
            if group.last?.page != nil && group.last?.page != word.page { commit() }
            group.append(word)
        }
        commit();persist()
    }
    func distributeReviewCycle(days:Int) {
        guard var configuration=archive.configuration else {return}
        configuration.reviewCycleDays=max(1,min(365,days))
        // A daily budget, not edits to past results or a batch due on Monday.
        configuration.reviewPagesPerDay=ReviewPacing.dailyPages(configuration:configuration,words:words,index:reviewWordIndex,clock:clock)
        archive.configuration=configuration
        persist()
    }
    func declareAcquired(before page:Int) {
        let known=learned;var group:[LearningWord]=[]
        func commit() {
            guard !group.isEmpty else { return }
            archive.results.append(.init(id:UUID(),profileID:archive.profileID,passage:.init(words:group),block:.sabaq,grade:.correct,completed:clock.now(),due:clock.adding(3,to:clock.now()),interval:3,activeSeconds:0,hints:[],note:"Acquis déclarés manuellement lors de la configuration"))
            group=[]
        }
        for word in words where word.page<page {
            if known.contains(word.id) { commit();continue }
            if let last=group.last,last.page != word.page { commit() }
            group.append(word)
        }
        commit();persist()
    }
    var latest:[LearningResult] {
        var seen:Set<String>=[]
        return archive.results.sorted { $0.completed>$1.completed }.filter { $0.profileID==archive.profileID && !$0.activeWords.isEmpty && seen.insert($0.passage.id).inserted }
    }
    var learned:Set<String> { Set(archive.results.filter { $0.profileID==archive.profileID && $0.block == .sabaq && $0.grade != .forgotten }.flatMap { $0.activeWords.map(\.id) }) }
    var uniqueLineCount:Int { let known=learned;return Set(words.filter { known.contains($0.id) }.map(\.lineKey)).count }
    var activeSeconds:Double { archive.results.filter {$0.profileID==archive.profileID}.reduce(0) {$0+$1.activeSeconds} }
    var todayType:LearningDayType { archive.dayOverrides[dayKey(clock.now())] ?? archive.configuration?.dayType ?? .morning }
    var todaySettings:LearningDaySettings {
        guard let config=archive.configuration else { return .init(lines:3,reviewMinutes:15) }
        return config.days?[todayType.rawValue] ?? .init(lines:todayType==config.dayType ? config.dailyLines : todayType.defaultLines,reviewMinutes:todayType==config.dayType ? config.reviewMinutes : todayType.defaultReview)
    }
    func dayKey(_ date:Date)->String { let p=clock.calendar.dateComponents([.year,.month,.day],from:date);return "\(p.year ?? 0)-\(p.month ?? 0)-\(p.day ?? 0)" }
    func setDay(_ date:Date,type:LearningDayType) { archive.dayOverrides[dayKey(date)]=type;persist();replanReminders() }
    private func replanReminders() { guard let configuration=archive.configuration else { return };let overrides=archive.dayOverrides;Task { await LearningReminders.replan(configuration:configuration,overrides:overrides,clock:clock) } }
    func today(_ block:LearningBlock)->LearningPassage? {
        guard let config=archive.configuration,!archive.postponed.contains(dayKey(clock.now())+block.rawValue) else { return nil }
        if let plan=currentDayPlan {let remaining=remainingWords(in:plan,block:block);return remaining.isEmpty ? nil : .init(words:remaining)}
        let known=learned
        if let draft=archive.draft,draft.block==block,draft.profileID==archive.profileID,block != .sabaq || !draft.passage.words.contains(where:{known.contains($0.id)}) { return draft.passage }
        if let draft=archive.suspendedDrafts?.first(where:{$0.block==block && $0.profileID==archive.profileID && (block != .sabaq || !$0.passage.words.contains(where:{known.contains($0.id)}))}) { return draft.passage }
        let date=clock.day(clock.now())
        if block == .sabaq,archive.results.contains(where:{$0.profileID==archive.profileID && $0.block==block && !$0.wasDeclared && $0.grade != .forgotten && clock.day($0.completed)==date}) { return nil }
        if block == .sabaq {
            guard config.weekdays.contains(clock.calendar.component(.weekday,from:date)),todayType != .busy else { return nil }
            return LearningSchedule.nextPassage(config:config,words:words,acquired:known,navigation:try? QuranNavigation.bundled(),settings:todaySettings)
        }
        return reviewPassage(block,on:date)
    }
    func begin(_ block:LearningBlock,passage:LearningPassage) {
        if archive.draft?.passage.id==passage.id,archive.draft?.block==block { return }
        if let previous=archive.draft {
            var suspended=archive.suspendedDrafts ?? [];suspended.removeAll {$0.id==previous.id};suspended.append(previous);archive.suspendedDrafts=suspended
        }
        if let resumed=archive.suspendedDrafts?.first(where:{$0.block==block && $0.passage.id==passage.id}) {
            archive.suspendedDrafts?.removeAll {$0.id==resumed.id};archive.draft=resumed;persist();return
        }
        guard let page=passage.pages.first else { return }
        archive.draft = .init(id:UUID(),profileID:archive.profileID,passage:passage,block:block,page:page);persist()
    }
    func update(_ draft:LearningDraft) { guard archive.draft?.id==draft.id else { return };archive.draft=draft;persist() }
    func postpone(_ block:LearningBlock) { archive.postponed.append(dayKey(clock.now())+block.rawValue);persist() }
    func complete(_ draft:LearningDraft,grade:LearningGrade,note:String,tomorrow:Bool) {
        guard !archive.results.contains(where:{$0.id==draft.id}),archive.draft?.id==draft.id else { return }
        let prior=latest.first { $0.passage.id==draft.passage.id }
        let interval=tomorrow ? 1 : LearningSchedule.interval(grade:grade,previous:prior?.interval,overrides:archive.configuration?.reviewIntervals)
        archive.results.append(.init(id:draft.id,profileID:draft.profileID,passage:draft.passage,block:draft.block,grade:grade,completed:clock.now(),due:clock.adding(interval,to:clock.now()),interval:interval,activeSeconds:draft.seconds,hints:draft.hints,note:note,localizedWords:draft.localizedWords))
        archive.draft=nil;persist()
    }
    func confirmError(wordID:String,page:Int,category:String,eventID:String?=nil) {
        if let eventID { guard !(archive.confirmedVoiceEvents ?? []).contains(eventID) else { return };var events=archive.confirmedVoiceEvents ?? [];events.append(eventID);archive.confirmedVoiceEvents=events }
        if let i=archive.errors.firstIndex(where:{$0.wordID==wordID && $0.category==category && $0.profileID==archive.profileID}) { archive.errors[i].dates.append(clock.now());archive.errors[i].corrected=false;archive.errors[i].recognitionError=false;archive.errors[i].successfulReads=0;archive.errors[i].successfulVerse=false;archive.errors[i].manualCorrection=false }
        else { archive.errors.append(.init(profileID:archive.profileID,wordID:wordID,page:page,category:category,dates:[clock.now()])) }
        persist()
    }
    func correctError(_ id:UUID) { guard let i=archive.errors.firstIndex(where:{$0.id==id}) else { return };archive.errors[i].corrected=true;archive.errors[i].corrections.append(clock.now());persist() }
    /// Only stable words actually observed in a finished guided take qualify.
    /// A jump, silence, page turn or repeated event within one take cannot heal an error.
    func recordRecitation(takeID:String,wordIDs:Set<String>,faults:[RecitationAlert],seconds:Double=0,recording:RecordedTake?=nil,guided:Bool=true,sessionID:UUID?=nil) {
        guard !(archive.recitationPractices ?? []).contains(where:{$0.id==takeID}) else {return}
        let valid=wordIDs.filter {VerifiedVoiceWords.words[$0] != nil}
        let faultWords=Set(faults.map {$0.location.wordID})
        let expected=Dictionary(grouping:words,by:{"\($0.chapter):\($0.verse)"}).mapValues {Set($0.map(\.id))}
        let faultVerses=Set(faults.map {$0.location.reference})
        var doubts=archive.doubts ?? []
        var seen=Set(doubts.map(\.id))
        for fault in faults where !fault.provisional && seen.insert(fault.id).inserted {
            doubts.append(.init(profile:archive.profileID,alert:fault,take:takeID))
        }
        archive.doubts=doubts
        for i in archive.errors.indices where guided && archive.errors[i].profileID==archive.profileID && !archive.errors[i].corrected && archive.errors[i].recognitionError != true {
            let id=archive.errors[i].wordID
            guard archive.errors[i].lastPracticeTake != takeID else {continue}
            if faultWords.contains(id) {archive.errors[i].successfulReads=0;archive.errors[i].lastPracticeTake=takeID}
            else if valid.contains(id) {
                let ref=archive.errors[i].reference
                archive.errors[i].successfulVerse=expected[ref].map {!$0.isEmpty && $0.isSubset(of:valid) && !faultVerses.contains(ref)} ?? false
                archive.errors[i].successfulReads=min(2,(archive.errors[i].successfulReads ?? 0)+1)
                archive.errors[i].lastPracticeTake=takeID
                archive.errors[i].corrections.append(clock.now())
                archive.errors[i].corrected=archive.errors[i].successfulReads==2
            }
        }
        var practices=archive.recitationPractices ?? []
        practices.append(.init(id:takeID,profileID:archive.profileID,date:clock.now(),wordIDs:valid.sorted(),seconds:max(0,seconds),recording:recording,guided:guided,sessionID:sessionID))
        archive.recitationPractices=practices
        persist()
    }
    func recoveryHighlights(page:Int)->[String:WordHighlight] {
        var result:[String:WordHighlight]=[:]
        for error in archive.errors where error.profileID==archive.profileID && error.page==page && !error.corrected && error.recognitionError != true {
            let stage=min(1,error.successfulReads ?? 0)
            if let existing=result[error.wordID],existing.recoveryStage==0 {continue}
            result[error.wordID] = .init(category:0,opacity:stage==0 ? 0.18 : 0.26,selectionID:"recovery-\(error.wordID)",recoveryStage:stage)
        }
        return result
    }
}
