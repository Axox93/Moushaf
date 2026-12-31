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
        if continuing && i<3 {
            continuing=false;locked=true;last=i;candidate=i;streak=1
            return true
        }
        if locked,let last,i>=last && i<=last+3 {self.last=i;candidate=i;return true}
        if candidate==i {return false}
        if let prev=candidate,i>prev && i<=prev+2 {streak+=1}
        else {streak=1}
        if let start,let a=ids.firstIndex(of:start),a<=i,i-a<5 {streak=max(streak,i-a+1)}
        candidate=i;locked=streak>=min(3,ids.count)
        if locked {last=i;continuing=false}
        return locked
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
