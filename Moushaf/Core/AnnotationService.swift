import Foundation
import SwiftData

struct AnnotationUndo {
    struct Value { let id:UUID;let highlighted:Bool;let excluded:[String];let modified:Date }
    let values:[Value]
}
@MainActor enum AnnotationService {
    static func recordHint(_ id:String,page:Int,context:ModelContext)throws {
        let request=FetchDescriptor<Annotation>(predicate:#Predicate<Annotation>{item in
            item.startID == id && item.endID == id && item.category == 1 && !item.corrected
        })
        let existing=try context.fetch(request).first
        let item=existing ?? Annotation(startID:id,endID:id,page:page,note:"",category:1,review:true)
        if existing==nil {context.insert(item)}
        item.highlighted=true
        item.excludedWordIDs.removeAll{$0==id}
        item.review=true
        item.modified=Date()
        do {try context.save()}catch{context.rollback();throw error}
    }
    static func coveredWords(_ annotation:Annotation,page:QuranPage)->[QuranWord] {
        guard annotation.highlighted,annotation.page==page.id,
              let a=page.words.firstIndex(where:{$0.id==annotation.startID}),let b=page.words.firstIndex(where:{$0.id==annotation.endID}) else { return [] }
        return page.words[min(a,b)...max(a,b)].filter {!annotation.excludedWordIDs.contains($0.id)}
    }
    static func remove(words:Set<String>,page:QuranPage,context:ModelContext,excluding:Set<UUID>=[],saveChanges:Bool=true)throws->AnnotationUndo {
        let all=try context.fetch(FetchDescriptor<Annotation>())
        var saved:[AnnotationUndo.Value]=[]
        for item in all where item.page==page.id && !excluding.contains(item.id) {
            let covered=Set(coveredWords(item,page:page).map(\.id))
            let affected=covered.intersection(words)
            guard !affected.isEmpty else { continue }
            saved.append(.init(id:item.id,highlighted:item.highlighted,excluded:item.excludedWordIDs,modified:item.modified))
            item.excludedWordIDs=Array(Set(item.excludedWordIDs).union(affected)).sorted()
            if affected==covered { item.highlighted=false }
            item.modified=Date()
        }
        if saveChanges {do { try context.save() } catch { context.rollback();throw error }}
        return .init(values:saved)
    }
    static func restore(_ undo:AnnotationUndo,context:ModelContext)throws {
        let all=try context.fetch(FetchDescriptor<Annotation>())
        for value in undo.values {
            guard let item=all.first(where:{$0.id==value.id}) else { continue }
            item.highlighted=value.highlighted;item.excludedWordIDs=value.excluded;item.modified=value.modified
        }
        do { try context.save() } catch { context.rollback();throw error }
    }
}
