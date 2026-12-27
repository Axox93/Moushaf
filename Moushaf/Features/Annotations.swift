import SwiftUI
import SwiftData

@MainActor struct ArabicWordLabel:View {
    let word:QuranWord
    var size:CGFloat=32
    var body:some View {
        if let text=word.unicode ?? VerifiedVoiceWords.words[word.id] {Text(text).font(.custom("AmiriQuran-Regular",size:size))}
        else if let font=try? FontStore.shared.font(word.page,size:size) {Text(word.glyph).font(Font(font))}
        else {Text(word.id).font(.caption)}
    }
}
@MainActor struct AnnotationEditor:View {
    let page:QuranPage
    let word:QuranWord
    var focusTouchedWord=false
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var selected:Set<String>=[]
    @State private var note=""
    @State private var category=0
    @State private var color=0
    @State private var opacity=0.3
    @State private var review=false
    @State private var error:String?
    @State private var existingID:UUID?
    @State private var tafsir=false
    @State private var choosing=false
    @State private var loaded=false
    @State private var highlightEnabled=true
    @State private var highlightChanged=false
    @State private var colorChanged=false
    @State private var selectionChanged=false
    @State private var undo:AnnotationUndo?
    private var verseIDs:Set<String> {Set(page.words.filter {$0.verseKey==word.verseKey}.map(\.id))}
    private var selectedWords:[QuranWord] {page.words.filter {selected.contains($0.id)}}
    var body:some View {
        NavigationStack {
            ScrollView {
                VStack(spacing:12) {
                    Text("\(ChapterNames.name(word.chapter)) · \(word.verseKey) · Page \(page.id)").font(.subheadline).foregroundStyle(.secondary)
                    quickActions
                    selectionCard
                    highlightCard
                    HStack {Text("Catégorie").font(.headline);Spacer();Picker("Catégorie",selection:$category) {ForEach(0..<7,id:\.self) {Text(Palette.categoryNames[$0]).tag($0)}}.labelsHidden().pickerStyle(.menu)}.studyCard()
                    VStack(alignment:.leading,spacing:9) {
                        Text("Note personnelle").font(.headline)
                        ZStack(alignment:.topLeading) {if note.isEmpty {Text("Écrire une note…").font(.subheadline).foregroundStyle(.secondary).padding(8)};TextEditor(text:$note).scrollContentBackground(.hidden).frame(minHeight:74).accessibilityLabel("Ma note")}.padding(3).background(Palette.ivory,in:RoundedRectangle(cornerRadius:10))
                        Divider();Toggle("À revoir manuellement",isOn:$review).font(.subheadline.bold())
                    }.studyCard()
                    VStack(spacing:13) {
                        Button(role:.destructive,action:erase) {Label("Retirer le surlignage",systemImage:"eraser").frame(maxWidth:.infinity,alignment:.leading)}
                        Divider()
                        Button(role:.destructive,action:deleteNote) {Label("Supprimer la note",systemImage:"trash").frame(maxWidth:.infinity,alignment:.leading)}
                    }.studyCard()
                    if let undo {HStack {Text("Surlignage retiré").font(.caption);Spacer();Button("Annuler le retrait") {do {try AnnotationService.restore(undo,context:context);self.undo=nil;highlightEnabled=true} catch {self.error=error.localizedDescription}}}.font(.subheadline)}
                    if let error {Text(error).font(.footnote).foregroundStyle(.red)}
                }.padding(16)
            }.scrollDismissesKeyboard(.interactively).background(Palette.ivory).navigationTitle("Annoter").navigationBarTitleDisplayMode(.inline)
                .toolbar {ToolbarItem(placement:.cancellationAction) {Button("Annuler") {dismiss()}};ToolbarItem(placement:.confirmationAction) {Button("Enregistrer",action:save).disabled(selected.isEmpty)}}
                .onAppear(perform:load)
                .fullScreenCover(isPresented:$tafsir) {UnifiedTafsirReader(reference:word.verseKey)}
                .sheet(isPresented:$choosing) {AnnotationWordPicker(words:page.words.filter {$0.verseKey==word.verseKey && !$0.isMarker},reference:word.verseKey,selection:$selected,onDone:{selectionChanged=true})}
        }.tint(Palette.burgundy).presentationDetents([.large]).presentationDragIndicator(.visible)
    }
    private var quickActions:some View {
        HStack(spacing:9) {
            quick("Lire le Tafsir","book") {tafsir=true}
            quick("Écouter","play") {Task {await AudioPlayer.shared.playVerse(chapter:word.chapter,verse:word.verse)}}
            quick("Favoris","bookmark") {do {let values=try context.fetch(FetchDescriptor<Bookmark>());if !values.contains(where:{$0.page==page.id && $0.wordID==word.id}) {context.insert(Bookmark(page:page.id,wordID:word.id));try context.save()}} catch {self.error=error.localizedDescription}}
        }
    }
    private func quick(_ title:String,_ symbol:String,action:@escaping ()->Void)->some View {Button(action:action) {VStack(spacing:8) {Image(systemName:symbol).font(.system(size:24));Text(title).font(.system(size:12,weight:.medium))}.frame(maxWidth:.infinity,minHeight:68).padding(5).background(Palette.burgundy.opacity(0.035),in:RoundedRectangle(cornerRadius:15))}.buttonStyle(.plain)}
    private var selectionCard:some View {
        VStack(alignment:.leading,spacing:10) {
            Text("Sélection").font(.headline)
            HStack(spacing:8) {
                Button {selected=verseIDs;selectionChanged=true} label:{Label("Verset entier",systemImage:selected==verseIDs ? "largecircle.fill.circle" : "circle").font(.subheadline).frame(maxWidth:.infinity).padding(9).background(selected==verseIDs ? Palette.burgundy.opacity(0.06) : .clear,in:RoundedRectangle(cornerRadius:11)).overlay(RoundedRectangle(cornerRadius:11).stroke(selected==verseIDs ? Palette.burgundy : .gray.opacity(0.18)))}
                Button {choosing=true} label:{Label("Mots choisis",systemImage:selected != verseIDs ? "largecircle.fill.circle" : "circle").font(.subheadline).frame(maxWidth:.infinity).padding(9).overlay(RoundedRectangle(cornerRadius:11).stroke(selected != verseIDs ? Palette.burgundy : .gray.opacity(0.18)))}
            }.buttonStyle(.plain)
            HStack {let count=selectedWords.filter {!$0.isMarker}.count;Text(count==1 ? "1 mot sélectionné" : "\(count) mots sélectionnés").font(.caption).foregroundStyle(.secondary).accessibilityIdentifier("annotation-selected-count");Spacer();Button("Modifier") {choosing=true}.font(.caption.bold())}
            if selectedWords.count==1,let picked=selectedWords.first,!picked.isMarker {ArabicWordLabel(word:picked,size:38).frame(maxWidth:.infinity)}
        }.studyCard()
    }
    private var highlightCard:some View {
        VStack(alignment:.leading,spacing:12) {
            HStack {Text("Surlignage").font(.headline);Spacer();Toggle("Surligner la sélection",isOn:Binding(get:{highlightEnabled},set:{highlightEnabled=$0;highlightChanged=true})).labelsHidden()}
            HStack(spacing:0) {ForEach(0..<7,id:\.self) {i in
                Button {color=i;colorChanged=true;highlightEnabled=true;highlightChanged=true} label:{Circle().fill(Palette.categories[i]).frame(width:31,height:31).overlay {if color==i {Image(systemName:"checkmark").font(.subheadline.bold()).foregroundStyle(.black)}}.padding(4).overlay(Circle().stroke(color==i ? Palette.categories[i] : .clear,lineWidth:2))}.buttonStyle(.plain).accessibilityLabel("Couleur \(Palette.categoryNames[i])");if i<6 {Spacer(minLength:0)}
            }}
            HStack {Text("Opacité").font(.subheadline);Slider(value:$opacity,in:0...1).accessibilityLabel("Opacité");Text("\(Int(opacity*100)) %").font(.caption).frame(width:40)}
            Text("Aperçu de la sélection").font(.subheadline).padding(10).frame(maxWidth:.infinity,alignment:.leading).background(Palette.categories[color].opacity(highlightEnabled ? opacity : 0),in:RoundedRectangle(cornerRadius:9))
        }.studyCard()
    }
    private func load() {
        guard !loaded else {return};loaded=true;selected=focusTouchedWord && !word.isMarker ? [word.id] : verseIDs
        opacity=UserDefaults.standard.object(forKey:"highlightOpacity.v1") as? Double ?? 0.3
        do {
            let values=try context.fetch(FetchDescriptor<Annotation>()).filter {$0.page==page.id}.sorted {$0.modified>$1.modified}
            guard let index=page.words.firstIndex(where:{$0.id==word.id}),let item=values.first(where:{value in guard let a=page.words.firstIndex(where:{$0.id==value.startID}),let b=page.words.firstIndex(where:{$0.id==value.endID}) else {return false};return (min(a,b)...max(a,b)).contains(index)}) else {return}
            category=item.category;color=AnnotationStyle.colorIndex(item);opacity=item.opacity;review=item.review;highlightEnabled=item.highlighted && !item.excludedWordIDs.contains(word.id)
            if let a=page.words.firstIndex(where:{$0.id==item.startID}),let b=page.words.firstIndex(where:{$0.id==item.endID}) {
                let ids=Set(page.words[min(a,b)...max(a,b)].map(\.id));let covered=ids.subtracting(item.excludedWordIDs);let scope=covered.isEmpty ? ids : covered
                // A word edit must not shrink a wider note or erase neighboring highlights.
                // Saving creates an override for the selected word; the original note stays intact.
                if scope.isSubset(of:verseIDs) && (!focusTouchedWord || scope==[word.id]) {existingID=item.id;note=item.note;selected=scope}
            }
        } catch {self.error=error.localizedDescription}
    }
    private func erase() {do {undo=try AnnotationService.remove(words:selected,page:page,context:context);highlightEnabled=false;highlightChanged=true} catch {self.error=error.localizedDescription}}
    private func deleteNote() {
        do {if let existingID,let item=try context.fetch(FetchDescriptor<Annotation>()).first(where:{$0.id==existingID}) {item.note="";item.modified=Date();try context.save()};note=""} catch {self.error=error.localizedDescription}
    }
    private func save() {
        guard let first=selectedWords.first,let last=selectedWords.last else {return}
        do {
            let values=try context.fetch(FetchDescriptor<Annotation>())
            let item:Annotation
            if let existing=values.first(where:{$0.id==existingID}) {item=existing}
            else {item=Annotation(startID:first.id,endID:last.id,page:page.id,note:note,category:category,review:review);context.insert(item)}
            if existingID==nil || selectionChanged {item.startID=first.id;item.endID=last.id}
            if highlightEnabled && (existingID==nil || selectionChanged || highlightChanged || colorChanged) {_ = try AnnotationService.remove(words:selected,page:page,context:context,excluding:[item.id],saveChanges:false)}
            if selectionChanged || (highlightChanged && highlightEnabled) {if let a=page.words.firstIndex(where:{$0.id==item.startID}),let b=page.words.firstIndex(where:{$0.id==item.endID}) {item.excludedWordIDs=page.words[min(a,b)...max(a,b)].map(\.id).filter {!selected.contains($0)}}}
            item.note=note;item.category=category;item.opacity=opacity;item.review=review;item.highlighted=highlightEnabled;item.modified=Date()
            try context.save();AnnotationStyle.setColor(color,for:item.id);dismiss()
        } catch {context.rollback();self.error=error.localizedDescription}
    }
}
@MainActor struct AnnotationWordPicker:View {
    let words:[QuranWord]
    let reference:String
    @Binding var selection:Set<String>
    let onDone:()->Void
    @Environment(\.dismiss) private var dismiss
    @State private var draft:Set<String>=[]
    var body:some View {
        NavigationStack {List {
            ForEach(words) {word in
                Button {if draft.contains(word.id) {draft.remove(word.id)} else {draft.insert(word.id)}} label:{HStack {Image(systemName:draft.contains(word.id) ? "checkmark.circle.fill" : "circle");Spacer();ArabicWordLabel(word:word,size:31)}}.foregroundStyle(Palette.burgundy).accessibilityIdentifier("annotation-word-\(word.id)").accessibilityValue(draft.contains(word.id) ? "Sélectionné" : "Non sélectionné")
            }
        }.navigationTitle("Mots du verset \(reference)").navigationBarTitleDisplayMode(.inline).toolbar {ToolbarItem(placement:.cancellationAction) {Button("Annuler") {dismiss()}};ToolbarItem(placement:.confirmationAction) {Button("Terminer") {selection=draft;onDone();dismiss()}.disabled(draft.isEmpty)}}.onAppear {draft=selection.intersection(Set(words.map(\.id)))}}
    }
}

@MainActor struct NotesView:View {
    let reviewOnly:Bool
    let open:(Int)->Void
    var openPosition:((Int,String?)->Void)?=nil
    var errorsOnly=false
    @Environment(\.modelContext) private var context
    @Query(sort:\Annotation.modified,order:.reverse) private var notes:[Annotation]
    @State private var search=""
    @State private var error:String?
    @State private var highlightUndo:AnnotationUndo?
    private func annotationLabel(_ item:Annotation)->String {
        let start=item.startID.split(separator:":").compactMap {Int($0)}
        let end=item.endID.split(separator:":").compactMap {Int($0)}
        guard start.count>=2 else {return item.startID}
        let title="\(ChapterNames.name(start[0])) · Verset \(start[1])"
        guard end.count>=2 else {return title}
        if start[0] != end[0] {return title+" → \(ChapterNames.name(end[0])) · Verset \(end[1])"}
        return start[1]==end[1] ? title : "\(ChapterNames.name(start[0])) · Versets \(start[1]) à \(end[1])"
    }
    private var filtered:[Annotation] { notes.filter { (!reviewOnly || $0.review) && (!errorsOnly || $0.review || $0.category==0) && (search.isEmpty || $0.note.localizedStandardContains(search) || $0.startID.contains(search) || annotationLabel($0).localizedStandardContains(search)) } }
    var body:some View {
        List {
            if let undo=highlightUndo { HStack { Text("Surlignage retiré");Spacer();Button("Annuler") { do { try AnnotationService.restore(undo,context:context);highlightUndo=nil } catch { self.error=error.localizedDescription } } } }
            if filtered.isEmpty { ContentUnavailableView(reviewOnly ? "Aucun passage à revoir" : "Aucune note",systemImage:"pencil",description:Text("Un appui long sur un mot ouvre les annotations.")) }
            ForEach(filtered) { item in
                VStack(alignment:.leading,spacing:8) {
                    Button { if let openPosition { openPosition(item.page,item.startID) } else { open(item.page) } } label:{
                        VStack(alignment:.leading,spacing:4) {
                            Text(annotationLabel(item)).font(.headline).foregroundStyle(Palette.brand)
                            let parts=item.startID.split(separator:":")
                            Text("Page \(item.page)" + (parts.count==3 && item.startID==item.endID ? " · Mot \(parts[2])" : "")).font(.caption).foregroundStyle(.secondary)
                        }
                    }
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
