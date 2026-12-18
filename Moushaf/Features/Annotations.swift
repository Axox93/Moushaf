import SwiftUI
import SwiftData

@MainActor struct AnnotationEditor:View {
    let page:QuranPage
    let word:QuranWord
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var start=""
    @State private var end=""
    @State private var note=""
    @State private var category=0
    @State private var opacity=0.3
    @State private var review=false
    @State private var error:String?
    var body:some View {
        NavigationStack { Form {
            Section("Sélection · page \(page.id)") {
                Picker("Début",selection:$start) { ForEach(page.words) { Text($0.id).tag($0.id) } }
                Picker("Fin",selection:$end) { ForEach(page.words) { Text($0.id).tag($0.id) } }
                Text("La plage peut traverser plusieurs lignes de cette page.").font(.caption).foregroundStyle(.secondary)
            }
            Section("Annotation") {
                Picker("Catégorie",selection:$category) { ForEach(0..<7,id:\.self) { Text(Palette.categoryNames[$0]).tag($0) } }
                HStack { ForEach(0..<7,id:\.self) { i in Button { category=i } label:{ Circle().fill(Palette.categories[i]).frame(width:30,height:30).overlay { if i==category { Image(systemName:"checkmark").foregroundStyle(.black) } } }.buttonStyle(.plain).accessibilityLabel(Palette.categoryNames[i]) } }
                TextEditor(text:$note).frame(minHeight:120).accessibilityLabel("Ma note")
                Slider(value:$opacity,in:0.1...0.7) { Text("Opacité") }
                Toggle("À revoir manuellement",isOn:$review)
            }
            if let error { Text(error).foregroundStyle(.red) }
        }.navigationTitle("Annoter \(word.verseKey)").toolbar {
            ToolbarItem(placement:.cancellationAction) { Button("Annuler") { dismiss() } }
            ToolbarItem(placement:.confirmationAction) { Button("Enregistrer") {
                let item=Annotation(startID:start,endID:end,page:page.id,note:note,category:category,review:review);item.opacity=opacity;context.insert(item)
                do { try context.save();dismiss() } catch { context.rollback();self.error=error.localizedDescription }
            }.disabled(start.isEmpty || end.isEmpty) }
        }.onAppear { let verseWords=page.words.filter {$0.verseKey==word.verseKey};start=verseWords.first?.id ?? word.id;end=verseWords.last?.id ?? word.id } }
    }
}

@MainActor struct NotesView:View {
    let reviewOnly:Bool
    let open:(Int)->Void
    @Environment(\.modelContext) private var context
    @Query(sort:\Annotation.modified,order:.reverse) private var notes:[Annotation]
    @State private var search=""
    @State private var error:String?
    private var filtered:[Annotation] { notes.filter { (!reviewOnly || $0.review) && (search.isEmpty || $0.note.localizedStandardContains(search) || $0.startID.contains(search)) } }
    var body:some View {
        List {
            if filtered.isEmpty { ContentUnavailableView(reviewOnly ? "Aucun passage à revoir" : "Aucune note",systemImage:"pencil",description:Text("Un appui long sur un mot ouvre les annotations.")) }
            ForEach(filtered) { item in
                VStack(alignment:.leading,spacing:8) {
                    Button("\(item.startID) → \(item.endID) · page \(item.page)") { open(item.page) }.font(.headline)
                    Text(item.note.isEmpty ? Palette.categoryNames[item.category] : item.note)
                    Toggle("Corrigé",isOn:Binding(get:{item.corrected},set:{item.corrected=$0;item.modified=Date();save()}))
                }.listRowBackground(Palette.categories[item.category].opacity(0.08))
            }.onDelete { indexes in let selected=filtered;for index in indexes { context.delete(selected[index]) };save() }
        }.navigationTitle(reviewOnly ? "À revoir" : "Mes notes").searchable(text:$search)
            .alert("Enregistrement impossible",isPresented:Binding(get:{error != nil},set:{if !$0 { error=nil }})) { Button("Fermer") {} } message:{ Text(error ?? "") }
    }
    private func save() { do { try context.save() } catch { self.error=error.localizedDescription } }
}

@MainActor struct BookmarksView:View {
    let open:(Int)->Void
    @Environment(\.modelContext) private var context
    @Query(sort:\Bookmark.created,order:.reverse) private var marks:[Bookmark]
    @Query private var collections:[BookmarkCollection]
    @State private var search=""
    @State private var collectionName=""
    @State private var collectionColor=0
    @State private var selectedCollection:UUID?
    @State private var error:String?
    private var filtered:[Bookmark] { marks.filter { (selectedCollection==nil || $0.collectionID==selectedCollection) && (search.isEmpty || ($0.wordID ?? "Page \($0.page)").localizedStandardContains(search)) } }
    var body:some View {
        NavigationStack { List {
            Section("Collections") {
                HStack { TextField("Nouvelle collection",text:$collectionName);Picker("Couleur",selection:$collectionColor) { ForEach(0..<7,id:\.self) { Text(Palette.categoryNames[$0]).tag($0) } }.labelsHidden();Button("Créer") { context.insert(BookmarkCollection(name:collectionName,color:collectionColor));collectionName="";save() }.disabled(collectionName.trimmingCharacters(in:.whitespaces).isEmpty) }
                Picker("Filtrer",selection:$selectedCollection) { Text("Tous les signets").tag(nil as UUID?);ForEach(collections) { Text($0.name).tag(Optional($0.id)) } }
            }
            Section("Mes signets") {
                if filtered.isEmpty { Text("Aucun signet. Utilisez le marque-page ou le menu d’un verset dans le lecteur.").foregroundStyle(.secondary) }
                ForEach(filtered) { mark in
                    HStack { Button { open(mark.page) } label:{ Label(mark.wordID ?? "Page \(mark.page)",systemImage:mark.wordID==nil ? "bookmark.fill" : "bookmark").font(.headline) };Spacer();Menu { Button("Sans collection") { mark.collectionID=nil;save() };ForEach(collections) { collection in Button(collection.name) { mark.collectionID=collection.id;save() } } } label:{ Image(systemName:"folder") } }
                }.onDelete { indexes in let values=filtered;for index in indexes { context.delete(values[index]) };save() }
            }
            NavigationLink("Notes et surlignages") { NotesView(reviewOnly:false,open:open) }
        }.navigationTitle("Mes signets").searchable(text:$search)
            .alert("Enregistrement impossible",isPresented:Binding(get:{error != nil},set:{if !$0 {error=nil}})) { Button("Fermer") {} } message:{Text(error ?? "")}
        }
    }
    private func save() { do { try context.save() } catch { self.error=error.localizedDescription } }
}
