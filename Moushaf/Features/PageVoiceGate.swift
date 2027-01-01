import Foundation

struct PageVoiceGate {
    let ids:[String]
    // A turn from a confirmed last word gives a reliable boundary, not a spoken word.
    var continuing=false
    var last:Int?
    var candidate:Int?
    var streak=0
    var locked=false
    var label:String {locked ? "Récitation synchronisée":last==nil ? "Recherche du passage":"Resynchronisation"}
    mutating func uncertain(){locked=false;candidate=nil;streak=0}
    mutating func pin(_ id:String){
        guard let i=ids.firstIndex(of:id) else{return}
        last=i;candidate=i;streak=1;locked=false
    }
    mutating func accept(_ id:String,start:String?)->Bool{
        guard let i=ids.firstIndex(of:id) else{uncertain();return false}
        let anchor=last ?? (continuing ? -1:nil)
        let jumped=anchor.map{!omissions(after:$0,through:i).isEmpty} ?? false
        if continuing && i<3 && !jumped {
            continuing=false;locked=true;last=i;candidate=i;streak=1
            return true
        }
        if locked,!jumped,let last,i>=last && i<=last+3 {self.last=i;candidate=i;return true}
        if jumped {locked=false}
        if candidate==i {return false}
        if let prev=candidate,(!jumped || prev != anchor),i>prev && i<=prev+2 {streak+=1}
        else {streak=1}
        if !jumped,let start,let a=ids.firstIndex(of:start),a<=i,i-a<5 {streak=max(streak,i-a+1)}
        candidate=i;locked=streak>=min(3,ids.count)
        if locked {last=i;continuing=false}
        return locked
    }
    func omissions(after a:Int,through b:Int)->[RecitationLocation] {
        guard a >= -1,b<ids.count,b>a+1 else{return []}
        func ref(_ i:Int)->String {String(ids[i].split(separator:":").prefix(2).joined(separator:":"))}
        var seen:Set<String>=[ref(b)]
        if a>=0 {seen.insert(ref(a))}
        var result=[RecitationLocation]()
        for i in (a+1)..<b where seen.insert(ref(i)).inserted {
            let parts=ids[i].split(separator:":").compactMap{Int($0)}
            if parts.count==3 {result.append(.init(chapter:parts[0],verse:parts[1],word:parts[2]))}
        }
        return result
    }
    func allows(_ id:String)->Bool{
        guard locked,let last,let i=ids.firstIndex(of:id) else{return false}
        return abs(last-i)<=5
    }
}
@MainActor extension LearningProgramStore {
    func closePageDoubts(_ ids:Set<String>)throws{
        guard !ids.isEmpty else{return}
        var next=archive
        let profile=next.profileID
        let before=next.doubts?.count
        next.doubts?.removeAll{$0.profile==profile && !$0.resolved && $0.annotation==nil && ids.contains($0.id)}
        if next.doubts?.count != before {try commit(next)}
    }
}
