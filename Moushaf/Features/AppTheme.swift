import SwiftUI

enum AppMode:String,CaseIterable {
    case light="Clair",dark="Sombre",auto="Automatique"
    var scheme:ColorScheme? { self == .auto ? nil : self == .dark ? .dark : .light }
    var symbol:String {self == .auto ? "circle.lefthalf.filled" : self == .dark ? "moon.fill" : "sun.max"}
}
struct ThemeColors:Identifiable {
    let name:String
    let ink:UInt32
    let tint:UInt32
    var id:String {name}
    init(_ name:String,_ ink:UInt32,_ tint:UInt32) {self.name=name;self.ink=ink;self.tint=tint}
    static let all=[
        ThemeColors("Bordeaux",0x590929,0xF2B7CD),ThemeColors("Rose poudré",0xAD205A,0xF29ABC),
        ThemeColors("Lilas",0x71418E,0xCFA6EA),ThemeColors("Vert sauge",0x466B37,0x9CC190),
        ThemeColors("Vert émeraude",0x006750,0x65CFA8),ThemeColors("Bleu ciel",0x246398,0x95C8F6),
        ThemeColors("Bleu nuit",0x233F69,0x92ACDC),ThemeColors("Pêche",0x9B4625,0xFFB387),
        ThemeColors("Sable et or",0x805B1E,0xE2BC73),ThemeColors("Prune",0x742D62,0xD190BD),ThemeColors("Graphite",0x343942,0xCBD3DE),ThemeColors("Parchemin",0x755130,0xE2C49A)
    ]
    static func find(_ name:String)->Self {all.first {$0.name==name} ?? all[0]}
    var solid:Color {Palette.adaptive(light:ink,dark:ink)}
    var soft:Color {Palette.adaptive(light:tint,dark:tint)}
    var text:Color {Palette.adaptive(light:ink,dark:tint)}
}
@Observable final class AppTheme {
    static let shared=AppTheme()
    var name=UserDefaults.standard.string(forKey:"accentTheme") ?? "Bordeaux" {
        didSet {UserDefaults.standard.set(name,forKey:"accentTheme")}
    }
    var colors:ThemeColors {ThemeColors.find(name)}
}
struct ThemeSettings:View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var system
    @AppStorage("appMode") private var saved=AppMode.auto
    @State private var mode=AppMode.auto
    @State private var schedule=UserDefaults.standard.bool(forKey:"scheduledMode")
    @State private var morning=UserDefaults.standard.object(forKey:"lightHour") as? Int ?? 7
    @State private var evening=UserDefaults.standard.object(forKey:"darkHour") as? Int ?? 20
    @State private var choice=AppTheme.shared.name
    private var colors:ThemeColors {ThemeColors.find(choice)}
    var body:some View {
        ScrollView {
            VStack(alignment:.leading,spacing:18) {
                Text("Apparence").font(.headline)
                Menu("Ambiances"){
                    ForEach(["Bordeaux","Rose poudré","Vert émeraude","Bleu nuit","Graphite","Parchemin"],id:\.self){name in Button(name){choice=name}}
                }
                Toggle("Horaires personnalisés",isOn:$schedule)
                if schedule{
                    Stepper("Clair à \(morning) h",value:$morning,in:0...22)
                    Stepper("Sombre à \(evening) h",value:$evening,in:1...23)
                    if morning>=evening {Text("Choisis une heure du soir après celle du matin.").foregroundStyle(.red)}
                }
                HStack {
                    ForEach(AppMode.allCases,id:\.self) {m in
                        Button {mode=m} label:{
                            VStack {Image(systemName:m.symbol).font(.title2);Text(m.rawValue).font(.caption).lineLimit(1).minimumScaleFactor(0.75)}
                                .frame(maxWidth:.infinity,minHeight:80).background(Palette.surface,in:RoundedRectangle(cornerRadius:14))
                                .overlay {RoundedRectangle(cornerRadius:14).stroke(colors.text.opacity(m==mode ? 1 : 0.1),lineWidth:2)}
                                .overlay(alignment:.topTrailing) {if m==mode {Image(systemName:"checkmark.circle.fill").font(.caption).padding(5)}}
                        }.accessibilityAddTraits(m==mode ? .isSelected : [])
                    }
                }
                Divider()
                Text("Couleur du thème").font(.headline)
                LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:5),count:5),spacing:14) {
                    ForEach(ThemeColors.all) {c in
                        Button {choice=c.name} label:{
                            VStack(spacing:6) {
                                Circle().fill(c.name=="Bordeaux" || c.name=="Bleu nuit" || c.name=="Prune" ? c.solid : c.soft).frame(width:42,height:42)
                                    .overlay {if choice==c.name {Image(systemName:"checkmark").bold().foregroundStyle(.white).shadow(radius:2);Circle().stroke(c.text,lineWidth:2).padding(-3)}}
                                Text(c.name).font(.system(size:11)).lineLimit(2).minimumScaleFactor(0.8).frame(height:27,alignment:.top)
                            }
                        }.accessibilityAddTraits(choice==c.name ? .isSelected : [])
                    }
                }
                Text("Aperçu").font(.headline)
                VStack(spacing:10) {
                    SunsetMosque(hour:14,preview:colors.solid).frame(height:98).overlay(alignment:.leading) {Text("Tilawa").font(.system(.title,design:.serif).bold()).padding()}
                    Text("Ma séance du jour").font(.headline)
                    ProgressView(value:0.5).tint(colors.text).padding(.horizontal)
                    Text("Continuer ma séance").font(.subheadline.bold()).frame(maxWidth:.infinity).padding(11).foregroundStyle(.white).background(colors.solid,in:Capsule()).padding(12)
                }.foregroundStyle(colors.text).background(Palette.surface).clipShape(RoundedRectangle(cornerRadius:20))
                    .environment(\.colorScheme,mode.scheme ?? system)
            }.padding()
        }.background(Palette.ivory).foregroundStyle(colors.text).buttonStyle(.plain)
        .navigationTitle("Thèmes et apparence").navigationBarTitleDisplayMode(.inline)
        .onAppear {mode=saved}
        .toolbar {Button("Appliquer") {let d=UserDefaults.standard
            d.set(morning,forKey:"lightHour");d.set(evening,forKey:"darkHour");d.set(schedule,forKey:"scheduledMode")
            AppTheme.shared.name=choice;saved=mode;dismiss()}.disabled(schedule && morning>=evening).tint(colors.text)}
    }
}
