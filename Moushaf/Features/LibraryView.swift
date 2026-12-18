import SwiftUI

@MainActor struct LibraryView:View {
    let open:(Int)->Void
    @State private var pages:[QuranPage]=[]
    @State private var search=""
    @State private var target="520"
    @State private var results:[QuranWord]=[]
    @State private var error:String?
    @State private var mode=0
    var body:some View {
        NavigationStack {
            List {
                Section {
                    Picker("Accès",selection:$mode) { Text("Sourates").tag(0);Text("Pages").tag(1) }.pickerStyle(.segmented)
                    HStack { TextField("Page de 1 à 604",text:$target).keyboardType(.numberPad);Button("Ouvrir") { if let page=Int(target),(1...604).contains(page) { open(page) } } }
                }
                if !search.isEmpty {
                    Section("Résultats du corpus importé") {
                        if results.isEmpty { Text("Aucun résultat. Recherche arabe et française disponible après import des textes autorisés ; les références 50:36 sont déjà recherchables.").foregroundStyle(.secondary) }
                        ForEach(results) { word in Button { open(word.page) } label:{ VStack(alignment:.leading) { Text(word.id);Text(word.unicode ?? word.french ?? "Page \(word.page)").font(.caption) } } }
                    }
                } else if mode == 1 {
                    Section("Pages disponibles hors connexion") { ForEach(pages) { page in Button { open(page.id) } label:{ HStack { Text("Page \(page.id)");Spacer();Text(page.title).foregroundStyle(.secondary) } } } }
                } else {
                    Section("Sourates présentes dans les pages importées") {
                        ForEach(chapters,id:\.self) { chapter in Button { if let page=pages.first(where:{$0.words.contains {$0.chapter==chapter}}) { open(page.id) } } label:{ HStack { Text("\(chapter)").frame(width:40,height:40).overlay { Circle().stroke(Palette.gold) };Text(ChapterNames.name(chapter)).font(.headline);Spacer();Image(systemName:"chevron.right") } } }
                    }
                }
                Section { Text("Corpus initial : 5 pages de contrôle. Les 604 pages nécessitent l’import QUL décrit dans le README. Les Juz et Hizb attendent leurs métadonnées vérifiées.").font(.caption).foregroundStyle(.secondary) }
                if let error { Text(error).foregroundStyle(.red) }
            }.scrollContentBackground(.hidden).background(Palette.ivory).navigationTitle("Le Coran")
                .searchable(text:$search,prompt:"Référence, arabe ou français")
                .task { do { let ids=try await CorpusRepository.shared.availablePages();var loaded:[QuranPage]=[];for id in ids { loaded.append(try await CorpusRepository.shared.page(id)) };pages=loaded } catch { self.error=error.localizedDescription } }
                .task(id:search) { do { try await Task.sleep(for:.milliseconds(200));results=try await CorpusRepository.shared.search(search) } catch is CancellationError {} catch { self.error=error.localizedDescription } }
        }
    }
    private var chapters:[Int] { Array(Set(pages.flatMap(\.words).map(\.chapter))).sorted() }
}
