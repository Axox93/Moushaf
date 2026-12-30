import SwiftUI
import LocalAuthentication
import AVFoundation

struct ChildPath:Codable,Equatable {
    var verse=1,stage=0,reviews=0
    var due:Date?
    var learned:Bool {due != nil}
    var key:String {"\(reviews)-\(stage)-\(verse)"}
    mutating func advance(key:String,count:Int,date:Date,assisted:Bool=false){
        guard key==self.key,count>0 else{return}
        if stage<3 {stage+=1;return}
        if let due,date<due {return}
        if verse<count {verse+=1;stage=learned ? 4:0;return}
        if let due {
            guard date>=due else{return}
            reviews+=1
        }
        let days=assisted ? 1:[1,2,4,7,14,30][min(5,reviews)]
        due=Calendar.current.date(byAdding:.day,value:days,to:Calendar.current.startOfDay(for:date))
        verse=1;stage=4
    }
}
struct ChildProfile:Codable,Identifiable {
    var id=UUID()
    var garden:GardenProgress?
    var name=""
    var chapters=[112,113,114]
    var current=112,minutes=3,level=0,world=0
    var spoken=true
    var guideMode:Int?
    var readingLevel:Int?
    var still:Bool?
    var drops:Int?
    var watering:[Int:Int]?
    var approved:Set<Int>?
    var explanations:[Int:String]?
    var paths=[Int:ChildPath]()
    var games=Set(0..<6)
    var prizes=Set<String>()
    var activity:[Date] = []
    var placements=[Int:CGPoint]()
    var mission:Int {
        if chapters.contains(current),let path=paths[current],!path.learned || (path.due ?? .distantFuture)<=Date(){return current}
        return chapters.first{(paths[$0]?.due ?? .distantFuture)<=Date()} ?? chapters.first{paths[$0]?.learned != true} ?? chapters.first ?? 112
    }
    var flowers:Int {paths.values.filter(\.learned).count}
    var reviews:Int {paths.values.reduce(0){$0+$1.reviews}}
    func explanation(_ c:Int)->String{
        if let custom=explanations?[c]{return custom}
        switch c{
        case 112:return "Allah est unique. Personne ne Lui est égal. (112, versets 1 et 4)"
        case 113:return "Nous demandons au Seigneur de l’aube de nous protéger du mal et de l’envie. (113, versets 1 et 5)"
        case 114:return "Nous demandons au Seigneur des hommes de nous protéger des mauvais conseils. (114, versets 1 à 5)"
        default:return FrenchTranslation.verse("\(c):1") ?? ""
        }
    }
    var symbol:String {["🌸","🪐","🐬","🌳"][world]}
    static let worlds=["Jardin","Espace","Océan","Forêt"]
    static let gamesList=["Mot manquant","Versets dans l’ordre","Sourate mystère","La suite","Sons des lettres","Sons jumeaux"]
    static var catalog:[NavigationChapter] {(try? QuranNavigation.bundled().chapters) ?? []}
}
@MainActor @Observable final class FamilyShelf {
    static let shared=FamilyShelf()
    private let defaults:UserDefaults
    var profiles:[ChildProfile] {didSet{if let data=try? JSONEncoder().encode(profiles){defaults.set(data,forKey:"family.v1")}}}
    var active:UUID? {didSet{defaults.set(active?.uuidString,forKey:"family.active")}}
    init(defaults:UserDefaults = .standard){
        self.defaults=defaults
        profiles=defaults.data(forKey:"family.v1").flatMap{try? JSONDecoder().decode([ChildProfile].self,from:$0)} ?? []
        active=defaults.string(forKey:"family.active").flatMap{UUID(uuidString:$0)}
    }
    func save(_ child:ChildProfile){
        if let i=profiles.firstIndex(where:{$0.id==child.id}){profiles[i]=child}else{profiles.append(child)}
    }
    static func authorize() async -> Bool {
        let context=LAContext()
        return (try? await context.evaluatePolicy(.deviceOwnerAuthentication,localizedReason:"Ouvrir l’espace parents de Tilawa")) == true
    }
}
struct FamilySetup:View {
    @State private var shelf=FamilyShelf.shared
    @State private var unlocked=false
    @State private var message=""
    @Environment(\.scenePhase) private var phase
    var body:some View {
        List {
            if unlocked {
                ForEach(shelf.profiles){p in
                    NavigationLink {ChildEditor(child:p)} label:{
                        VStack(alignment:.leading){Text(p.name).bold();Text("\(p.flowers) sourates apprises · \(p.reviews) révisions").font(.caption)}
                    }
                }
                NavigationLink("Ajouter un profil"){ChildEditor(child:ChildProfile())}
            } else {
                Button("Déverrouiller l’espace parents",systemImage:"lock"){Task{
                    unlocked=await FamilyShelf.authorize()
                    if !unlocked {message="Utilise Face ID ou le code de l’iPhone."}
                }}
                Text(message)
            }
        }.navigationTitle("Mode enfant").onChange(of:phase){if phase == .background {unlocked=false}}
    }
}
struct ChildEditor:View {
    @State var child:ChildProfile
    @Environment(\.dismiss) private var dismiss
    var body:some View {
        Form {
            TextField("Prénom",text:$child.name)
            NavigationLink("Mon jardin · séance et ambiance"){GardenOptions(child:$child)}
            Stepper("Durée · \(child.minutes) min",value:$child.minutes,in:1...45)
            Picker("Consignes",selection:Binding(get:{child.guidance},set:{child.guideMode=$0})){
                Text("Automatiques").tag(0);Text("À la demande").tag(1);Text("Désactivées").tag(2)
            }
            NavigationLink("Enregistrer et tester les consignes"){GuideCapture(id:child.id)}
            Toggle("Sans animations",isOn:Binding(get:{child.still==true},set:{child.still=$0}))
            Picker("Niveau",selection:Binding(get:{child.skill},set:{child.readingLevel=$0})){
                Text("Non-lecteur").tag(0);Text("Lecteur débutant").tag(1);Text("Avancé").tag(2)
            }
            NavigationLink("Explications à valider"){List(child.chapters,id:\.self){c in
                VStack(alignment:.leading){
                    Text(ChapterNames.name(c)).bold()
                    TextField("Explication vérifiée",text:Binding(get:{child.explanation(c)},set:{child.explanations=(child.explanations ?? [:]).merging([c:$0]){_,new in new};child.approved?.remove(c)}),axis:.vertical)
                    Toggle("Texte vérifié",isOn:Binding(get:{child.approved?.contains(c)==true},set:{v in
                        var set=child.approved ?? []
                        if v {set.insert(c)}else{set.remove(c)}
                        child.approved=set
                    })).disabled(child.explanation(c).isEmpty)
                }
            }}
            Picker("Univers",selection:$child.world){ForEach(0..<4,id:\.self){i in Text(ChildProfile.worlds[i]).tag(i)}}
            NavigationLink("Sourates (\(child.chapters.count))"){
                List(ChildProfile.catalog){c in Toggle(c.name,isOn:Binding(get:{child.chapters.contains(c.id)},set:{on in if on {child.chapters.append(c.id)}else{child.chapters.removeAll{$0==c.id}}}))}
            }
            Section("Mes jeux"){
                ForEach(0..<6,id:\.self){i in Toggle(ChildProfile.gamesList[i],isOn:Binding(get:{child.games.contains(i)},set:{on in if on {child.games.insert(i)}else{child.games.remove(i)}}))}
            }
            Section("Suivi parental"){
                let week=child.activity.filter{Calendar.current.isDate($0,equalTo:Date(),toGranularity:.weekOfYear)}
                Text("\(week.count) étapes cette semaine · \(child.prizes.count) étoiles")
                ForEach(child.chapters,id:\.self){c in
                    let path=child.paths[c] ?? ChildPath()
                    Text("\(ChapterNames.name(c)) · v. \(path.verse) · \(path.reviews) révisions")
                    if let due=path.due {Text("À revoir le \(due.formatted(date:.abbreviated,time:.omitted))").font(.caption)}
                }
            }
            Section {
                Button("Enregistrer"){FamilyShelf.shared.save(child);dismiss()}
                Button("Démarrer le mode enfant"){
                    FamilyShelf.shared.save(child);AudioPlayer.shared.pause();FamilyShelf.shared.active=child.id
                }
            }.disabled(child.name.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty || child.chapters.isEmpty)
        }.navigationTitle("Espace parents")
    }
}
struct ChildBanner:View {
    let child:ChildProfile
    var body:some View {
        GeometryReader {g in
            Image("ChildWorlds").resizable().frame(width:g.size.width*1.6,height:g.size.height*4)
                .offset(x: -g.size.width*0.6,y: -CGFloat(child.world)*g.size.height)
                .overlay(alignment:.leading){
                    VStack(alignment:.leading){Text("Salam \(child.name)").font(.title2.bold());Text("⭐ \(child.prizes.count)   \(child.symbol) \(child.flowers)")}.padding().background(.regularMaterial,in:RoundedRectangle(cornerRadius:20)).padding(10)
                }
        }.frame(height:120).clipShape(RoundedRectangle(cornerRadius:24))
    }
}
