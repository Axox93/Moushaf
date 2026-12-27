import SwiftUI
import UniformTypeIdentifiers

@MainActor struct ImportedTafsirView:View {
    let reference:String
    @State private var store=ImportedTafsirStore.shared
    @State private var importing=false
    @State private var format=false
    @State private var pending:Data?
    @State private var replace=false
    @State private var error:String?
    @AppStorage("tafsirTextSize") private var size=18.0
    var body:some View {
        ScrollView {
            VStack(alignment:.leading,spacing:18) {
                if let edition=store.edition {
                    HStack {Text(edition.title).font(.subheadline.bold());Spacer();Menu {Button("Importer une autre édition") {importing=true};Button("Format du fichier") {format=true}} label:{Image(systemName:"ellipsis.circle").frame(width:40,height:40)}}
                    Text("Édition française importée · conservée sur cet iPhone").font(.caption).foregroundStyle(.secondary)
                    if let entry=store.entry(reference) {
                        if let end=entry.toAyah,end>entry.ayah {Text("Commentaire des versets \(entry.surah):\(entry.ayah) à \(end)").font(.caption).foregroundStyle(.secondary)}
                        Text(entry.text).font(.system(size:size,design:.serif)).textSelection(.enabled).frame(maxWidth:.infinity,alignment:.leading).accessibilityIdentifier("imported-tafsir-text")
                    } else {ContentUnavailableView("Commentaire non importé pour ce verset",systemImage:"book.closed",description:Text("Cette édition peut être partielle. Tu peux choisir As-Sa’di dans le menu Tafsir."))}
                    DisclosureGroup("Source de cette édition") {
                        VStack(alignment:.leading,spacing:8) {Text(edition.author);Text(edition.source?.isEmpty==false ? edition.source! : "Source non renseignée dans le fichier.");if let license=edition.license,!license.isEmpty {Text(license)}}.font(.caption).foregroundStyle(.secondary)
                    }
                } else {
                    ContentUnavailableView("Ibn Kathir en français",systemImage:"book.closed",description:Text("Aucune édition française n’est embarquée : les droits de réutilisation des sources trouvées restent à confirmer."))
                    Text(store.error ?? "Tu peux importer ton édition JSON autorisée. Elle sera consultable hors connexion, directement au verset choisi.").font(.subheadline).foregroundStyle(.secondary)
                    Button("Importer une édition française",systemImage:"square.and.arrow.down") {importing=true}.buttonStyle(StudyPrimaryButton()).accessibilityIdentifier("ibn-kathir-import")
                    Button("Voir le format JSON") {format=true}.font(.subheadline)
                    Link("Ibn Kathir français chez Greentech",destination:URL(string:"https://gtaf.org/blog/french-word-by-word-quran-translation/")!).font(.caption)
                }
            }.padding(20)
        }.background(Palette.ivory).id(reference)
        .fileImporter(isPresented:$importing,allowedContentTypes:[.json]) {result in
            do {
                let url=try result.get(),access=url.startAccessingSecurityScopedResource();defer {if access {url.stopAccessingSecurityScopedResource()}}
                let count=try url.resourceValues(forKeys:[.fileSizeKey]).fileSize ?? 0
                guard count<=32_000_000 else {throw ImportedTafsirError.tooLarge}
                let data=try Data(contentsOf:url);_ = try ImportedTafsirStore.decode(data)
                if store.edition != nil || store.error != nil {pending=data;replace=true} else {try store.install(data)}
            } catch {
                if (error as? CocoaError)?.code != .userCancelled {self.error=error.localizedDescription}
            }
        }
        .confirmationDialog("Remplacer l’édition importée ?",isPresented:$replace,titleVisibility:.visible) {
            Button("Remplacer l’édition",role:.destructive) {do {if let pending {try store.install(pending)};pending=nil} catch {self.error=error.localizedDescription}}
            Button("Annuler",role:.cancel) {pending=nil}
        } message:{Text("Tes notes, tes validations et As-Sa’di seront conservés.")}
        .alert("Importation impossible",isPresented:Binding(get:{error != nil},set:{if !$0 {error=nil}})) {Button("Fermer") {error=nil}} message:{Text(error ?? "")}
        .sheet(isPresented:$format) {formatView}
    }
    private var formatView:some View {
        NavigationStack {
            ScrollView {VStack(alignment:.leading,spacing:16) {
                Text("Une entrée par verset ou groupe de versets, en français. Remplace le texte vide par le contenu de ton édition autorisée.").font(.subheadline)
                Text(Self.example).font(.system(size:12,design:.monospaced)).textSelection(.enabled)
                Text("toAyah est facultatif. Les groupes ne doivent pas se chevaucher. Un fichier incomplet reste utilisable ; un commentaire absent ne sera pas inventé.").font(.caption).foregroundStyle(.secondary)
            }.padding()}.navigationTitle("Format JSON").navigationBarTitleDisplayMode(.inline).toolbar {Button("Fermer") {format=false}}
        }.presentationDetents([.medium,.large])
    }
    private static let example="""
    {
      "version": 1,
      "title": "Mon édition française",
      "author": "Ibn Kathir",
      "language": "fr",
      "source": "Édition et traducteur",
      "license": "Conditions de mon édition",
      "verses": [
        {"surah": 1, "ayah": 1, "text": ""}
      ]
    }
    """
}
