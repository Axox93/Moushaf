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
    @State private var duration=7
    private var limit:Int {max(1,store.reviewDailyPages)}
    private var days:Int {1+(store.clock.calendar.dateComponents([.day],from:store.clock.day(start),to:store.clock.day(end)).day ?? 0)}
    private func preset(_ value:Int){
        duration=value
        if value>0 {end=store.clock.adding(value-1,to:start)}
    }
    private func metric(_ value:Int,_ label:String)->some View {
        VStack{Text("\(value)").font(.system(size:32,weight:.bold,design:.serif)).foregroundStyle(Color(red:1,green:0.80,blue:0.46));Text(label).font(.subheadline)}.frame(maxWidth:.infinity)
    }
    private var today:some View {
        let ids=Set((store.currentDayPlan?.recent ?? [])+(store.currentDayPlan?.acquired ?? []))
        let pages=Set(store.words.filter{ids.contains($0.id)}.map(\.page))
        let fragile=Set(store.archive.errors.filter{$0.profileID==store.archive.profileID && !$0.corrected && $0.recognitionError != true}.map(\.page))
        return VStack{
            Text("Aujourd’hui").font(.system(.title3,design:.serif).bold())
            HStack{metric(pages.count,"pages prévues");Divider().frame(height:46).overlay(.white.opacity(0.35));metric(pages.intersection(fragile).count,"avec erreurs")}
        }.foregroundStyle(.white).padding(18).background(Palette.brand.gradient,in:RoundedRectangle(cornerRadius:20))
    }
    private var editor:some View {
        VStack(spacing:14){
            Picker("Durée",selection:Binding(get:{duration},set:{preset($0)})){
                Text("1 jour").tag(1);Text("7 jours").tag(7);Text("Sur mesure").tag(0)
            }.pickerStyle(.segmented)
            HStack{
                DatePicker("Début",selection:$start,displayedComponents:.date).labelsHidden()
                Image(systemName:"arrow.right")
                DatePicker("Fin",selection:Binding(get:{end},set:{end=$0;duration=0}),in:store.clock.day(start)...,displayedComponents:.date).labelsHidden()
            }.font(.caption)
            Divider()
            HStack{
                Button{cap=max(1,cap-1)}label:{Image(systemName:"minus.circle.fill")}.disabled(cap<=1).accessibilityLabel("Réduire")
                Spacer()
                VStack{Text("\(cap)").font(.largeTitle.bold());Text("pages par jour").font(.caption)}
                Spacer()
                Button{cap=min(limit,cap+1)}label:{Image(systemName:"plus.circle.fill")}.disabled(cap>=limit).accessibilityLabel("Augmenter")
            }.font(.title).padding(.horizontal,18)
            if limit>1 {Slider(value:Binding(get:{Double(cap)},set:{cap=Int($0)}),in:1...Double(limit),step:1).accessibilityLabel("Pages par jour")}
            Picker("Motif",selection:$kind){ForEach(["Semaine chargée","Vacances","Ramadan"],id:\.self){Text($0)}}.font(.caption)
        }.studyCard()
    }
    var body:some View {
        ScrollView{
            VStack(alignment:.leading,spacing:15){
                today
                Label("Rythme temporaire",systemImage:"calendar").studyHeading()
                editor
                VStack(alignment:.leading,spacing:10){
                    Text("Aperçu").font(.system(.headline,design:.serif))
                    LabeledContent("Rythme habituel",value:"\(limit) pages / jour")
                    LabeledContent("Rythme allégé",value:"\(cap) pages / jour")
                    Divider()
                    Text("Jusqu’à \(limit-cap) pages de moins par jour. Tes validations restent acquises. Les pages restantes sont reportées par priorité.").font(.caption).foregroundStyle(.secondary)
                }.font(.subheadline).studyCard()
                Button(days==1 ? "Appliquer pour 1 jour":"Appliquer pour \(days) jours"){
                    UserDefaults.standard.set(["start":store.clock.day(start),"end":store.clock.day(end),"cap":cap,"kind":kind] as [String:Any],forKey:store.reducedKey);update()
                }.buttonStyle(StudyPrimaryButton()).disabled(days<1)
                Button("Rétablir le rythme habituel",systemImage:"arrow.counterclockwise"){UserDefaults.standard.removeObject(forKey:store.reducedKey);update()}.frame(maxWidth:.infinity).font(.subheadline)
            }.padding()
        }.background(Palette.ivory).tint(Palette.burgundy).navigationTitle("Révisions").onChange(of:start){_,v in
            if duration>0{preset(duration)}else if end<v{end=v}
        }.onAppear{
            let d=UserDefaults.standard.dictionary(forKey:store.reducedKey)
            start=d?["start"] as? Date ?? store.clock.day(store.clock.now())
            end=d?["end"] as? Date ?? store.clock.adding(6,to:start)
            duration=[1,7].contains(days) ? days:0
            kind=d?["kind"] as? String ?? kind
            cap=max(1,min(limit,d?["cap"] as? Int ?? limit/2))
        }
    }
    func update(){store.ensureCurrentDayPlan(refreshReview:true);dismiss()}
}
