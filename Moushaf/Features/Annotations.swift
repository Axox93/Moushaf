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
    @State private var existingID:UUID?
    @State private var tafsir=false
    @State private var undo:AnnotationUndo?
    @State private var highlightRemoved=false
    @State private var highlightEnabled=true
    @State private var highlightChanged=false
    var body:some View {
        NavigationStack { Form {
            Section {
                Button("Lire le Tafsir",systemImage:"book") { tafsir=true }.buttonStyle(.borderedProminent)
                Button("Écouter le verset",systemImage:"play") {
                    let audio=AudioPlayer.shared
                    if let track=audio.tracks.first(where:{$0.chapter==word.chapter && $0.verse==word.verse}) { audio.load(track);audio.play() }
                    else { error="Aucun enregistrement local disponible pour ce verset." }
                }
                Button("Ajouter aux favoris",systemImage:"bookmark") { context.insert(Bookmark(page:page.id,wordID:word.id));try? context.save() }
            }
            Section("Sélection · page \(page.id)") {
                Picker("Début",selection:$start) { ForEach(page.words) { Text($0.id).tag($0.id) } }
                Picker("Fin",selection:$end) { ForEach(page.words) { Text($0.id).tag($0.id) } }
                Text("La plage peut traverser plusieurs lignes de cette page.").font(.caption).foregroundStyle(.secondary)
            }
            Section("Annotation") {
                Toggle("Surligner la sélection",isOn:Binding(get:{highlightEnabled},set:{highlightEnabled=$0;highlightRemoved = !$0;highlightChanged=true}))
                Picker("Catégorie",selection:$category) { ForEach(0..<7,id:\.self) { Text(Palette.categoryNames[$0]).tag($0) } }
                HStack { ForEach(0..<7,id:\.self) { i in Button { category=i } label:{ Circle().fill(Palette.categories[i]).frame(width:30,height:30).overlay { if i==category { Image(systemName:"checkmark").foregroundStyle(.black) } } }.buttonStyle(.plain).accessibilityLabel(Palette.categoryNames[i]) } }
                TextEditor(text:$note).frame(minHeight:120).accessibilityLabel("Ma note")
                Slider(value:$opacity,in:0.1...0.7) { Text("Opacité") }
                Toggle("À revoir manuellement",isOn:$review)
            }
            Section {
                Button("Retirer le surlignage",systemImage:"eraser",role:.destructive) {
                    guard let a=page.words.firstIndex(where:{$0.id==start}),let b=page.words.firstIndex(where:{$0.id==end}) else { return }
                    do { undo=try AnnotationService.remove(words:Set(page.words[min(a,b)...max(a,b)].map(\.id)),page:page,context:context);highlightRemoved=true;highlightEnabled=false } catch { self.error=error.localizedDescription }
                }
                if let undo { HStack { Text("Surlignage retiré");Button("Annuler") { do { try AnnotationService.restore(undo,context:context);self.undo=nil;highlightRemoved=false;highlightEnabled=undo.values.first?.highlighted ?? false } catch { self.error=error.localizedDescription } } } }
                Button("Retirer uniquement la note",systemImage:"note.text",role:.destructive) { if let id=existingID,let item=(try? context.fetch(FetchDescriptor<Annotation>()))?.first(where:{$0.id==id}) { item.note="";item.modified=Date();try? context.save();note="" } }
            }
            if let error { Text(error).foregroundStyle(.red) }
        }.navigationTitle("Annoter \(word.verseKey)").toolbar {
            ToolbarItem(placement:.cancellationAction) { Button("Annuler") { dismiss() } }
            ToolbarItem(placement:.confirmationAction) { Button("Enregistrer") {
                do {
                    let all=try context.fetch(FetchDescriptor<Annotation>())
                    let item:Annotation
                    if let existing=all.first(where:{$0.page==page.id && $0.startID==start && $0.endID==end}) { item=existing }
                    else {
                        if let a=page.words.firstIndex(where:{$0.id==start}),let b=page.words.firstIndex(where:{$0.id==end}) { _ = try AnnotationService.remove(words:Set(page.words[min(a,b)...max(a,b)].map(\.id)),page:page,context:context) }
                        item=Annotation(startID:start,endID:end,page:page.id,note:note,category:category,review:review);context.insert(item)
                    }
                    item.note=note;item.category=category;item.review=review;item.opacity=opacity
                    item.highlighted=highlightEnabled && !highlightRemoved
                    if item.highlighted && highlightChanged {item.excludedWordIDs=[]}
                    item.modified=Date()
                    try context.save();dismiss()
                } catch { context.rollback();self.error=error.localizedDescription }
            }.disabled(start.isEmpty || end.isEmpty) }
        }.onAppear {
            if let value=UserDefaults.standard.object(forKey:"highlightOpacity.v1") as? Double { opacity=value }
            let verseWords=page.words.filter {$0.verseKey==word.verseKey};start=verseWords.first?.id ?? word.id;end=verseWords.last?.id ?? word.id
            if let all=try? context.fetch(FetchDescriptor<Annotation>()),let item=all.first(where:{$0.page==page.id && $0.startID==start && $0.endID==end}) { existingID=item.id;note=item.note;category=item.category;opacity=item.opacity;review=item.review;highlightEnabled=item.highlighted }
        }.fullScreenCover(isPresented:$tafsir) { UnifiedTafsirReader(reference:word.verseKey) } }
    }
}

@MainActor struct NotesView:View {
    let reviewOnly:Bool
    let open:(Int)->Void
    var openPosition:((Int,String?)->Void)?=nil
    @Environment(\.modelContext) private var context
    @Query(sort:\Annotation.modified,order:.reverse) private var notes:[Annotation]
    @State private var search=""
    @State private var error:String?
    @State private var highlightUndo:AnnotationUndo?
    private var filtered:[Annotation] { notes.filter { (!reviewOnly || $0.review) && (search.isEmpty || $0.note.localizedStandardContains(search) || $0.startID.contains(search)) } }
    var body:some View {
        List {
            if let undo=highlightUndo { HStack { Text("Surlignage retiré");Spacer();Button("Annuler") { do { try AnnotationService.restore(undo,context:context);highlightUndo=nil } catch { self.error=error.localizedDescription } } } }
            if filtered.isEmpty { ContentUnavailableView(reviewOnly ? "Aucun passage à revoir" : "Aucune note",systemImage:"pencil",description:Text("Un appui long sur un mot ouvre les annotations.")) }
            ForEach(filtered) { item in
                VStack(alignment:.leading,spacing:8) {
                    Button("\(item.startID) → \(item.endID) · page \(item.page)") { if let openPosition { openPosition(item.page,item.startID) } else { open(item.page) } }.font(.headline)
                    Text(item.note.isEmpty ? Palette.categoryNames[item.category] : item.note)
                    Toggle("Corrigé",isOn:Binding(get:{item.corrected},set:{item.corrected=$0;item.modified=Date();save()}))
                    if item.highlighted { Button("Retirer le surlignage",systemImage:"eraser",role:.destructive) { highlightUndo = .init(values:[.init(id:item.id,highlighted:item.highlighted,excluded:item.excludedWordIDs,modified:item.modified)]);item.highlighted=false;item.modified=Date();save() } }
                    if !item.note.isEmpty { Button("Retirer uniquement la note",role:.destructive) { item.note="";item.modified=Date();save() } }
                }.listRowBackground(item.highlighted ? Palette.categories[item.category].opacity(0.08) : Color.clear)
            }.onDelete { indexes in let selected=filtered;for index in indexes { context.delete(selected[index]) };save() }
        }.navigationTitle(reviewOnly ? "À revoir" : "Mes notes").searchable(text:$search)
            .alert("Enregistrement impossible",isPresented:Binding(get:{error != nil},set:{if !$0 { error=nil }})) { Button("Fermer") {} } message:{ Text(error ?? "") }
    }
    private func save() { do { try context.save() } catch { self.error=error.localizedDescription } }
}

@MainActor struct BookmarksView:View {
    let open:(Int)->Void
    var openPosition:((Int,String?)->Void)?=nil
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
                    HStack { Button { if let openPosition { openPosition(mark.page,mark.wordID) } else { open(mark.page) } } label:{ Label(mark.wordID ?? "Page \(mark.page)",systemImage:mark.wordID==nil ? "bookmark.fill" : "bookmark").font(.headline) };Spacer();Menu { Button("Sans collection") { mark.collectionID=nil;save() };ForEach(collections) { collection in Button(collection.name) { mark.collectionID=collection.id;save() } } } label:{ Image(systemName:"folder") } }
                }.onDelete { indexes in let values=filtered;for index in indexes { context.delete(values[index]) };save() }
            }
            NavigationLink("Notes et surlignages") { NotesView(reviewOnly:false,open:open,openPosition:openPosition) }
        }.navigationTitle("Mes signets").searchable(text:$search)
            .alert("Enregistrement impossible",isPresented:Binding(get:{error != nil},set:{if !$0 {error=nil}})) { Button("Fermer") {} } message:{Text(error ?? "")}
        }
    }
    private func save() { do { try context.save() } catch { self.error=error.localizedDescription } }
}
