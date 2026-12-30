import SwiftUI
import SwiftData
import UniformTypeIdentifiers

struct ArchiveDocument:FileDocument {
    static var readableContentTypes:[UTType] {[.json]}
    var data:Data
    init(data:Data=Data()) {self.data=data}
    init(configuration:ReadConfiguration)throws {guard let data=configuration.file.regularFileContents else {throw CocoaError(.fileReadCorruptFile)};self.data=data}
    func fileWrapper(configuration:WriteConfiguration)throws->FileWrapper {FileWrapper(regularFileWithContents:data)}
}
@MainActor struct SettingsView:View {
    @AppStorage("preferredName.v1") private var name=""
    @AppStorage("readingTheme") private var theme="Blanc"
    var body:some View {
        Form {
            Section("Famille"){NavigationLink("Mode enfant"){FamilySetup()}}
            Section("Personnalisation") {NavigationLink {ThemeSettings()} label:{row("Thèmes et apparence","paintpalette",detail:AppTheme.shared.name)};NavigationLink {Form {TextField("Prénom facultatif",text:$name).textContentType(.givenName)}.navigationTitle("Prénom")} label:{row("Prénom","person",detail:name.isEmpty ? "Non renseigné" : name)}}
            Section("Lecture") {
                WakePreference()
                NavigationLink {MushafAppearanceView()} label:{row("Apparence du Moushaf","book",detail:theme)}
                NavigationLink {HighlightColorsView()} label:{row("Couleurs de surlignage","square.3.layers.3d")}
            }
            Section("Audio") {
                NavigationLink {TestFeedbackSettings()} label:{row("Test de mémorisation","graduationcap")}
                NavigationLink {VoiceSettingsView()} label:{row("Suivi vocal","mic")}
                NavigationLink {AudioView()} label:{row("Écoute et téléchargements","headphones")}
            }
            Section("Mes données") {NavigationLink {BackupRestorationView()} label:{row("Sauvegarde et restauration","icloud")}}
            Section("À propos") {NavigationLink {SourcesCreditsView()} label:{row("Sources et licences","doc.text")}}
        }.scrollContentBackground(.hidden).background(Palette.ivory).navigationTitle("Réglages").navigationBarTitleDisplayMode(.inline).tint(Palette.burgundy).foregroundStyle(Palette.burgundy)
    }
    private func row(_ title:String,_ symbol:String,detail:String?=nil)->some View {HStack(spacing:12) {Image(systemName:symbol).foregroundStyle(Palette.gold).frame(width:31,height:31).background(Palette.ivory,in:RoundedRectangle(cornerRadius:8));Text(title);Spacer();if let detail {Text(detail).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)}}.padding(.vertical,2)}
}
@MainActor struct MushafAppearanceView:View {
    @AppStorage(MadinaInkRenderer.preferenceKey) private var lightInk=true
    @AppStorage("madina1405") private var madina=false
    @AppStorage("readingTheme") private var theme="Blanc"
    @AppStorage("readerStudyBadge") private var showStudyBadge=true
    @AppStorage("westernVerses") private var western=false
    @AppStorage("tajweed") private var tajweed=true
    @AppStorage("showAnnotations") private var annotations=true
    private var selected:String {theme=="Nuit" || theme=="OLED" ? "Sombre" : theme=="Sépia" || theme=="Papier" ? "Sépia" : !tajweed ? "Monochrome" : "Blanc"}
    @AppStorage("bookCurl") private var curl=false
    private let themes=["Blanc","Sépia","Sombre","Monochrome"]
    var body:some View {
        Form {
            Section {
                Picker("Édition du Moushaf",selection:$madina) {
                    Text("Médine · QPC V4").tag(false)
                    Text("Médine 1405 · Tajwid").tag(true)
                }.pickerStyle(.inline).disabled(!CorpusRepository.hasMadina)
                .onChange(of:madina) { _,_ in ReadingHistoryStore.shared.updateEdition() }
                Picker("Transition des pages",selection:$curl) {
                    Text("Glissement").tag(false)
                    Text("Page tournée").tag(true)
                }
                if madina {
                    Toggle("Écriture fine",isOn:$lightInk).accessibilityIdentifier("madina-light-ink")
                    Text("Même calligraphie et même disposition des mots.").font(.footnote).foregroundStyle(.secondary)
                    Text("Édition expérimentale · 98 versets sans repères de couleur. Suivi vocal à confirmer sur iPhone.").font(.footnote).foregroundStyle(.secondary)
                }
            }
            Section {
                LazyVGrid(columns:[GridItem(.flexible()),GridItem(.flexible())],spacing:18) {ForEach(themes,id:\.self) {name in
                    Button {choose(name)} label:{VStack(spacing:9) {
                        ZStack(alignment:.topTrailing) {
                            Text((1...4).compactMap {VerifiedVoiceWords.words["1:1:\($0)"]}.joined(separator:" ")).font(.custom("AmiriQuran-Regular",size:20)).multilineTextAlignment(.center).foregroundStyle(name=="Sombre" ? Color.white : Color.black.opacity(name=="Monochrome" ? 0.6 : 1)).padding(12).frame(maxWidth:.infinity,minHeight:100).background(name=="Sombre" ? Color(white:0.14) : name=="Sépia" ? Color(red:0.96,green:0.9,blue:0.8) : Color.white,in:RoundedRectangle(cornerRadius:13)).overlay(RoundedRectangle(cornerRadius:13).stroke(selected==name ? Palette.burgundy : .gray.opacity(0.13),lineWidth:selected==name ? 2 : 1))
                            if selected==name {Image(systemName:"checkmark.circle.fill").padding(7).foregroundStyle(Palette.burgundy)}
                        }
                        Text(name).font(.subheadline)
                    }}.buttonStyle(.plain).accessibilityIdentifier("theme-\(name)")
                }}
                Menu("Autres nuances") {ForEach(["Crème","Papier","OLED"],id:\.self) {value in Button(value) {theme=value}}}.font(.caption)
            }
            Section {
                Toggle("Afficher le statut d’apprentissage et de révision",isOn:$showStudyBadge)
                Picker("Chiffres des versets",selection:$western) {Text("١ ٢ ٣ · Orientaux").tag(false);Text("1 2 3 · Occidentaux").tag(true)}
                Toggle("Tajwid en couleur",isOn:$tajweed)
                Toggle("Afficher mes annotations",isOn:$annotations)
                NavigationLink("Légende des couleurs du Tajwid") {TajweedLegendView()}
            }
        }.scrollContentBackground(.hidden).background(Palette.ivory).navigationTitle("Apparence du Moushaf").navigationBarTitleDisplayMode(.inline).tint(Palette.burgundy)
    }
    private func choose(_ value:String) {switch value {case "Sombre":theme="Nuit";case "Sépia":theme="Sépia";case "Monochrome":theme="Blanc";tajweed=false;default:theme="Blanc";tajweed=true}}
}
@MainActor struct HighlightColorsView:View {
    @State private var palette=HighlightPalette.shared
    @AppStorage("highlightOpacity.v1") private var opacity=0.3
    var body:some View {
        Form {
            Section {ForEach(0..<7,id:\.self) {i in ColorPicker(Palette.categoryNames[i],selection:Binding(get:{palette.color(i)},set:{palette.set($0,at:i)}),supportsOpacity:false)}}
            Section {
                HStack {Text("Opacité par défaut");Spacer();Text("\(Int(opacity*100)) %").foregroundStyle(.secondary)}
                Slider(value:$opacity,in:0.1...0.7).accessibilityLabel("Opacité par défaut")
                Text("Aperçu du surlignage").font(.subheadline).padding(10).frame(maxWidth:.infinity,alignment:.leading).background(palette.color(2).opacity(opacity),in:RoundedRectangle(cornerRadius:9))
            }
            Section {Button {palette.reset();opacity=0.3} label:{Label("Réinitialiser les couleurs",systemImage:"arrow.counterclockwise")}}
        }.scrollContentBackground(.hidden).background(Palette.ivory).navigationTitle("Couleurs de surlignage").navigationBarTitleDisplayMode(.inline).tint(Palette.burgundy)
    }
}
@MainActor struct BackupRestorationView:View {
    @Environment(\.modelContext) private var context
    @State private var exporting=false
    @State private var importing=false
    @State private var archive=ArchiveDocument()
    @State private var message:String?
    @AppStorage("backup.interval") private var interval=0
    @AppStorage("backup.audio") private var audio=false
    @AppStorage("backup.error") private var failure=""
    @State private var files=[URL]()
    @State private var preview:PersonalArchive?
    @State private var notes=true
    @State private var programme=true
    @State private var options=true
    private func inspect(_ data:Data)throws{
        let value=try JSONDecoder().decode(PersonalArchive.self,from:data)
        guard value.version==1 else{throw CocoaError(.fileReadCorruptFile)}
        preview=value
    }
    var body:some View {
        Form {
            Section("Mes sauvegardes"){
                Picker("Automatique",selection:$interval){
                    Text("Désactivée").tag(0)
                    Text("Après une séance").tag(-1)
                    Text("Chaque jour").tag(1)
                    Text("Chaque semaine").tag(7)
                }
                Toggle("Inclure mes récitations audio",isOn:$audio)
                Text("Sauvegarde locale à l’ouverture ou après activité. Exporte une copie dans Fichiers avant une réinstallation.").font(.caption)
                if !failure.isEmpty{Text(failure).foregroundStyle(.red)}
                Button("Sauvegarder maintenant"){
                    do{try LocalCopies.create(context,kind:"Manuelle");files=LocalCopies.list()}catch{message=error.localizedDescription}
                }
            }
            if let value=preview{
                Section("Avant de fusionner"){
                    Text("Annotations · \((try? context.fetchCount(FetchDescriptor<Annotation>())) ?? 0) actuelles / \(value.annotations.count) dans la copie")
                    Text("Signets · \((try? context.fetchCount(FetchDescriptor<Bookmark>())) ?? 0) actuels / \(value.bookmarks.count) dans la copie")
                    Text("Enregistrements dans la copie · \(value.recordings?.count ?? 0)")
                    Toggle("Annotations et signets",isOn:$notes)
                    Toggle("Programme, séances et audio",isOn:$programme)
                    Toggle("Préférences et Tafsir importé",isOn:$options)
                    Text("Les données existantes sont conservées. Une copie de sécurité sera créée avant la fusion.").font(.caption)
                    Button("Confirmer la fusion"){
                        do{
                            var copy=value
                            if !notes {copy.annotations=[];copy.bookmarks=[];copy.collections=[]}
                            if !programme {copy.programme=nil;copy.days=[];copy.recordings=nil}
                            if !options {copy.preferences=nil;copy.importedTafsir=nil}
                            try LocalCopies.create(context,kind:"Sécurité")
                            try PersonalArchive.restore(JSONEncoder().encode(copy),into:context)
                            preview=nil;files=LocalCopies.list();message="Fusion terminée."
                        }catch{message=error.localizedDescription}
                    }.disabled(!notes && !programme && !options)
                    Button("Annuler"){preview=nil}
                }
            }
            Section("Historique"){
                ForEach(files,id:\.self){url in
                    VStack(alignment:.leading){
                        Text(url.deletingPathExtension().lastPathComponent.components(separatedBy:"_").first ?? "")
                        Text(((try? url.resourceValues(forKeys:[.creationDateKey]))?.creationDate ?? Date()).formatted()).font(.caption)
                        HStack{
                            Button("Comparer"){do{try inspect(Data(contentsOf:url))}catch{message=error.localizedDescription}}
                            Spacer()
                            ShareLink(item:url){Label("Exporter",systemImage:"square.and.arrow.up")}
                        }.buttonStyle(.borderless)
                    }
                }
            }.onAppear{files=LocalCopies.list()}
            Section {
                Button("Exporter ma sauvegarde",systemImage:"square.and.arrow.up") {do {archive=ArchiveDocument(data:try PersonalArchive.export(from:context,includeAudio:audio));exporting=true} catch {message=error.localizedDescription}}
                Button("Restaurer une sauvegarde",systemImage:"square.and.arrow.down") {importing=true}
                Text("Notes, signets, lectures, programme et préférences sont inclus. Audio facultatif. L’import conserve les données déjà présentes.").font(.footnote).foregroundStyle(.secondary)
            }
        }.scrollContentBackground(.hidden).background(Palette.ivory).navigationTitle("Sauvegarde et restauration").navigationBarTitleDisplayMode(.inline)
            .fileExporter(isPresented:$exporting,document:archive,contentType:.json,defaultFilename:"Tilawa-sauvegarde") {if case .failure(let error)=$0 {message=error.localizedDescription}}
            .fileImporter(isPresented:$importing,allowedContentTypes:[.json]) {result in
                do {let url=try result.get();let access=url.startAccessingSecurityScopedResource();defer {if access {url.stopAccessingSecurityScopedResource()}};guard (try url.resourceValues(forKeys:[.fileSizeKey]).fileSize ?? 0)<256_000_000 else {throw CocoaError(.fileReadTooLarge)};try inspect(Data(contentsOf:url))} catch {message=error.localizedDescription}
            }
            .alert("Mes données",isPresented:Binding(get:{message != nil},set:{if !$0 {message=nil}})) {Button("Fermer") {}} message:{Text(message ?? "")}
    }
}
@MainActor struct SourcesCreditsView:View {
    var body:some View {
        List {
            Section("Tilawa") {Text("Lecture, apprentissage et révisions du Coran.");Text("Version \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.9.0")").font(.caption).foregroundStyle(.secondary)}
            Section("Traductions") {
                Text("Traduction complète : Muhammad Hamidullah / Tanzil.")
                Text("Mot à mot français : Dr Usama Nonnenmacher. Édition libre de droits, conservée séparément de la traduction complète.")
                Link("Mutashabihat ul Quran · QUL / Tarteel · CC BY 4.0",destination:URL(string:"https://qul.tarteel.ai/resources/mutashabihat/mutashabihat-ul-quran?tab=docs")!)
                Link("Licence CC BY 4.0",destination:URL(string:"https://creativecommons.org/licenses/by/4.0/")!)
                Link("Attribution et licence du mot à mot",destination:URL(string:"https://qul.tarteel.ai/resources/translation/french-wbw-translation?tab=licence")!)
                Text("As-Sa’di est le seul tafsir embarqué. Sa traduction française assistée par IA peut contenir des erreurs.").font(.footnote)
                Link("Tafsir Ibn Kathir abrégé · traduction française de Tafsir.be",destination:URL(string:"https://tafsir.be/")!)
            }
            Section("Texte et polices") {
                Link("Tanzil · texte coranique conservé",destination:URL(string:"https://tanzil.net")!)
                Link("Médine 1405 · disposition et couleurs",destination:URL(string:"https://github.com/nacer80/moshaf/blob/main/NOTICE.md")!)
                Link("QPC V4 Tajweed · polices et disposition",destination:URL(string:"https://qul.tarteel.ai/resources/font/qpc-v4-tajweed-font?tab=licence")!)
                Text("Polices : King Fahad Glorious Quran Printing Complex. Couleurs Tajwid : Dar Al-Maarifah, Dr Taha Subhi. Fontes couleur : Ayman Siddiqui et son équipe, via QUL / Tarteel. Usage non commercial selon leurs conditions.").font(.footnote)
                Link("Amiri Quran · SIL Open Font License",destination:URL(string:"https://github.com/aliftype/amiri")!)
            }
            Section("Récitations") {Text("Récitations importées et fichiers audio téléchargés à la demande depuis EveryAyah. Les droits restent ceux de leurs ayants droit. Aucun enregistrement personnel n’est envoyé à un serveur.").font(.footnote);Text("Minutages adaptés par Tilawa · CC BY 4.0").font(.caption);Link("cpfair · quran-align",destination:URL(string:"https://github.com/cpfair/quran-align")!);Link("QuranLife",destination:URL(string:"https://github.com/QuranLife/TimingFilesCode")!);Link("Licence CC BY 4.0",destination:URL(string:"https://creativecommons.org/licenses/by/4.0/")!);Link("EveryAyah",destination:URL(string:"https://everyayah.com/")!)}
            Section {NavigationLink("Notices et crédits détaillés") {OfflineNoticesView()}}
        }.navigationTitle("Sources et licences").navigationBarTitleDisplayMode(.inline)
    }
}
@MainActor struct OfflineNoticesView:View {
    @State private var notices:[OfflineNotice]=[]
    @State private var error:String?
    var body:some View {
        List {
            ForEach(notices.filter {!$0.url.contains("kutub.io")}) {notice in Section(notice.id) {Text(notice.text).font(.footnote).textSelection(.enabled);if let url=URL(string:notice.url) {Link("Source officielle",destination:url)}}}
            if let url=Bundle.main.url(forResource:"FRENCH-WBW-NOTICE",withExtension:"md",subdirectory:"Library"),let text=try? String(contentsOf:url,encoding:.utf8) {Section("Mot à mot français") {Text(text).font(.footnote).textSelection(.enabled)}}
            if let error {Text(error).foregroundStyle(.red)}
        }.navigationTitle("Notices et crédits").task {do {notices=try await OfflineLibrary.shared.notices()} catch {self.error=error.localizedDescription}}
    }
}
