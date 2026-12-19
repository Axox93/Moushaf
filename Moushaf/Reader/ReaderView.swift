import SwiftUI
import SwiftData

@MainActor struct ReaderView:View {
    let initialPage:Int
    let initialReference:String?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @Query private var annotations:[Annotation]
    @Query private var bookmarks:[Bookmark]
    @State private var model=ReaderModel()
    @State private var number=520
    @State private var menus=true
    @State private var annotate=false
    @State private var showTafsir=false
    @State private var error:String?
    @State private var lastInteraction=Date()
    @State private var lastTick=Date()
    @State private var session=UUID()
    @State private var opened=false
    @State private var pagePicker=false
    @State private var pageInput=""
    @State private var focusID:String?
    @AppStorage("lastPage") private var lastPage=520
    @AppStorage("lastWord") private var lastWord=""
    @AppStorage("hasRead") private var hasRead=false
    @AppStorage("renderMode") private var renderMode=RenderMode.vector.rawValue
    @AppStorage("tajweed") private var tajweed=true
    @AppStorage("showAnnotations") private var showAnnotations=true
    @AppStorage("readingTheme") private var theme="Blanc"
    private let ticker=Timer.publish(every:15,on:.main,in:.common).autoconnect()
    init(initialPage:Int,initialReference:String?=nil) { self.initialPage=initialPage;self.initialReference=initialReference;_number=State(initialValue:initialPage) }
    var body:some View {
        VStack(spacing:0) {
            if menus {
                HStack {
                    Button { dismiss() } label: { Image(systemName:"chevron.down").frame(width:44,height:44) }.accessibilityLabel("Fermer la lecture")
                    Spacer()
                    VStack(spacing:4) { Text(model.title).font(.headline);Text("Page \(number) · \(model.divisionLabel)").font(.caption).foregroundStyle(.secondary) }
                    Spacer()
                    Button(action:toggleBookmark) { Image(systemName:bookmarks.contains { $0.page==number && $0.wordID==nil } ? "bookmark.fill" : "bookmark").frame(width:44,height:44) }.accessibilityLabel("Marque-page de cette page")
                }.padding(.horizontal,12)
            }
            if model.loading { Spacer();ProgressView("Chargement du Moushaf…");Spacer() }
            else if let page=model.page,let vectors=model.vectors {
                ZoomableMushaf(page:page,vectors:vectors,bismillah:model.bismillah,bismillahVectors:model.bismillahVectors,headings:Dictionary(uniqueKeysWithValues:(model.navigation?.chapters ?? []).map { ($0.id,$0.arabicName) }),selectedID:model.selected?.id ?? focusID,annotations:wordHighlights(page),monochrome:!tajweed,mode:RenderMode(rawValue:renderMode) ?? .vector,onWord:select,onBlank:{ focusID=nil;menus.toggle();lastInteraction=Date() },onPage:navigate)
                    .background(pageBackground)
                    .simultaneousGesture(DragGesture(minimumDistance:50).onEnded { value in
                        // Swipes are enabled only by the explicit buttons when zoomed: UIScrollView owns panning.
                        if abs(value.translation.width)>abs(value.translation.height)*2 { lastInteraction=Date() }
                    })
            } else {
                ContentUnavailableView("Page indisponible",systemImage:"book.closed",description:Text(model.error ?? "Importez le corpus."))
            }
            if let selected=model.selected,!annotate {
                VStack(alignment:.leading,spacing:10) {
                    Divider()
                    HStack {
                        Text(selected.french ?? "Verset \(selected.verseKey)").font(.body)
                        Spacer()
                        Button { model.selected=nil } label:{ Image(systemName:"xmark").frame(width:44,height:44) }.accessibilityLabel("Fermer la traduction")
                    }
                    if selected.french != nil { Text("Sens du mot sélectionné · mode mot à mot").font(.caption).foregroundStyle(.secondary) }
                    HStack {
                        Button { model.selectAdjacentVerse(-1) } label:{ Image(systemName:"chevron.left").frame(width:44,height:44) }.accessibilityLabel("Verset précédent")
                        Spacer();Text(selected.verseKey).monospacedDigit();Spacer()
                        Button { model.selectAdjacentVerse(1) } label:{ Image(systemName:"chevron.right").frame(width:44,height:44) }.accessibilityLabel("Verset suivant")
                        Button { showTafsir=true } label:{ Label("Tafsir",systemImage:"book") }
                        Menu {
                            Button("Annoter",systemImage:"pencil") { annotate=true }
                            Button("Signet de verset",systemImage:"bookmark") { context.insert(Bookmark(page:number,wordID:selected.id));save() }
                            if let text=selected.unicode { Button("Copier le mot arabe",systemImage:"doc.on.doc") { UIPasteboard.general.string=text } }
                            Button("Écouter le verset",systemImage:"play") { play(selected) }
                        } label:{ Image(systemName:"ellipsis.circle").frame(width:44,height:44) }
                    }
                }.padding(.horizontal,18).background(.background)
            }
            if menus {
                HStack {
                    Button { navigate(1) } label:{ Image(systemName:"chevron.left").frame(width:44,height:44) }.accessibilityLabel("Page suivante") .disabled(number>=604)
                    Button { pageInput=String(number);pagePicker=true } label:{ Text("\(number) / 604").monospacedDigit() }.accessibilityLabel("Choisir une page")
                    Spacer()
                    Button("Valider la page",systemImage:"checkmark.circle") { record(validated:true) }
                    Button { navigate(-1) } label:{ Image(systemName:"chevron.right").frame(width:44,height:44) }.accessibilityLabel("Page précédente").disabled(number<=1)
                }.font(.subheadline).padding(.horizontal,12)
                if AudioPlayer.shared.current != nil { MiniPlayer() }
            }
        }
        .background(pageBackground)
        .preferredColorScheme(.light)
        .task(id:number) { await load() }
        .onReceive(ticker) { now in
            defer { lastTick=now }
            guard scenePhase == .active,model.page != nil,now.timeIntervalSince(lastInteraction)<60 else { return }
            do { let day=try today();day.activeSeconds+=min(15,max(0,now.timeIntervalSince(lastTick)));try context.save() } catch { self.error=error.localizedDescription }
        }
        .onChange(of:scenePhase) { _,_ in lastTick=Date() }
        .sheet(isPresented:$annotate) { if let selected=model.selected,let page=model.page { AnnotationEditor(page:page,word:selected) } }
        .sheet(isPresented:$showTafsir) { TafsirLibrary(verse:model.selected?.verseKey) }
        .sheet(isPresented:$pagePicker) {
            NavigationStack { Form { TextField("Page de 1 à 604",text:$pageInput).keyboardType(.numberPad);Button("Ouvrir cette page") { if let value=Int(pageInput),(1...604).contains(value) { number=value;pagePicker=false } } }.navigationTitle("Aller à une page").navigationBarTitleDisplayMode(.inline).toolbar { Button("Fermer") { pagePicker=false } } }.presentationDetents([.height(240)])
        }
        .alert("Enregistrement impossible",isPresented:Binding(get:{error != nil},set:{if !$0 { error=nil }})) { Button("Fermer",role:.cancel) {} } message:{ Text(error ?? "") }
    }
    private var pageBackground:Color {
        switch theme {
        case "Blanc": .white
        case "Papier": Color(red:0.97,green:0.94,blue:0.85)
        case "Sépia": Color(red:0.95,green:0.88,blue:0.76)
        case "Crème": Color(red:1,green:0.98,blue:0.93)
        default: .white
        }
    }
    private func wordHighlights(_ page:QuranPage)->[String:WordHighlight] {
        guard showAnnotations else { return [:] }
        var result:[String:WordHighlight]=[:]
        for annotation in annotations where annotation.page==page.id {
            let words=page.words
            if let start=words.firstIndex(where:{$0.id==annotation.startID}),let end=words.firstIndex(where:{$0.id==annotation.endID}) {
                for word in words[min(start,end)...max(start,end)] { result[word.id]=WordHighlight(category:annotation.category,opacity:annotation.opacity) }
            }
        }
        return result
    }
    private func navigate(_ step:Int) { let target=number+step;if (1...604).contains(target) { number=target } }
    private func load() async {
        let resume=lastWord
        await model.load(number)
        guard model.page?.id == number else { return }
        focusID=nil
        if !opened {
            if let initialReference { focusID=model.page?.words.first { $0.verseKey==initialReference }?.id }
            else { focusID=model.page?.words.first { $0.id==resume }?.id }
            opened=true
        }
        lastPage=number;hasRead=true;lastInteraction=Date();record(validated:false)
        rememberPosition()
    }
    private func select(_ word:QuranWord,_ long:Bool) { focusID=nil;model.selected=word;lastWord=word.id;lastInteraction=Date();rememberPosition();if long { annotate=true } }
    private func rememberPosition() {
        guard let word=model.selected ?? model.page?.words.first(where:{$0.id==focusID}) ?? model.page?.words.first else { return }
        lastWord=word.id
        ReadingHistoryStore.shared.record(chapter:word.chapter,verse:word.verse,page:number,session:session)
    }
    private func toggleBookmark() {
        if let mark=bookmarks.first(where:{$0.page==number && $0.wordID==nil}) { context.delete(mark) }
        else { context.insert(Bookmark(page:number)) };save()
    }
    private func today() throws -> ReadingDay {
        let days=try context.fetch(FetchDescriptor<ReadingDay>())
        if let day=days.first(where:{Calendar.current.isDateInToday($0.date)}) { return day }
        let day=ReadingDay(date:Calendar.current.startOfDay(for:Date()));context.insert(day);return day
    }
    private func record(validated:Bool) {
        guard model.page?.id == number else { return }
        do { let day=try today();if !day.consulted.contains(number) { day.consulted.append(number) };if validated && !day.validated.contains(number) { day.validated.append(number) };try context.save() } catch { self.error=error.localizedDescription }
    }
    private func save() { do { try context.save() } catch { self.error=error.localizedDescription } }
    private func play(_ word:QuranWord) {
        let audio=AudioPlayer.shared
        if let track=audio.tracks.first(where:{$0.chapter==word.chapter && $0.verse==word.verse}) { audio.load(track);audio.play() }
        else { error="Aucun enregistrement autorisé importé pour ce verset." }
    }
}
