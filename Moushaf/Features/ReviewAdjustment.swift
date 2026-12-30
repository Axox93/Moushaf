import SwiftUI
@MainActor extension LearningProgramStore {
    var reducedKey:String {"reviewWindow."+archive.profileID.uuidString}
    func reviewLimit(on date:Date)->Int {
        guard let d=UserDefaults.standard.dictionary(forKey:reducedKey),let start=d["start"] as? Date,let end=d["end"] as? Date,let cap=d["cap"] as? Int,clock.day(date)>=start,clock.day(date)<=end else{return reviewDailyPages}
        return max(1,min(cap,reviewDailyPages))
    }
}
@MainActor struct ReviewAdjustment:View {
    let store:LearningProgramStore
    @Environment(\.dismiss) var dismiss
    @State private var start=Date()
    @State private var end=Date()
    @State private var cap=1
    @State private var kind="Semaine chargée"
    var body:some View {
        Form{
            Section("Aujourd’hui"){
                let ids=Set((store.currentDayPlan?.recent ?? [])+(store.currentDayPlan?.acquired ?? []))
                let pages=Set(store.words.filter{ids.contains($0.id)}.map(\.page))
                let fragile=Set(store.archive.errors.filter{$0.profileID==store.archive.profileID && !$0.corrected && $0.recognitionError != true}.map(\.page))
                Text("\(pages.count) pages dont \(pages.intersection(fragile).count) avec erreurs à revoir")
                Text("Plafond habituel · \(store.reviewDailyPages) pages")
            }
            Section("Alléger temporairement"){
                Picker("Période",selection:$kind){ForEach(["Semaine chargée","Vacances","Ramadan"],id:\.self){Text($0)}}
                DatePicker("Début",selection:$start,displayedComponents:.date)
                DatePicker("Fin",selection:$end,in:start...,displayedComponents:.date)
                Stepper("\(cap) pages par jour",value:$cap,in:1...max(1,store.reviewDailyPages))
                Text("Les validations restent acquises. Les pages restantes sont reportées par priorité.").font(.caption)
                Button("Appliquer"){UserDefaults.standard.set(["start":store.clock.day(start),"end":store.clock.day(end),"cap":cap,"kind":kind] as [String:Any],forKey:store.reducedKey);update()}.disabled(end<start)
                Button("Rétablir le rythme habituel"){UserDefaults.standard.removeObject(forKey:store.reducedKey);update()}
            }
        }.navigationTitle("Révisions").onChange(of:start){_,v in if end<v{end=v}}.onAppear{
            let d=UserDefaults.standard.dictionary(forKey:store.reducedKey)
            start=d?["start"] as? Date ?? Date();end=d?["end"] as? Date ?? start
            kind=d?["kind"] as? String ?? kind
            cap=min(store.reviewDailyPages,d?["cap"] as? Int ?? max(1,store.reviewDailyPages/2))
        }
    }
    func update(){store.ensureCurrentDayPlan(refreshReview:true);dismiss()}
}
