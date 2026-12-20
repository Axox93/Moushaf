import SwiftUI

@MainActor struct VocabularyView:View {
    @State private var store=VocabularyStore.shared
    @State private var search=""
    @State private var page:PageDestination?
    private var filtered:[VocabularyWord] { store.words.filter { search.isEmpty || $0.arabic.contains(search) || ($0.meaning?.localizedStandardContains(search) ?? false) || $0.id.contains(search) } }
    var body:some View {
        List {
            if let error=store.error { Text(error).foregroundStyle(.red) }
            if filtered.isEmpty { ContentUnavailableView("Mon vocabulaire",systemImage:"character.book.closed",description:Text("Ajoutez des mots depuis le menu de traduction du lecteur.")) }
            ForEach(filtered) { item in Button { page = .init(id:item.page,reference:item.id) } label:{ VStack(alignment:.leading,spacing:9) { Text(item.arabic).font(.custom("AmiriQuran-Regular",size:29)).frame(maxWidth:.infinity,alignment:.trailing);Text(item.meaning ?? "Définition mot à mot indisponible").font(.body);Text(item.id).font(.caption).foregroundStyle(.secondary) } }.foregroundStyle(.primary) }.onDelete { indexes in let values=filtered;for index in indexes { store.remove(values[index].id) } }
        }.navigationTitle("Vocabulaire").searchable(text:$search).fullScreenCover(item:$page) { ReaderView(initialPage:$0.id,initialReference:$0.reference) }
    }
}
