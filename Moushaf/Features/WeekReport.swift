import SwiftUI
import UIKit
@MainActor struct WeekReport:View {
    let store:LearningProgramStore
    @State private var offset=0
    @State private var file:URL?
    @State private var failed=false
    private var rows:[String] {
        var c=store.clock.calendar;c.firstWeekday=2
        let date=store.clock.adding(offset*7,to:store.clock.now())
        guard let week=c.dateInterval(of:.weekOfYear,for:date) else{return []}
        func inside(_ date:Date)->Bool{date>=week.start && date<week.end}
        let a=store.archive
        let sessions=a.results.filter{$0.profileID==a.profileID && !$0.wasDeclared && inside($0.completed)}
        let errors=a.errors.filter{$0.profileID==a.profileID && $0.recognitionError != true}
        let learned=sessions.filter{$0.block == .sabaq && $0.grade != .forgotten}
        let reviews=sessions.filter{$0.block != .sabaq}
        let days=Set(sessions.map{c.startOfDay(for:$0.completed)})
        return ["Semaine du "+week.start.formatted(date:.long,time:.omitted),
            "Jours de pratique · \(days.count) / 7",
            "Pages travaillées en apprentissage · \(Set(learned.flatMap{$0.passage.pages}).count)",
            "Pages travaillées en révision · \(Set(reviews.flatMap{$0.passage.pages}).count)",
            "Signalements · \(errors.flatMap{$0.dates}.filter(inside).count)",
            "Corrections · \(errors.flatMap{$0.corrections}.filter(inside).count)"]
    }
    var body:some View {
        let lines=rows
        List{
            Stepper("Semaines précédentes · \(-offset)",value:$offset,in:-520...0).onChange(of:offset){_,_ in file=nil}
            ForEach(lines,id:\.self){Text($0)}
            Button("Créer le PDF"){
                let url=URL.temporaryDirectory.appendingPathComponent("Tilawa-\(UUID().uuidString).pdf")
                do{
                    try UIGraphicsPDFRenderer(bounds:CGRect(x:0,y:0,width:595,height:842)).writePDF(to:url){ctx in
                        ctx.beginPage()
                        for (i,s) in (["Tilawa · Bilan hebdomadaire"]+lines).enumerated(){
                            (s as NSString).draw(at:CGPoint(x:38,y:CGFloat(48+i*46)),withAttributes:[.font:UIFont.systemFont(ofSize:i==0 ? 23:16),.foregroundColor:UIColor.black])
                        }
                    };file=url;failed=false
                }catch{failed=true}
            }
            if failed{Text("Création impossible.")}
            if let file{ShareLink(item:file)}
        }.navigationTitle("Mon bilan")
    }
}
