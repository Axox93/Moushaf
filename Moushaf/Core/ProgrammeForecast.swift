import Foundation

struct PlannedLearning:Identifiable {
    let date:Date
    let block:LearningBlock
    let passage:LearningPassage
    var id:String {"\(date.timeIntervalSince1970)-\(block.rawValue)-\(passage.id)"}
}

@MainActor extension LearningProgramStore {
    /// An indicative preview. Generating it never records acquisitions or changes due dates.
    func forecast(days:Int)->[PlannedLearning] {
        guard let config=archive.configuration else {return []}
        let nav=try? QuranNavigation.bundled(),start=clock.day(clock.now())
        let candidates=config.candidateWords(from:words,navigation:nav)
        var known=learned.union(archive.recoveryPlan?.ids ?? []),planned:[PlannedLearning]=[]
        var rotation=ReviewRotation(archive,clock:clock)
        let ordered=ReviewRotation.ordered(words)
        let history=archive.results.filter {$0.profileID==archive.profileID}
        for offset in 0..<min(31,max(1,days)) {
            let date=clock.adding(offset,to:start)
            guard config.weekdays.contains(clock.calendar.component(.weekday,from:date)) else {continue}
            let type=archive.dayOverrides[dayKey(date)] ?? config.dayType
            let settings=config.days?[type.rawValue] ?? .init(lines:type==config.dayType ? config.dailyLines : type.defaultLines,reviewMinutes:config.reviewMinutes)
            let done=history.contains {$0.block == .sabaq && !$0.wasDeclared && $0.grade != .forgotten && clock.day($0.planningDay)==date}
            let current=(archive.dailyPlans ?? []).last{$0.profileID==archive.profileID && clock.day($0.date)==date}
            let learning=current.map {remainingWords(in:$0,block:.sabaq)}
            let nextPassage=learning.flatMap {$0.isEmpty ? nil : LearningPassage(words:$0)} ?? (learning==nil && !done ? LearningSchedule.nextPassage(config:config,words:words,acquired:known,navigation:nav,settings:settings,prepared:candidates) : nil)
            if type != .busy,!archive.postponed.contains(dayKey(date)+LearningBlock.sabaq.rawValue),let passage=nextPassage {
                planned.append(.init(date:date,block:.sabaq,passage:passage));known.formUnion(passage.words.map(\.id))
            }
            let split=rotation.day(date,words:ordered,limit:reviewLimit(on:date))
            let checked=rotation.scheduled[date] ?? []
            for block in [LearningBlock.manzil,.sabqi] {
                guard !archive.postponed.contains(dayKey(date)+block.rawValue) else{continue}
                let rows:[LearningWord]
                if let current {
                    let keys=Set(current.ids(block))
                    rows=ordered.filter{keys.contains($0.id)}
                }else{rows=block == .sabqi ? split.recent:split.main}
                let selected=rows.filter{!checked.contains($0.id)}
                if !selected.isEmpty {
                    planned.append(.init(date:date,block:block,passage:.init(words:selected)))
                    for w in selected {rotation.reviewed[w.id]=date}
                }
            }
        }
        return planned
    }
}

extension LearningSchedule {
    static func nextPassage(config:LearningConfiguration,words:[LearningWord],acquired:Set<String>,navigation:QuranNavigation?,settings:LearningDaySettings,prepared:[LearningWord]?=nil)->LearningPassage? {
    let candidates=prepared ?? config.candidateWords(from:words,navigation:navigation)
    guard settings.lines>0 else { return nil }
    guard let start=candidates.firstIndex(where:{!acquired.contains($0.id)}) else { return nil }
    let firstPage=candidates[start].page
    let actualPageLines=Set(candidates.filter {$0.page==firstPage}.map(\.lineKey)).count
    let lines=max(1,config.effectiveQuantityMode=="Fraction de page" ? Int(ceil((config.quantity ?? 0.25)*Double(actualPageLines))) : settings.lines)
    guard var passage=LearningSchedule.passage(from:candidates,after:acquired,lines:lines) else { return nil }
    if config.effectiveQuantityMode=="Pages" {
        var pages:Set<Int>=[];var selected:[LearningWord]=[]
        for word in candidates[start...] {
            if acquired.contains(word.id) { break }
            if !pages.contains(word.page),pages.count>=max(1,Int(config.quantity ?? 1)) { break }
            pages.insert(word.page);selected.append(word)
        }
        passage = .init(words:selected)
    }
    if config.effectiveQuantityMode=="Versets",let start=passage.words.first,let i=candidates.firstIndex(of:start) {
        var seen:Set<String>=[];var selected:[LearningWord]=[]
        for word in candidates[i...] {
            if acquired.contains(word.id) { break }
            let key="\(word.chapter):\(word.verse)"
            if !seen.contains(key),seen.count>=Int(config.quantity ?? 1) { break }
            seen.insert(key);selected.append(word)
        }
        passage = .init(words:selected)
    }
    return config.finishVerse == true ? LearningSchedule.completeLastVerse(passage,within:candidates) : passage
    }
}
