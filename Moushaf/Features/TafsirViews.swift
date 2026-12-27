import SwiftUI
import AVFoundation

@MainActor struct TafsirLibrary:View {
    var verse:String?=nil
    @State private var books:[OfflineBook]=[]
    @State private var error:String?
    @State private var reading=false
    var body:some View {
        NavigationStack {
            List {
                if let verse { Section { Text("Verset sélectionné : \(verse)").font(.headline);Text("Choisis un ouvrage pour ouvrir directement son commentaire de ce verset.").font(.caption).foregroundStyle(.secondary) } }
                Section("Bibliothèque hors connexion") {
                    ForEach(books) { book in
                        Button { UserDefaults.standard.set(book.id,forKey:"tafsir-preferred-author.v1");reading=true } label: {
                            VStack(alignment:.leading,spacing:7) {
                                Label(book.title,systemImage:"books.vertical").font(.headline).foregroundStyle(Palette.burgundy)
                                Text(book.author).font(.subheadline)
                                Text("\(book.frenchPages) pages françaises · \(book.downloadedPages) / \(book.expectedPages) pages importées").font(.caption).foregroundStyle(.secondary)
                            }.padding(.vertical,8)
                        }
                    }
                    if books.isEmpty { Text(error ?? "Ouverture de la bibliothèque…").foregroundStyle(.secondary) }
                }
                Section("À propos des traductions") { Text("La traduction française d’As-Sa’di est assistée par IA et peut contenir des erreurs. Les textes absents ne sont ni traduits ni complétés par l’application.").font(.callout) }
                Section("Mon édition française") {
                    Button {UserDefaults.standard.set(ImportedTafsirStore.authorID,forKey:"tafsir-preferred-author.v1");reading=true} label:{Label("Ibn Kathir · importer ou lire",systemImage:"square.and.arrow.down")}
                }
            }
            .navigationTitle("Tafsirs")
            .task { do { books=try await OfflineLibrary.shared.books() } catch { self.error=error.localizedDescription } }
            .fullScreenCover(isPresented:$reading) { UnifiedTafsirReader(reference:verse ?? "1:1") }
        }
    }
}

@MainActor struct TafsirPageView:View {
    let book:OfflineBook
    let selectedVerse:String?
    @State private var page:Int
    @State private var pageInput=""
    @State private var content:OfflineTafsirPage?
    @State private var arabic:OfflineVerse?
    @State private var contents:[OfflineContentsEntry]=[]
    @State private var showingContents=false
    @State private var showingSearch=false
    @State private var loading=true
    @State private var error:String?
    @State private var speech=SpeechPlayback.shared.synthesizer
    @State private var favorite=false
    @State private var resolving:Bool
    @State private var missingAnchor=false
    @State private var anchor:OfflineTafsirAnchor?
    @State private var manual=false
    @State private var notes=false
    @AppStorage("tafsirTextSize") private var textSize=19.0
    @ScaledMetric(relativeTo:.body) private var scaledBodySize=19.0
    init(book:OfflineBook,selectedVerse:String?=nil) {
        self.book=book;self.selectedVerse=selectedVerse
        _resolving=State(initialValue:selectedVerse != nil)
        let saved=UserDefaults.standard.integer(forKey:"tafsir-last-page-\(book.id)")
        _page=State(initialValue:max(1,min(book.expectedPages,saved)))
    }
    var body:some View {
        VStack(spacing:0) {
            if loading || resolving { Spacer();ProgressView("Ouverture du commentaire…");Spacer() }
            else if missingAnchor {
                ContentUnavailableView("Commentaire indisponible pour ce passage",systemImage:"text.magnifyingglass",description:Text("Aucune référence vérifiée n’est disponible pour ce passage dans cette édition."))
                Button("Consulter l’ouvrage manuellement") { manual=true;anchor=nil;arabic=nil;missingAnchor=false;Task { await load() } }.padding()
            }
            else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment:.leading,spacing:18) {
                            Color.clear.frame(height:1).id("top")
                            if let arabic {
                                VStack(alignment:.leading,spacing:10) {
                                    Text("Verset \(arabic.verse) · \(FrenchTranslation.edition?.translator ?? "Traduction indisponible")").font(.subheadline.bold()).foregroundStyle(Palette.burgundy)
                                    Text(FrenchTranslation.verse(arabic.id) ?? "Traduction indisponible pour ce passage").font(.system(size:effectiveTextSize)).lineSpacing(5)
                                }.padding(16).frame(maxWidth:.infinity,alignment:.leading).background(Palette.ivory,in:RoundedRectangle(cornerRadius:18))
                                if let anchor { Text(anchor.firstVerse==anchor.lastVerse ? "Tafsir · Verset \(anchor.firstVerse)" : "Tafsir · Versets \(anchor.firstVerse) à \(anchor.lastVerse)").font(.title3.bold()) }
                                if anchor?.fromContents == true { Text("Ouverture de la section commune indiquée par la table des matières.").font(.caption).foregroundStyle(.secondary) }
                                Divider()
                            }
                            HStack { Text(book.author).font(.subheadline.bold());Spacer();Text(sourcePageLabel).font(.caption).foregroundStyle(.secondary) }
                            if let error { Text(error).foregroundStyle(.red) }
                            else if let content,!content.text.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty {
                                if content.containsMissingPages { Label("Commentaire indisponible pour une page de cette section.",systemImage:"info.circle").font(.caption).foregroundStyle(.secondary) }
                                ForEach(Array(content.text.components(separatedBy:"\n\n").enumerated()),id:\.offset) { index,paragraph in
                                    Text(markdown(paragraph)).font(.system(size:effectiveTextSize)).lineSpacing(6).textSelection(.enabled).frame(maxWidth:.infinity,alignment:.leading).id("paragraph-\(index)")
                                }
                                if !content.footnote.isEmpty { Divider();Text("Notes de l’édition").font(.headline);Text(markdown(content.footnote)).font(.system(size:max(15,effectiveTextSize-2))).textSelection(.enabled) }
                            } else {
                                ContentUnavailableView("Français indisponible pour cette page",systemImage:"text.book.closed",description:Text("Cette page n’a pas de texte français publié dans la source importée. Aucun contenu arabe ou texte généré ne le remplace."))
                            }
                            Divider()
                            Text("Commentaire français traduit avec assistance IA, susceptible d’erreurs. Auteur : \(book.author). Texte de l’édition conservé.").font(.caption).foregroundStyle(.secondary)
                        }.padding(22)
                    }.onAppear { DispatchQueue.main.asyncAfter(deadline:.now()+0.1) { proxy.scrollTo(scrollTarget,anchor:.top) } }
                    .onChange(of:page) { _,_ in proxy.scrollTo("top",anchor:.top) }
                }
            }
            if selectedVerse==nil || manual { Divider()
            HStack {
                Button { page-=1 } label:{ Image(systemName:"chevron.left").frame(width:44,height:44) }.disabled(page<=1).accessibilityLabel("Page précédente")
                TextField("Page",text:$pageInput).keyboardType(.numberPad).multilineTextAlignment(.center).frame(width:70)
                Button("Aller") { if let number=Int(pageInput),(1...book.expectedPages).contains(number) { page=number } }
                Text("/ \(book.expectedPages)").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                Spacer()
                Button { page+=1 } label:{ Image(systemName:"chevron.right").frame(width:44,height:44) }.disabled(page>=book.expectedPages).accessibilityLabel("Page suivante")
            }.padding(.horizontal,12) }
        }
        .navigationTitle(book.title).navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement:.topBarTrailing) {
                Menu {
                    Button("Table des matières",systemImage:"list.bullet") { showingContents=true }
                    Button("Rechercher dans le texte",systemImage:"magnifyingglass") { showingSearch=true }
                    Button(favorite ? "Retirer le favori" : "Ajouter aux favoris",systemImage:favorite ? "bookmark.fill" : "bookmark") { toggleFavorite() }
                    Button("Agrandir") { textSize=min(32,textSize+1) }
                    Button("Réduire") { textSize=max(15,textSize-1) }
                    Button("Lire la page à voix haute",systemImage:"speaker.wave.2") { speak() }.disabled(content?.text.isEmpty != false)
                    Button("Arrêter la lecture",systemImage:"stop") { speech.stopSpeaking(at:.immediate) }
                    if let selectedVerse { Button("Ajouter ou modifier une note",systemImage:"note.text") { notes=true } }
                } label:{ Image(systemName:"ellipsis.circle") }
            }
        }
        .task(id:page) { guard !resolving,!missingAnchor else { return };await load() }
        .task {
            do {
                if let selectedVerse {
                    let parts=selectedVerse.split(separator:":").compactMap { Int($0) }
                    if parts.count==2 {
                        anchor=try await OfflineLibrary.shared.tafsirAnchor(book:book.id,chapter:parts[0],verse:parts[1])
                        arabic=try await OfflineLibrary.shared.verse(chapter:parts[0],verse:parts[1])
                        if let anchor { page=anchor.page } else { missingAnchor=true;loading=false }
                    } else { missingAnchor=true;loading=false }
                    resolving=false
                    if !missingAnchor { await load() }
                }
                contents=try await OfflineLibrary.shared.contents(book:book.id)
            } catch { self.error=error.localizedDescription;resolving=false;loading=false;missingAnchor=selectedVerse != nil }
        }
        .onDisappear { speech.stopSpeaking(at:.immediate) }
        .sheet(isPresented:$showingContents) { TafsirContentsView(book:book,entries:contents,select:{ page=$0;showingContents=false }) }
        .sheet(isPresented:$showingSearch) { TafsirSearchView(book:book,select:{ page=$0;showingSearch=false }) }
        .sheet(isPresented:$notes) { if let selectedVerse { TafsirNoteEditor(reference:selectedVerse) } }
    }
    private var sourcePageLabel:String {
        guard let content else { return "Page \(page)" }
        if let end=content.sourceEndPage { return end==page ? "Page numérique \(page)" : "Pages numériques \(page)–\(end)" }
        let label=content.printedPage.isEmpty ? "Page numérique \(page)" : "Page de l’édition \(content.printedPage)"
        return content.tome.isEmpty ? label : "Tome \(content.tome) · \(label)"
    }
    private var effectiveTextSize:Double { scaledBodySize*textSize/19 }
    private var scrollTarget:String {
        if selectedVerse != nil { return "top" }
        guard let anchor,anchor.page==page,!anchor.needle.isEmpty,let content else { return "top" }
        let paragraphs=content.text.components(separatedBy:"\n\n")
        guard let index=paragraphs.firstIndex(where:{$0.localizedStandardContains(anchor.needle)}) else { return "top" }
        return "paragraph-\(index)"
    }
    private func markdown(_ text:String)->AttributedString {
        (try? AttributedString(markdown:text,options:.init(interpretedSyntax:.inlineOnlyPreservingWhitespace))) ?? AttributedString(text)
    }
    private func load() async {
        let requestedPage=page
        loading=true;error=nil;speech.stopSpeaking(at:.immediate)
        do {
            let result:OfflineTafsirPage?
            if let anchor,anchor.page==requestedPage { result=try await OfflineLibrary.shared.tafsirSection(book:book.id,anchor:anchor) }
            else { result=try await OfflineLibrary.shared.tafsirPage(book:book.id,page:requestedPage) }
            guard !Task.isCancelled,page==requestedPage else { return }
            content=result
            pageInput=String(page)
            UserDefaults.standard.set(page,forKey:"tafsir-last-page-\(book.id)")
            favorite=(UserDefaults.standard.array(forKey:"tafsir-favorites-\(book.id)") as? [Int] ?? []).contains(page)
        } catch { guard !Task.isCancelled,page==requestedPage else { return };self.error=error.localizedDescription;content=nil }
        loading=false
    }
    private func toggleFavorite() {
        let key="tafsir-favorites-\(book.id)"
        var saved=UserDefaults.standard.array(forKey:key) as? [Int] ?? []
        if saved.contains(page) { saved.removeAll {$0==page} } else { saved.append(page) }
        UserDefaults.standard.set(saved.sorted(),forKey:key);favorite=saved.contains(page)
    }
    private func speak() {
        guard let text=content?.text,let voice=AVSpeechSynthesisVoice(language:"fr-FR") else { error="La voix française iOS n’est pas disponible.";return }
        Task {
            await AudioSessionCoordinator.shared.stopForPlayback();AudioPlayer.shared.pause()
            speech.stopSpeaking(at:.immediate)
            let utterance=AVSpeechUtterance(string:String(markdown(text).characters));utterance.voice=voice;speech.speak(utterance)
        }
    }
}

@MainActor struct TafsirContentsView:View {
    let book:OfflineBook
    let entries:[OfflineContentsEntry]
    let select:(Int)->Void
    @Environment(\.dismiss) private var dismiss
    @State private var search=""
    private var favorites:[Int] { UserDefaults.standard.array(forKey:"tafsir-favorites-\(book.id)") as? [Int] ?? [] }
    private var filtered:[OfflineContentsEntry] { search.isEmpty ? entries : entries.filter {$0.title.localizedStandardContains(search)} }
    var body:some View {
        NavigationStack {
            List {
                if search.isEmpty && !favorites.isEmpty {
                    Section("Mes pages favorites") { ForEach(favorites,id:\.self) { page in Button("Page numérique \(page)") { select(page) } } }
                }
                Section("Titres de l’ouvrage") {
                    ForEach(filtered) { entry in
                        Button { select(entry.page) } label: {
                            VStack(alignment:.leading,spacing:5) { Text(entry.title).font(entry.depth==0 ? .headline : .body);Text("Page numérique \(entry.page)").font(.caption).foregroundStyle(.secondary) }.padding(.leading,CGFloat(min(entry.depth,3))*8)
                        }
                    }
                }
            }
            .navigationTitle("Table des matières")
            .searchable(text:$search,prompt:"Rechercher un titre")
            .toolbar { Button("Fermer") { dismiss() } }
        }
    }
}

@MainActor struct TafsirSearchView:View {
    let book:OfflineBook
    let select:(Int)->Void
    @Environment(\.dismiss) private var dismiss
    @State private var query=""
    @State private var results:[TafsirSearchHit]=[]
    @State private var loading=false
    @State private var error:String?
    var body:some View {
        NavigationStack {
            List {
                if loading { ProgressView("Recherche hors connexion…") }
                if let error { Text(error).foregroundStyle(.red) }
                if !loading && results.isEmpty { Text(query.count<2 ? "Saisissez au moins deux caractères pour chercher dans les commentaires français importés." : "Aucun passage trouvé.").foregroundStyle(.secondary) }
                ForEach(results) { hit in
                    Button { select(hit.page) } label:{ VStack(alignment:.leading,spacing:8) { Text("Page numérique \(hit.page)").font(.headline);Text("… \(hit.snippet) …").font(.subheadline).foregroundStyle(.secondary) } }
                }
            }
            .navigationTitle("Rechercher")
            .searchable(text:$query,prompt:"Texte de cet ouvrage")
            .toolbar { Button("Fermer") { dismiss() } }
            .task(id:query) {
                guard query.trimmingCharacters(in:.whitespacesAndNewlines).count>=2 else { results=[];loading=false;return }
                loading=true;error=nil
                do {
                    try await Task.sleep(for:.milliseconds(300))
                    let found=try await OfflineLibrary.shared.searchTafsir(book:book.id,query:query)
                    guard !Task.isCancelled else { return };results=found
                } catch is CancellationError { return }
                catch { guard !Task.isCancelled else { return };self.error=error.localizedDescription }
                loading=false
            }
        }
    }
}
