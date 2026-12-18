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
    @AppStorage("readingTheme") private var theme="Crème"
    @AppStorage("tajweed") private var tajweed=true
    @AppStorage("showAnnotations") private var annotations=true
    @AppStorage("renderMode") private var renderMode=RenderMode.vector.rawValue
    @State private var exporting=false
    @State private var importing=false
    @State private var archive=ArchiveDocument()
    @State private var message:String?
    var body:some View {
        NavigationStack { Form {
            Section("Apparence") {
                Picker("Thème de lecture",selection:$theme) { ForEach(["Blanc","Crème","Papier","Sépia","Nuit","OLED"],id:\.self) { Text($0) } }
                Text("Pour préserver le contraste des couleurs QPC, la page reste claire dans les thèmes Nuit et OLED jusqu’à validation d’une palette sombre sur iPhone.").font(.caption).foregroundStyle(.secondary)
                Toggle("Tajweed en couleur",isOn:$tajweed)
                Toggle("Afficher mes annotations",isOn:$annotations)
                Picker("Moteur",selection:$renderMode) { ForEach(RenderMode.allCases,id:\.rawValue) { Text($0.rawValue).tag($0.rawValue) } }
                Text("Le rendu vectoriel reprend les contours COLR/CPAL de la police QPC officielle. Le mode Core Text permet de vérifier ses couleurs natives sur appareil. Le mode monochrome utilise toujours les contours vectoriels.").font(.caption).foregroundStyle(.secondary)
            }
            Section("Médaillons") { Text("Médaillons QPC originaux conservés. Le remplacement décoratif attend la validation de l’isolation des marqueurs et de leurs largeurs.").foregroundStyle(.secondary) }
            Section("Mes données") {
                Button("Exporter notes, signets et historique",systemImage:"square.and.arrow.up") { do { archive=ArchiveDocument(data:try PersonalArchive.export(from:context));exporting=true } catch { message=error.localizedDescription } }
                Button("Importer une sauvegarde",systemImage:"square.and.arrow.down") { importing=true }
                Text("Stockage local SwiftData versionné. iCloud n’est pas activé dans cette version ; aucun compte n’est nécessaire.").font(.caption).foregroundStyle(.secondary)
            }
            Section("Sources et licences") {
                Link("Police QPC V4 Tajweed · usage non commercial",destination:URL(string:"https://qul.tarteel.ai/resources/font/qpc-v4-tajweed-font?tab=licence")!)
                Link("Disposition Médine 1441H · CC BY 4.0",destination:URL(string:"https://qul.tarteel.ai/resources/mushaf-layout/kfgqpc-v4-layout-1441h-print?tab=licence")!)
                Text("Polices : King Fahad Glorious Quran Printing Complex. Couleurs Tajweed : Dar Al-Maarifah, Dr Taha Subhi. Fontes couleur : Ayman Siddiqui et son équipe, via QUL / Tarteel. Redistribution commerciale soumise à autorisation écrite.").font(.caption)
                Text("Prototype de développement : cinq pages de contrôle. Les licences du jeu de glyphes et de la traduction française restent à confirmer avant diffusion. Consultez SOURCES.md.").font(.caption).foregroundStyle(.secondary)
            }
        }.navigationTitle("Réglages")
            .fileExporter(isPresented:$exporting,document:archive,contentType:.json,defaultFilename:"Moushaf-sauvegarde") { result in if case .failure(let error)=result { message=error.localizedDescription } }
            .fileImporter(isPresented:$importing,allowedContentTypes:[.json]) { result in
                do { let url=try result.get();let access=url.startAccessingSecurityScopedResource();defer { if access {url.stopAccessingSecurityScopedResource()} };let size=try url.resourceValues(forKeys:[.fileSizeKey]).fileSize ?? 0;guard size<20_000_000 else {throw CocoaError(.fileReadTooLarge)};try PersonalArchive.restore(Data(contentsOf:url),into:context);message="Sauvegarde importée. Les identifiants déjà présents sont conservés." } catch { message=error.localizedDescription }
            }
            .alert("Mes données",isPresented:Binding(get:{message != nil},set:{if !$0 {message=nil}})) { Button("Fermer") {} } message:{Text(message ?? "")}
        }
    }
}
