import SwiftUI

@MainActor struct VerseTranslationPanel:View {
    let reference:String
    @Environment(\.dismiss) private var dismiss
    @State private var arabic:OfflineVerse?
    @State private var tafsir=false
    var body:some View {
        NavigationStack {
            ScrollView { VStack(alignment:.leading,spacing:18) {
                if let arabic { Text(arabic.text).font(.custom("AmiriQuran-Regular",size:29)).frame(maxWidth:.infinity,alignment:.trailing).multilineTextAlignment(.trailing) }
                Text(FrenchTranslation.verse(reference) ?? "Traduction indisponible pour ce passage").font(.body).lineSpacing(5)
                Text(FrenchTranslation.edition?.translator ?? "").font(.caption).foregroundStyle(.secondary)
                Button("Lire le Tafsir",systemImage:"book") { tafsir=true }.buttonStyle(.borderedProminent).tint(Palette.brand)
            }.padding(22) }.navigationTitle(reference).navigationBarTitleDisplayMode(.inline).toolbar { Button("Fermer") { dismiss() } }
        }.presentationDetents([.medium,.large]).fullScreenCover(isPresented:$tafsir) { UnifiedTafsirReader(reference:reference) }
        .task { let parts=reference.split(separator:":").compactMap {Int($0)};if parts.count==2 { arabic=try? await OfflineLibrary.shared.verse(chapter:parts[0],verse:parts[1]) } }
    }
}
