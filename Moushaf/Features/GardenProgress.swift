import SwiftUI

struct GardenProgress:Codable {
    static let route=[1]+Array((2...114).reversed())
    static let worlds=["Jardin","Forêt","Île aux cascades","Oasis","Montagne enneigée","Jardin étoilé"]
    var complete=Set<Int>()
    var passed=[Int:Set<Int>]()
    var chapter=1,verse=1,repeats=3,seconds=8,portion=0
    var voices=true,turn=true,correction=false,cumulative=false,automatic=true,hide=false
    var muted=Set<Int>()
    var resume=false
    var next:Int? {Self.route.first{!complete.contains($0)}}
    func open(_ c:Int)->Bool {c==next || complete.contains(c)}
    func start(_ c:Int)->Int {
        if chapter==c && resume {return verse}
        if complete.contains(c){return 1}
        var v=1
        while passed[c]?.contains(v)==true {v+=1}
        return v
    }
    mutating func record(_ c:Int,_ v:Int,total:Int)->Bool{
        guard open(c),v>0,v<=total else{return false}
        passed[c,default:[]].insert(v)
        guard passed[c]?.count==total else{return false}
        return complete.insert(c).inserted
    }
    struct Step:Equatable {let verse:Int;let credit:Bool}
    func plan(from first:Int,total:Int)->[Step]{
        guard first>0,first<=total else{return []}
        var steps=[Step]()
        let end=portion>0 ? min(first+portion-1,total):total
        for v in first...end {
            for i in 1...max(1,repeats){steps.append(.init(verse:v,credit:i==repeats))}
            if cumulative && v>first {for j in first...v {steps.append(.init(verse:j,credit:false))}}
        }
        return steps
    }
}
extension ChildProfile{
    var journey:GardenProgress {
        get {garden ?? GardenProgress()}
        set {garden=newValue}
    }
}
struct GardenOptions:View{
    @Binding var child:ChildProfile
    var body:some View {
        Form{
            Section("Apprentissage"){
                Picker("Répétitions",selection:$child.journey.repeats){ForEach([1,3,5,10],id:\.self){Text("\($0)")}}
                Picker("Portion",selection:$child.journey.portion){
                    Text("Toute la suite").tag(0)
                    ForEach(1...286,id:\.self){Text("\($0) verset(s)").tag($0)}
                }
                Toggle("Reprise cumulative",isOn:$child.journey.cumulative)
                Toggle("Masquer le texte",isOn:$child.journey.hide)
                Toggle("Enchaîner automatiquement",isOn:$child.journey.automatic)
            }
            Section("Récitation"){
                Toggle("Voix des enfants",isOn:$child.journey.voices)
                Toggle("À mon tour",isOn:$child.journey.turn)
                Stepper("\(child.journey.seconds) secondes",value:$child.journey.seconds,in:3...180)
                Toggle("Correction vocale",isOn:$child.journey.correction).disabled(!child.journey.turn)
                Text("La correction est facultative. Sans autorisation du micro, le temps de répétition est conservé.").font(.caption)
            }
            Section("Ambiance de la carte"){
                ForEach(0..<6,id:\.self){i in
                    Toggle(GardenProgress.worlds[i],isOn:Binding(get:{!child.journey.muted.contains(i)},set:{on in
                        if on {child.journey.muted.remove(i)}else{child.journey.muted.insert(i)}
                    }))
                }
            }
        }.navigationTitle("Mon jardin")
    }
}
