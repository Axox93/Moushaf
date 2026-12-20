import SwiftUI
import SwiftData
import UniformTypeIdentifiers

struct ArchiveDocument:FileDocument {
    static var readableContentTypes:[UTType] { [.json] }
    var data:Data
    init(data:Data=Data()) { self.data=data }
    init(configuration:ReadConfiguration) throws { guard let data=configuration.file.regularFileContents else { throw CocoaError(.fileReadCorruptFile) };self.data=data }
    func fileWrapper(configuration:WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents:data) }
}

@MainActor struct SettingsView:View {
    @Environment(\.modelContext) private var context
    @AppStorage("readingTheme") private var theme="Blanc"
    @AppStorage("tajweed") private var tajweed=true
    @AppStorage("showAnnotations") private var annotations=true
    @AppStorage("renderMode") private var renderMode=RenderMode.vector.rawValue
    @AppStorage("preferredName.v1") private var name=""
    @AppStorage("highlightOpacity.v1") private var highlightOpacity=0.3
    @State private var palette=HighlightPalette.shared
    @State private var exporting=false
    @State private var importing=false
    @State private var archive=ArchiveDocument()
    @State private var message:String?
    var body:some View {
        NavigationStack { Form {
            Section("Accueil") { TextField("Prénom facultatif",text:$name).textContentType(.givenName) }
            Section { NavigationLink { VoiceSettingsView() } label:{ Label("Suivi vocal",systemImage:"mic") };NavigationLink { AudioView() } label:{ Label("Écoute et téléchargements",systemImage:"headphones") } }
            Section("Apparence") {
                Text("Lecture du moushaf QPC V4 Tajweed en 604 pages. Le zoom conserve la disposition et les fins de lignes du livre.").font(.caption).foregroundStyle(.secondary)
                Picker("Thème de lecture",selection:$theme) { ForEach(["Blanc","Crème","Papier","Sépia","Nuit","OLED"],id:\.self) { Text($0) } }
                    .disabled(Bundle.main.url(forResource:"corpus",withExtension:"sqlite",subdirectory:"Corpus")==nil)
                Text("Les thèmes utilisent les palettes claires, sombres, sépia et monochromes de la police QPC originale.").font(.caption).foregroundStyle(.secondary)
                NavigationLink("Légende des couleurs Tajweed") { TajweedLegendView() }
                Toggle("Tajweed en couleur",isOn:$tajweed)
                    .disabled(Bundle.main.url(forResource:"corpus",withExtension:"sqlite",subdirectory:"Corpus")==nil)
                Toggle("Afficher mes annotations",isOn:$annotations)
                Picker("Moteur",selection:$renderMode) { ForEach(RenderMode.allCases,id:\.rawValue) { Text($0.rawValue).tag($0.rawValue) } }
                    .disabled(Bundle.main.url(forResource:"corpus",withExtension:"sqlite",subdirectory:"Corpus")==nil)
                Text("Le rendu vectoriel reprend les contours COLR/CPAL de la police QPC officielle. Le mode Core Text permet de vérifier ses couleurs natives sur appareil. Le mode monochrome utilise toujours les contours vectoriels.").font(.caption).foregroundStyle(.secondary)
            }
            Section("Médaillons") { Text("Médaillons QPC originaux conservés. Le remplacement décoratif attend la validation de l’isolation des marqueurs et de leurs largeurs.").foregroundStyle(.secondary) }
            Section("Mes sept couleurs") {
                ForEach(0..<7,id:\.self) { index in ColorPicker(Palette.categoryNames[index],selection:Binding(get:{palette.color(index)},set:{palette.set($0,at:index)}),supportsOpacity:false) }
                Slider(value:$highlightOpacity,in:0.1...0.7) { Text("Opacité par défaut") }
                Text("Opacité : \(Int(highlightOpacity*100)) %").font(.caption)
            }
            Section("Mes données") {
                NavigationLink("Mon vocabulaire") { VocabularyView() }
                Button("Exporter notes, signets et historique",systemImage:"square.and.arrow.up") { do { archive=ArchiveDocument(data:try PersonalArchive.export(from:context));exporting=true } catch { message=error.localizedDescription } }
                Button("Importer une sauvegarde",systemImage:"square.and.arrow.down") { importing=true }
                Text("Stockage local SwiftData versionné. iCloud n’est pas activé dans cette version ; aucun compte n’est nécessaire.").font(.caption).foregroundStyle(.secondary)
            }
            Section("Sources et licences") {
                NavigationLink("Lire les notices incluses") { OfflineNoticesView() }
                Link("Coran : Tanzil, version 1.1 · texte conservé",destination:URL(string:"https://tanzil.net")!)
                Link("Amiri Quran · SIL Open Font License 1.1",destination:URL(string:"https://github.com/aliftype/amiri")!)
                Text("Les traductions françaises des tafsirs utilisent une assistance IA et peuvent contenir des erreurs. Les pages françaises absentes sont signalées ; aucun commentaire n’est généré par Tilawa.").font(.caption)
                Link("Police QPC V4 Tajweed · usage non commercial",destination:URL(string:"https://qul.tarteel.ai/resources/font/qpc-v4-tajweed-font?tab=licence")!)
                Link("Disposition Médine 1441H · CC BY 4.0",destination:URL(string:"https://qul.tarteel.ai/resources/mushaf-layout/kfgqpc-v4-layout-1441h-print?tab=licence")!)
                Text("Polices : King Fahad Glorious Quran Printing Complex. Couleurs Tajweed : Dar Al-Maarifah, Dr Taha Subhi. Fontes couleur : Ayman Siddiqui et son équipe, via QUL / Tarteel. Redistribution commerciale soumise à autorisation écrite.").font(.caption)
                Text("Les véritables polices QPC V4 et leur disposition en pages sont incluses. Le texte Tanzil sert à la recherche et aux extraits copiables. Les ressources QPC sont réservées à un usage non commercial selon leurs conditions.").font(.caption).foregroundStyle(.secondary)
            }
        }.navigationTitle("Réglages")
            .fileExporter(isPresented:$exporting,document:archive,contentType:.json,defaultFilename:"Tilawa-sauvegarde") { result in if case .failure(let error)=result { message=error.localizedDescription } }
            .fileImporter(isPresented:$importing,allowedContentTypes:[.json]) { result in
                do { let url=try result.get();let access=url.startAccessingSecurityScopedResource();defer { if access {url.stopAccessingSecurityScopedResource()} };let size=try url.resourceValues(forKeys:[.fileSizeKey]).fileSize ?? 0;guard size<20_000_000 else {throw CocoaError(.fileReadTooLarge)};try PersonalArchive.restore(Data(contentsOf:url),into:context);message="Sauvegarde importée. Les identifiants déjà présents sont conservés." } catch { message=error.localizedDescription }
            }
            .alert("Mes données",isPresented:Binding(get:{message != nil},set:{if !$0 {message=nil}})) { Button("Fermer") {} } message:{Text(message ?? "")}
        }
    }
}

@MainActor struct OfflineNoticesView:View {
    @State private var notices:[OfflineNotice]=[]
    @State private var error:String?
    var body:some View {
        List {
            ForEach(notices.filter { !$0.url.contains("kutub.io") }) { notice in
                Section(notice.id) { Text(notice.text).font(.footnote).textSelection(.enabled);if let url=URL(string:notice.url) { Link("Voir la source officielle",destination:url) } }
            }
            if let error { Text(error).foregroundStyle(.red) }
        }
        .navigationTitle("Sources et licences")
        .task { do { notices=try await OfflineLibrary.shared.notices() } catch { self.error=error.localizedDescription } }
    }
}
