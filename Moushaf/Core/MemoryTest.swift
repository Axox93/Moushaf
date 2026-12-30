import Foundation

enum MemoryPageVisibility {
    static func ids(page:QuranPage,question:MemoryTestQuestion,revealed:Set<String>,hinted:Set<String>)->Set<String> {
        var ids=Set(question.prompt.map(\.id)).union(revealed.union(hinted).intersection(question.wordIDs))
        let verses=Dictionary(grouping:page.words.filter {!$0.isMarker},by:\.verseKey)
        for marker in page.words where marker.isMarker {
            if let words=verses[marker.verseKey],!words.isEmpty,words.allSatisfy({ids.contains($0.id)}) {ids.insert(marker.id)}
        }
        return ids.intersection(page.words.map(\.id))
    }
}

enum MemoryTestScope:String,CaseIterable,Identifiable,Codable {
    case all="Tous mes acquis",recent="Apprentissages récents",weak="À consolider",microphone="Erreurs et oublis",custom="Sélection personnalisée"
    var id:String {rawValue}
}
enum MemoryTestLength:Int,CaseIterable,Identifiable,Codable {
    case one=1,three=3,five=5,page=0
    var id:Int {rawValue}
    var title:String {self == .page ? "Jusqu’à la fin de la page" : "\(rawValue) verset\(rawValue>1 ? "s" : "")"}
}
struct MemoryTestQuestion:Codable,Identifiable,Sendable {
    let id:UUID
    let prompt:[LearningWord]
    let target:[LearningWord]
    init(prompt:[LearningWord],target:[LearningWord]) {id=UUID();self.prompt=prompt;self.target=target}
    var reference:String {prompt.first.map {"\($0.chapter):\($0.verse)"} ?? ""}
    var wordIDs:Set<String> {Set(target.map(\.id))}
    var title:String {prompt.first.map {"\(ChapterNames.name($0.chapter)) · \($0.chapter):\($0.verse)"} ?? ""}
    /// Word identities survive an edition change; stored page numbers do not.
    func displayWords()async throws->[QuranWord] {
        let corpus=CorpusRepository.shared,ids=wordIDs
        let catalogue=try await corpus.learningWords()
        let pages=Set(catalogue.filter {ids.contains($0.id)}.map(\.page))
        var result:[QuranWord]=[]
        for page in pages.sorted() {result += try await corpus.page(page).words.filter {ids.contains($0.id)}}
        guard Set(result.map(\.id))==ids else {throw CorpusError.missing}
        return result.sorted {($0.chapter,$0.verse,$0.position)<($1.chapter,$1.verse,$1.position)}
    }
}
enum MemoryAnswerGrade:String,Codable,Sendable {
    case clean="Sans faute",aided="Avec aide ou reprise",failed="À retravailler",unverified="À vérifier"
}
struct MemoryReportedFault:Codable,Identifiable,Sendable {
    let id:String
    let wordID:String
    let rule:String
    let label:String
    let provisional:Bool
    init(_ alert:RecitationAlert) {id=alert.id;wordID=alert.location.wordID;rule=alert.rule;label=alert.label;provisional=alert.provisional}
}
struct MemoryTestAnswer:Codable,Identifiable,Sendable {
    let question:MemoryTestQuestion
    let grade:MemoryAnswerGrade
    let usedHint:Bool
    let selfCorrected:Bool
    let skipped:Bool
    let faults:[MemoryReportedFault]
    var id:UUID {question.id}
    static func assess(question:MemoryTestQuestion,correct:Set<String>,faults:[RecitationAlert],hint:Bool,earlierFault:Bool,skipped:Bool,unavailable:Bool)->Self {
        let grade:MemoryAnswerGrade
        if unavailable {grade = .unverified}
        else if skipped {grade = .failed}
        else if faults.contains(where:{!$0.provisional}) {grade = .failed}
        else if !faults.isEmpty || !question.wordIDs.isSubset(of:correct) {grade = .unverified}
        else {grade = hint || earlierFault ? .aided : .clean}
        return .init(question:question,grade:grade,usedHint:hint,selfCorrected:earlierFault && faults.isEmpty,skipped:skipped,faults:faults.map(MemoryReportedFault.init))
    }
}
struct MemoryTestResult:Codable,Identifiable,Sendable {
    let id:UUID
    let profileID:UUID
    let completed:Date
    let requested:Int
    let finished:Bool
    let answers:[MemoryTestAnswer]
    var assessed:Int {answers.filter {$0.grade != .unverified}.count}
    var clean:Int {answers.filter {$0.grade == .clean}.count}
    var aided:Int {answers.filter {$0.grade == .aided}.count}
    var failed:Int {answers.filter {$0.grade == .failed}.count}
    var uncertain:Int {answers.filter {$0.grade == .unverified}.count}
    var percent:Int? {assessed>0 ? Int((100*Double(clean)/Double(assessed)).rounded()) : nil}
    var assistedPercent:Int? {assessed>0 ? Int((100*Double(clean+aided)/Double(assessed)).rounded()) : nil}
}
struct VoiceTestPages {
    var pages=Set<Int>()
    var affected=Set<String>()
    var repeated=Set<String>()
    init(words:[LearningWord],archive:LearningArchive,manual:Set<String>=[]) {
        let confirmed=Set(archive.confirmedVoiceEvents ?? [])
        let ignored=Set(archive.errors.filter{$0.profileID==archive.profileID && $0.recognitionError==true}.map(\.wordID))
        var seen=Set<String>(),counts=[Int:Int]()
        let byID=Dictionary(words.map{($0.id,$0.page)},uniquingKeysWith:min)
        for id in manual {
            if let page=byID[id] {pages.insert(page);affected.insert(id)}
        }
        var spoken=Set<String>()
        for event in archive.doubts ?? [] where event.profile==archive.profileID {
            let alert=event.alert,id=alert.location.wordID
            guard !alert.provisional,!ignored.contains(id),
                  !event.resolved || event.annotation != nil || confirmed.contains(event.id),
                  let page=byID[id],seen.insert(event.id).inserted else {continue}
            counts[page,default:0]+=1
            if !spoken.insert(id).inserted {repeated.insert(id)}
            affected.insert(id)
            if counts[page,default:0]>=2 || ["omitted_word","skipped_passage"].contains(alert.rule) {pages.insert(page)}
        }
    }
}

struct MemoryQuestionPool {
    let candidates:[MemoryTestQuestion]
    let weights:[Double]
    init(words:[LearningWord],archive:LearningArchive,scope:MemoryTestScope,length:MemoryTestLength,custom:Set<String>=[],manual:Set<String>=[],now:Date=Date(),calendar:Calendar = .current) {
        let index=StudyWordIndex(archive)
        let focus=scope == .microphone ? VoiceTestPages(words:words,archive:archive,manual:manual) : nil
        let grouped=Dictionary(grouping:words.sorted {($0.chapter,$0.verse,$0.position)<($1.chapter,$1.verse,$1.position)},by:{"\($0.chapter):\($0.verse)"})
        let learned=Set(grouped.filter {!$0.value.isEmpty && $0.value.allSatisfy {index.known.contains($0.id)}}.keys)
        let errors=Set(archive.errors.filter {$0.profileID==archive.profileID && !$0.corrected && $0.recognitionError != true}.map(\.wordID))
        let recent=calendar.date(byAdding:.day,value:-7,to:now) ?? now
        var historical:[String:Double]=[:]
        for test in (archive.memoryTests ?? []).filter({$0.profileID==archive.profileID}).sorted(by:{$0.completed<$1.completed}).suffix(20) {
            for answer in test.answers {
                let extra:Double = answer.grade == .failed ? 3 : answer.grade == .unverified ? 2 : answer.grade == .aided ? 1 : 0
                for word in answer.question.target {historical[word.id,default:0]+=extra}
            }
        }
        var candidates:[MemoryTestQuestion]=[],weights:[Double]=[]
        let references=grouped.keys.sorted(by:{a,b in
            let x=a.split(separator:":").compactMap {Int($0)},y=b.split(separator:":").compactMap {Int($0)}
            return (x[0],x[1])<(y[0],y[1])
        })
        for (position,reference) in references.enumerated() where learned.contains(reference) {
            guard let prompt=grouped[reference],let last=prompt.last else {continue}
            var target:[LearningWord]=[]
            if length == .page {
                for key in references.dropFirst(position+1) {
                    guard let next=grouped[key],next.first?.page==last.page else {break}
                    guard learned.contains(key) else {target=[];break}
                    target+=next.prefix(while:{$0.page==last.page})
                    if next.last?.page != last.page {break}
                }
            } else {
                guard position+length.rawValue<references.count else {continue}
                for offset in 1...length.rawValue {
                    let key=references[position+offset]
                    guard learned.contains(key),let next=grouped[key] else {target=[];break}
                    target+=next
                }
            }
            guard !target.isEmpty else {continue}
            if let focus, !target.allSatisfy({focus.pages.contains($0.page)}) {continue}
            let block=prompt+target
            if scope == .custom && !Set(block.map {"\($0.chapter):\($0.verse)"}).isSubset(of:custom) {continue}
            if scope == .recent && !block.contains(where:{(index.acquired[$0.id] ?? .distantPast)>=recent}) {continue}
            let difficult=block.contains {errors.contains($0.id) || historical[$0.id,default:0]>0 || index.latest[$0.id]?.grade == .difficult || index.latest[$0.id]?.grade == .forgotten}
            if scope == .weak && !difficult {continue}
            candidates.append(.init(prompt:prompt,target:target))
            if let focus {
                weights.append(target.contains{focus.repeated.contains($0.id)} ? 20 : (target.contains{focus.affected.contains($0.id)} ? 10 : 1))
                continue
            }
            weights.append(min(12,1+target.reduce(0) {$0+historical[$1.id,default:0]+(errors.contains($1.id) ? 2 : 0)}))
        }
        self.candidates=candidates;self.weights=weights
    }
    func questions(count:Int,draw:()->Double = {Double.random(in:0..<1)})->[MemoryTestQuestion] {
        guard [5,10,20].contains(count),!candidates.isEmpty else {return []}
        var remaining=Array(candidates.indices),result:[MemoryTestQuestion]=[]
        for _ in 0..<count {
            if remaining.isEmpty {remaining=Array(candidates.indices)}
            let total=remaining.reduce(0) {$0+weights[$1]}
            var point=min(0.999999,max(0,draw()))*total
            var chosen=remaining.last!
            for index in remaining {point-=weights[index];if point<0 {chosen=index;break}}
            let candidate=candidates[chosen]
            result.append(.init(prompt:candidate.prompt,target:candidate.target))
            remaining.removeAll {$0==chosen}
        }
        return result
    }
}
@MainActor extension LearningProgramStore {
    func saveMemoryTest(_ result:MemoryTestResult)throws {
        guard result.profileID==archive.profileID,(1...20).contains(result.answers.count),(1...20).contains(result.requested),
              result.answers.count<=result.requested,!result.answers.contains(where:{$0.question.prompt.isEmpty || $0.question.target.isEmpty}) else {throw CocoaError(.fileReadCorruptFile)}
        var next=archive,tests=next.memoryTests ?? []
        guard !tests.contains(where:{$0.id==result.id}) else {return}
        tests.append(result);next.memoryTests=tests;try commit(next)
    }
}

/// Stop capture on evidence of the endpoint. Scoring still requires verified words.
enum MemoryTestBoundary {
    static func reached(last:String,verified:Set<String>,readable:Set<String>,confirmedFault:Bool)->Bool {
        verified.contains(last) || readable.contains(last) || confirmedFault
    }
}
