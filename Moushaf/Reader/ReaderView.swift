import SwiftUI
import SwiftData

@MainActor struct ReaderView:View {
    var startReciting=false
    let initialPage:Int
    let initialReference:String?
    @State private var studySession:StudySessionDestination?
    @AppStorage("readerStudyBadge") private var showBadge=true
    @State private var through:String?
    @State private var hiddenVerses=Set<String>()
    @State private var panel:ReaderPanel?
    @State private var bookmarkRequest:BookmarkTarget?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @Query private var annotations:[Annotation]
    @Query private var bookmarks:[Bookmark]
    @State private var model=ReaderModel()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var immersive=false
    @State private var translationOpen=false
    @State private var learning=LearningProgramStore.shared
    @State private var voice=RecitationController()
    @State private var browsing=false
    @State private var annotationWordFocused=false
    #if DEBUG
    @State private var testVoiceStep=0
    #endif
    @State private var trackingID:String?
    @State private var pendingReference:String?
    @State private var highlightUndo:AnnotationUndo?
    @State private var errorCategory=false
    @AppStorage("voiceTracking.v1") private var voiceTracking=true
    @AppStorage("voiceAutoPage.v1") private var autoPage=true
    @AppStorage("voiceGuidedReader.v1") private var guidedReader=true
    @State private var number=520

    @State private var textMasked=false
    @State private var maskOptions=false
    @State private var maskMode=ReaderMaskMode.all
    @State private var percent=50.0
    @State private var letterID:String?
    @State private var hints=Set<String>()
    @State private var revealed:Set<String>=[]
    @State private var validation:ManualValidationKind?
    @State private var pageEvidence=ReaderStudyStatus()
    @State private var readingTab=0
    @State private var sessionStarted=Date()
    @State private var annotate=false
    @State private var tafsirDestination:TafsirDestination?
    @State private var error:String?
    @State private var lastInteraction=Date()
    @State private var lastTick=Date()
    @State private var session=UUID()
    @State private var readingSession=UUID()
    @State private var opened=false
    @State private var pagePicker=false
    @State private var sectionName=""
    @State private var showSection=false
    @AppStorage("bookCurl") private var curl=false
    @State private var readerMenu=false
    @State private var validationChoices=false
    @State private var validationPreparing=false
    @State private var workSeconds:Double=0
    @State private var validationSeconds:Double=0
    @State private var studySeconds:Double=0
    @State private var studyTakes:Set<String>=[]
    @State private var advancingStudy=false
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
    var recoveryCompletion:(()->Void)?=nil
    @State private var validateRecovery=false
    init(initialPage:Int,initialReference:String?=nil,studySession:StudySessionDestination?=nil,startReciting:Bool=false,recoveryCompletion:(()->Void)?=nil) { self.recoveryCompletion=recoveryCompletion;self.startReciting=startReciting;self.initialPage=initialPage;self.initialReference=initialReference;_studySession=State(initialValue:studySession);_number=State(initialValue:initialPage) }

    @State private var topSpace:CGFloat=0
    @State private var bottomSpace:CGFloat=0
    @State private var normalSize=CGSize.zero
    var body:some View {
        GeometryReader { proxy in
            readerContent.frame(width:proxy.size.width,height:immersive && normalSize.width==proxy.size.width ? normalSize.height : proxy.size.height)
                .frame(maxHeight:.infinity,alignment:.bottom)
                .onChange(of:proxy.size,initial:true) {_,size in if !immersive {normalSize=size}}
        }.background(pageBackground.ignoresSafeArea()).statusBarHidden(immersive)
    }
    private var visibleFaults:Set<String> {
        let ids=voice.alerts.filter{$0.rule != "skipped_passage"}.map{$0.location.wordID}
        return voice.sessionFaultWords.union(ids.filter{VerifiedVoiceWords.words[$0] != nil})
    }
    private var readerLayout:some View {
        VStack(spacing:0) {
            if immersive { Color.clear.frame(height:topSpace) } else {
            VStack(spacing:0) {
                HStack {
                    Button {readerMenu.toggle()} label:{Image(systemName:"line.3.horizontal").frame(width:44,height:44).contentShape(Rectangle())}.buttonStyle(.plain).accessibilityLabel("Menu de lecture")
                        .popover(isPresented:$readerMenu,attachmentAnchor:.rect(.bounds),arrowEdge:.top) {
                            ReaderMenuPanel(page:number,browse:{menuAction {browsing=true}},choose:{menuAction {pageInput=String(number);pagePicker=true}},more:{name in menuAction {sectionName=name;showSection=true}},home:{menuAction {rememberPosition();dismiss();NotificationCenter.default.post(name:Notification.Name("TilawaReturnHome"),object:nil)}},closeSession:studySession==nil ? nil : {menuAction {rememberPosition();dismiss()}})
                                .presentationCompactAdaptation(.popover)
                        }
                    Spacer()
                    Button { browsing=true } label:{ VStack(spacing:3) { HStack(spacing:5) { Text(model.title).font(.system(size:23,weight:.bold,design:.serif));Image(systemName:"chevron.down").font(.caption) };Text("Page \(number) · \(model.divisionLabel)").font(.caption).foregroundStyle(.secondary)
                        if showBadge && (pageEvidence.recovery != nil || studySession?.words.contains(where:{$0.page==number})==true || pageEvidence.nextLearning != nil || pageEvidence.nextReview != nil || pageEvidence.due || pageEvidence.learned || pageEvidence.reviewedToday) {
                            Text(pageStudyLabel).font(.system(size:10,weight:.medium)).foregroundStyle(pageStudyColor).lineLimit(1).minimumScaleFactor(0.85).padding(.horizontal,8).padding(.vertical,2).background(pageStudyColor.opacity(0.11),in:Capsule()).accessibilityLabel(Text(verbatim:pageStudyLabel)).accessibilityIdentifier("page-study-status")
                        }
                    } }.foregroundStyle(.primary)
                    Spacer()
                    Button(action:toggleBookmark) { Image(systemName:bookmarks.contains { $0.page==number && $0.wordID==nil } ? "bookmark.fill" : "bookmark").frame(width:44,height:44) }.accessibilityLabel("Marque-page de cette page")
                }.padding(.horizontal,12).background(pageBackground).zIndex(1)
            }.onGeometryChange(for:CGFloat.self) { $0.size.height } action: { topSpace=$0 }.transition(.opacity)
            }
            #if DEBUG
            if CommandLine.arguments.contains("--uitest-voice-pagination") {
                HStack {
                    Button("Mot vocal suivant") {
                        let verses=[7,31,52];guard verses.indices.contains(testVoiceStep) else {return}
                        let verse=verses[testVoiceStep];testVoiceStep+=1
                        voice.consume(.position(.init(chapter:51,verse:verse,word:1),stable:true))
                        voice.consume(.position(.init(chapter:51,verse:verse,word:2),stable:true))
                    }.accessibilityIdentifier("debug-voice-next-position")
                    Button(voiceTracking ? "Masquer le suivi" : "Afficher le suivi") {voiceTracking.toggle()}.accessibilityIdentifier("debug-voice-highlights").accessibilityValue(voiceTracking ? "1" : "0")
                }.font(.caption).buttonStyle(.bordered).padding(.horizontal).padding(.vertical,4).fixedSize(horizontal:false,vertical:true).zIndex(2)
            }
            #endif
            if model.loading && model.page == nil { Spacer();ProgressView("Chargement du Moushaf…");Spacer() }
            else if let page=model.page,let vectors=model.vectors {
                MushafBookView(page:page,requestedPage:number,pages:model.bookPages,bismillah:model.bismillah,bismillahVectors:model.bismillahVectors,headings:Dictionary(uniqueKeysWithValues:(model.navigation?.chapters ?? []).map { ($0.id,$0.arabicName) }),selectedID:model.selected?.id ?? focusID,trackingID:AudioPlayer.shared.wordID ?? trackingID,maskedIDs:maskedWords(page),letterID:letterID,errorWordIDs:visibleFaults,annotations:wordHighlights(page),monochrome:!tajweed,dark:isDark,sepia:isSepia,mode:(isDark || isSepia) ? .vector : RenderMode(rawValue:renderMode) ?? .vector,onWord:select,onBlank:{ focusID=nil;lastInteraction=Date() },onPage:navigate,onPageTap:toggleImmersion,highlightsForPage:wordHighlights,maskForPage:maskedWords,paper:pageBackground,allowsPaging:!model.loading).id(curl).blur(radius:readerMenu ? 5 : 0)
                    .background(pageBackground)
            } else {
                ContentUnavailableView("Page indisponible",systemImage:"book.closed",description:Text(model.error ?? "Importez le corpus."))
            }
            if immersive { Text("Page \(number)").font(.caption2.monospacedDigit()).foregroundStyle(.secondary).frame(height:bottomSpace,alignment:.center).accessibilityIdentifier("immersive-page") } else {
            VStack(spacing:0) {
            if translationOpen,let selected=model.selected,!annotate {
                VStack(spacing:4) {
                    Divider()
                    ReaderStudyPanel(word:selected,tab:$readingTab,choose:{w in
                        if w.page==number {model.selected=w} else {jump(w.page,w.id)}
                    },expand:{tafsirDestination = .init(reference:selected.verseKey)})
                    HStack {
                        Button {model.recitationAnchor=model.selected ?? model.recitationAnchor;translationOpen=false;model.selected=nil;focusID=nil} label:{Image(systemName:"xmark").frame(width:44,height:44)}.accessibilityLabel("Fermer la traduction")
                        Spacer()
                        Button {adjacentTranslation(-1)} label:{Image(systemName:"chevron.left").frame(width:44,height:44).background(Palette.ivory,in:RoundedRectangle(cornerRadius:12))}.accessibilityLabel("Verset précédent")
                        Text(selected.verseKey).font(.subheadline.bold()).monospacedDigit().frame(minWidth:55)
                        Button {adjacentTranslation(1)} label:{Image(systemName:"chevron.right").frame(width:44,height:44).background(Palette.ivory,in:RoundedRectangle(cornerRadius:12))}.accessibilityLabel("Verset suivant")
                        Spacer()
                        Button {play(selected)} label:{Image(systemName:"play.fill").frame(width:44,height:44)}.accessibilityLabel("Écouter le verset")
                        Menu {
                            Button("Annoter",systemImage:"pencil") {annotate=true}
                            Button("Signet de verset",systemImage:"bookmark") {bookmarkRequest=BookmarkTarget(page:number,word:selected.id)}
                            if !selected.isMarker,VerifiedVoiceWords.words[selected.id] != nil {Button("Ajouter au carnet de vocabulaire",systemImage:"character.book.closed") {VocabularyStore.shared.add(selected)}}
                            Button("Écouter le verset",systemImage:"play") {play(selected)}
                            Menu("Répéter le verset",systemImage:"repeat") {
                                ForEach(1...20,id:\.self) {count in Button("\(count) fois") {AudioPlayer.shared.repeatCount=count;AudioPlayer.shared.loop=false;play(selected)}}
                                Button("En boucle") {AudioPlayer.shared.loop=true;play(selected)}
                            }
                            if let text=selected.unicode ?? VerifiedVoiceWords.words[selected.id] {Button("Copier le mot arabe",systemImage:"doc.on.doc") {UIPasteboard.general.string=text}}
                            Button("Copier le verset arabe",systemImage:"doc.on.doc") {Task {if let verse=try? await OfflineLibrary.shared.verse(chapter:selected.chapter,verse:selected.verse) {UIPasteboard.general.string=verse.text}}}
                            Button("Erreur personnelle",systemImage:"flag") {errorCategory=true}
                            Button("À revoir",systemImage:"arrow.clockwise") {markForReview(selected)}
                            Button("Retirer le surlignage",systemImage:"eraser",role:.destructive) {removeHighlight(selected)}
                        } label:{Image(systemName:"ellipsis.circle").frame(width:32,height:44)}.accessibilityLabel("Actions du verset")
                    }.padding(.horizontal,8)
                }.background(pageBackground).accessibilityIdentifier("reader-translation-panel")
            } else {
                VStack(spacing:0) {
                    if AudioPlayer.shared.current != nil || AudioPlayer.shared.downloading {
                        ReadingAudioBar()
                    } else {
                    VoiceDock(voice:voice,passage:readerPassage,allowedWordIDs:voice.allowedWordIDs,confirm:nil,allowFreeTracking:studySession==nil,startEnabled:!model.loading,onToggleReadingControls:{if textMasked {textMasked=false;letterID=nil;hints=[]} else {maskOptions=true}},controlsVisible:!textMasked,hint:{showHint(false)},firstLetter:{showHint(true)},maskOptions:{maskOptions=true},onTranslation:openTranslation,onValidation:openValidation,validationColor:pageStudyColor,validationSymbol:pageStudySymbol,validationDouble:pageEvidence.reviewedToday,pageFaultCount:voice.active ? voice.alerts.filter {alert in model.page?.words.contains {$0.id==alert.location.wordID} == true}.count : nil,onListen:{
                        if let word=model.page?.words.first(where:{$0.id==(trackingID ?? focusID)}) ?? model.activeWord {play(word)}
                    },onHome:{rememberPosition();dismiss();NotificationCenter.default.post(name:Notification.Name("TilawaReturnHome"),object:nil)})
                    }
                }
            }
            if highlightUndo != nil { HStack { Text("Surlignage retiré");Spacer();Button("Annuler") { if let undo=highlightUndo { do { try AnnotationService.restore(undo,context:context);highlightUndo=nil } catch { self.error=error.localizedDescription } } } }.font(.subheadline).padding(12).background(Palette.burgundy).foregroundStyle(.white) }
            }.onGeometryChange(for:CGFloat.self) { $0.size.height } action: { bottomSpace=$0 }.transition(.opacity)
            }
        }
        .background(pageBackground.ignoresSafeArea())
        .statusBarHidden(immersive)
        .persistentSystemOverlays(immersive ? .hidden : .automatic)
        .accessibilityAction(named:Text(immersive ? "Afficher les commandes" : "Plein écran")) {toggleImmersion()}
        .environment(\.colorScheme,isDark ? .dark : .light)
        .preferredColorScheme(isDark ? .dark : .light)
    }
    private var monitoredReader:some View {
        readerLayout.keepReading().task(id:number) { await load() }
        .task(id:"\(number)-\(model.page?.id ?? 0)-\(learning.revision)-\(learning.words.count)-\(learning.dayKey(learning.clock.now()))") {
            pageEvidence=calculatePageEvidence()
        }
        .onChange(of:annotate) {_,showing in if !showing {model.selected=nil;focusID=nil;translationOpen=false}}
        .onReceive(ticker) { now in
            defer { lastTick=now }
            guard scenePhase == .active,model.page != nil,now.timeIntervalSince(lastInteraction)<60 else { return }
            flushReading(now)
        }
        .onChange(of:scenePhase) { old,phase in if old == .active {flushReading(Date())};lastTick=Date();if phase != .active { rememberPosition();Task { await voice.stop() } } }
        .onChange(of:AudioPlayer.shared.error) {_,message in if let message {error=message}}
        .onChange(of:AudioPlayer.shared.current?.id) {_,_ in
            guard let track=AudioPlayer.shared.current,let target=model.navigation?.pageForReference(chapter:track.chapter,verse:track.verse) else {return}
            if number != target {jump(target,"\(track.chapter):\(track.verse)")}
            else {model.recitationAnchor=model.page?.words.first {$0.chapter==track.chapter && $0.verse==track.verse}}
        }
        .onDisappear {flushReading(Date());rememberPosition();if studySession != nil {AudioPlayer.shared.pause()};Task { await voice.dispose() } }
        .onChange(of:voice.alerts) {_,alerts in if textMasked {revealed.subtract(alerts.map {$0.location.wordID})}}
        .onChange(of:voice.readableWords) {old,ids in
            if textMasked && ids.isEmpty {
                revealed.formUnion(old)
            }
        }
        .onChange(of:voice.location) { _,_ in Task { await followVoice() } }
        .onChange(of:voice.lastTake?.id) {_,_ in countStudyTake()}
    }
    private var readerContent:some View {
        monitoredReader.confirmationDialog("Valider ce passage de réapprentissage ?",isPresented:$validateRecovery,titleVisibility:.visible) {
            Button("Valider le passage"){if let recoveryCompletion {recoveryCompletion()}}
        }
        .sheet(isPresented:$validationChoices) {PortionValidation(page:number,assignment:studySession,seconds:validationSeconds,through:through,review:pageEvidence.learned || pageEvidence.due) {next in
            workSeconds=0;studySeconds=0;validationChoices=false
            if let next {jump(next.page,next.id)}
        }}
        .onChange(of:validationChoices) {_,shown in lastTick=Date();if !shown {through=nil}}
        .sheet(item:$validation) {kind in ManualValidationSheet(kind:kind,page:number,reference:model.activeWord?.verseKey)}
        .sheet(isPresented:$showSection) {readerSection}
        .sheet(isPresented:$browsing) { LibraryView(open:{ jump($0,nil) },openReference:{ chapter,verse in Task { if let page=try? await CorpusRepository.shared.pageForReference(chapter:chapter,verse:verse) { jump(page,"\(chapter):\(verse)") } } },openPosition:{ jump($0,$1) },modal:true,openStudy:{ target in
            guard let first=target.words.first else {return}
            studySession=target;jump(first.page,first.id)
        }) }
        .sheet(item:$bookmarkRequest) {BookmarkChooser(target:$0)}
        .sheet(isPresented:$maskOptions){
            ReaderMaskSheet(mode:maskMode,percent:percent,hasErrors:model.page?.words.contains{errorIDs.contains($0.id)} ?? false){mode,amount in
                maskMode=mode;percent=amount;textMasked=true;letterID=nil;hints=[];revealed=voice.readableWords
            }
        }
        .sheet(item:$panel) {choice in
            PassagePanel(word:choice.word,hidden:hiddenVerses.contains(choice.word.verseKey)) {action in
                panel=nil
                switch action {
                case .annotate:annotate=true
                case .hide:
                    if !hiddenVerses.insert(choice.word.verseKey).inserted {hiddenVerses.remove(choice.word.verseKey)}
                    model.selected=nil
                case .validate:through=choice.word.verseKey;openValidation()
                case .similar:sectionName="Versets similaires";showSection=true
                case .close:model.selected=nil
                }
            }
        }
        .sheet(isPresented:$annotate) { if let selected=model.selected,let page=model.page { AnnotationEditor(page:page,word:selected,focusTouchedWord:annotationWordFocused) } }
        .fullScreenCover(item:$tafsirDestination) { target in UnifiedTafsirReader(reference:target.reference) }
        .sheet(isPresented:$pagePicker) {
            NavigationStack { Form { TextField("Page de 1 à 604",text:$pageInput).keyboardType(.numberPad);Button("Ouvrir cette page") { if let value=Int(pageInput),(1...604).contains(value) { number=value;pagePicker=false } } }.navigationTitle("Aller à une page").navigationBarTitleDisplayMode(.inline).toolbar { Button("Fermer") { pagePicker=false } } }.presentationDetents([.height(240)])
        }
        .alert("Enregistrement impossible",isPresented:Binding(get:{error != nil},set:{if !$0 { error=nil }})) { Button("Fermer",role:.cancel) {} } message:{ Text(error ?? "") }
        .confirmationDialog("Catégorie de l’erreur personnelle",isPresented:$errorCategory,titleVisibility:.visible) {
            ForEach(["Tajweed","Prononciation","Oubli","Inversion","Confusion","Enchaînement","Hésitation"],id:\.self) { category in Button(category) { if let word=model.selected { LearningProgramStore.shared.confirmError(wordID:word.id,page:number,category:category) } } }
        }
    }
    private func selectLocation(_ page:Int,_ id:String?) {showSection=false;jump(page,id)}
    private var readerSection:some View {
        NavigationStack {
            Group {
                switch sectionName {
                case "Historique de la page":PageJourney(number:number,open:selectLocation)
                case "Versets similaires":SimilarVerses(initial:model.selected?.verseKey ?? model.activeWord?.verseKey ?? "1:1",open:selectLocation)
                case "Apparence":MushafAppearanceView()
                case "Mes signets":BookmarksView(open:{selectLocation($0,nil)},openPosition:selectLocation)
                case "Mes annotations":NotesView(reviewOnly:false,open:{selectLocation($0,nil)},openPosition:selectLocation)
                default:
                    ReadingTimeline(open:selectLocation)
                }
            }.navigationTitle(sectionName=="Historique" ? "Historique de lecture":sectionName).navigationBarTitleDisplayMode(.inline).toolbar {Button("Fermer") {showSection=false}}
        }.tint(Palette.burgundy)
    }
    private func menuAction(_ action:@escaping @MainActor ()->Void) {
        readerMenu=false
        Task {try? await Task.sleep(for:.milliseconds(250));action()}
    }
    private var pageBackground:Color {
        switch theme {
        case "Blanc": .white
        case "Papier": Color(red:0.97,green:0.94,blue:0.85)
        case "Sépia": Color(red:0.95,green:0.88,blue:0.76)
        case "Crème": Color(red:1,green:0.98,blue:0.93)
        case "Nuit":Color(red:0.10,green:0.075,blue:0.10)
        case "OLED":.black
        default: isDark ? Color(white:0.08) : .white
        }
    }
    static func darkPaper(_ name:String)->Bool {name=="Nuit" || name=="OLED"}
    private var isDark:Bool {Self.darkPaper(theme)}
    private var isSepia:Bool { theme=="Sépia" || theme=="Papier" }
    private var readerPassage:RecitationPassage? {
        if let studySession {
            let chapter=(voice.active ? voice.location?.chapter : nil) ?? studySession.words.first(where:{$0.id==focusID})?.chapter ?? studySession.words.first(where:{$0.page==number})?.chapter ?? studySession.words.first?.chapter
            return chapter.flatMap {studySession.passage(chapter:$0)}
        }
        guard let page=model.page else {return nil}
        let word=model.selected ?? page.words.first(where:{$0.id==voice.location?.wordID}) ?? page.words.first(where:{$0.id==focusID}) ?? page.words.first(where:{$0.id==model.recitationAnchor?.id}) ?? page.words.first
        guard let word,let chapter=model.navigation?.chapter(word.chapter) else {return nil}
        if model.selected==nil,voice.state == .paused,word.id==voice.location?.wordID,VerifiedVoiceWords.words[word.id] != nil {
            if VerifiedVoiceWords.words["\(word.verseKey):\(word.position+1)"] != nil {return .init(chapter:chapter.id,firstVerse:word.verse,lastVerse:chapter.verseCount,firstWord:word.position+1)}
            if word.verse<chapter.verseCount {return .init(chapter:chapter.id,firstVerse:word.verse+1,lastVerse:chapter.verseCount)}
            if let next=model.navigation?.chapter(chapter.id+1) {return .init(chapter:next.id,firstVerse:1,lastVerse:next.verseCount)}
        }
        if word.isMarker {
            if word.verse<chapter.verseCount {return .init(chapter:chapter.id,firstVerse:word.verse+1,lastVerse:chapter.verseCount)}
            if let next=model.navigation?.chapter(chapter.id+1) {return .init(chapter:next.id,firstVerse:1,lastVerse:next.verseCount)}
        }
        let first=VerifiedVoiceWords.words[word.id] != nil ? word.position : word.position>1 ? Int.max : 1
        return .init(chapter:word.chapter,firstVerse:word.verse,lastVerse:chapter.verseCount,firstWord:first)
    }
    private func wordHighlights(_ page:QuranPage)->[String:WordHighlight] {
        var result=learning.recoveryHighlights(page:page.id)
        let skipped=Set(voice.alerts.filter{$0.rule=="skipped_passage"}.map{$0.location.reference})
        for word in page.words where !skipped.isEmpty && !word.isMarker && skipped.contains(word.id.split(separator:":").prefix(2).joined(separator:":")) {
            result[word.id] = .hesitation
        }
        for word in page.words where textMasked && hints.contains(word.id) {
            result[word.id] = .hesitation
        }
        guard showAnnotations else {return result}
        for annotation in annotations where annotation.page==page.id {
            for word in AnnotationService.coveredWords(annotation,page:page) where result[word.id]==nil { result[word.id]=WordHighlight(category:AnnotationStyle.colorIndex(annotation),opacity:annotation.opacity,selectionID:annotation.id.uuidString) }
        }
        return result
    }
    private func showHint(_ letter:Bool) {
        guard let page=model.page,textMasked else {return}
        let hidden=maskedWords(page)
        let allowed=studySession?.wordIDs
        let words=page.words.filter {!$0.isMarker && (allowed?.contains($0.id) ?? true)}
        let start=words.firstIndex {$0.id == (trackingID ?? model.selected?.id ?? focusID)} ?? 0
        if let next=words.dropFirst(start).first(where:{hidden.contains($0.id)}) ?? words.first(where:{hidden.contains($0.id)}) {
            if letter {letterID=next.id;return}
            letterID=nil
            hints.insert(next.id)
            do {try AnnotationService.recordHint(next.id,page:page.id,context:context)}
            catch {self.error=error.localizedDescription}
        }
    }
    private var errorIDs:Set<String>{
        let archive=learning.archive
        return Set(archive.errors.filter{$0.profileID==archive.profileID && !$0.corrected && $0.recognitionError != true}.map(\.wordID))
    }
    private func maskedWords(_ page:QuranPage)->Set<String>{
        let words=page.words.filter{!$0.isMarker}
        let manual=Set(words.filter{hiddenVerses.contains($0.verseKey)}.map(\.id))
        guard textMasked else{return manual.subtracting(visibleFaults)}
        let targets=maskMode.targets(words.map(\.id),percent:Int(percent),errors:maskMode == .errors ? errorIDs:[])
        let read=revealed.union(voice.readableWords).subtracting(voice.alerts.map{$0.location.wordID})
        return manual.union(targets.subtracting(read)).subtracting(hints).subtracting(visibleFaults)
    }
    private func countStudyTake() {if studySession != nil,let take=voice.lastTake,studyTakes.insert(take.id).inserted {studySeconds+=take.seconds}}
    private func calculatePageEvidence()->ReaderStudyStatus {
        let ids=Set(model.page?.words.filter {!$0.isMarker}.map(\.id) ?? [])
        let scoped=studySession.map {ids.intersection($0.wordIDs)} ?? ids
        if scoped.isEmpty {return learning.readerStatus(wordIDs:ids)}
        return learning.readerStatus(wordIDs:scoped,block:studySession?.block,scheduledDate:studySession?.scheduledDate)
    }
    private var pageStudyColor:Color {
        let state=pageEvidence
        if let badge=state.recovery {return badge.strengthening ? .purple:.orange}
        return state.reviewedToday ? .green : state.due ? .orange : state.learned ? .green : Palette.burgundy
    }
    private var pageStudySymbol:String {
        pageEvidence.recovery != nil || (pageEvidence.due && !pageEvidence.reviewedToday) ? "clock" : "checkmark"
    }
    private var pageStudyLabel:String {
        pageEvidence.label(reviewContext:studySession.map {$0.block != .sabaq} ?? false,now:learning.clock.now(),calendar:learning.clock.calendar)
    }
    private func openValidation() {
        guard !model.loading,!validationChoices,!validationPreparing else {return}
        validationPreparing=true
        Task {
            defer {validationPreparing=false}
            await voice.stop();countStudyTake();flushReading(Date())
            if recoveryCompletion != nil {validateRecovery=true;return}
            validationSeconds=max(workSeconds,studySeconds);validationChoices=true
        }
    }
    private func removeHighlight(_ word:QuranWord) {
        guard let page=model.page else { return }
        do {
            highlightUndo=try AnnotationService.remove(words:Set(page.words.filter {$0.verseKey==word.verseKey}.map(\.id)),page:page,context:context)
            model.selected=nil;focusID=nil;translationOpen=false
            Task { try? await Task.sleep(for:.seconds(6));highlightUndo=nil }
        } catch { self.error=error.localizedDescription }
    }
    private func markForReview(_ word:QuranWord) {
        guard let words=model.page?.words.filter({$0.verseKey==word.verseKey}),let first=words.first,let last=words.last else { return }
        if let item=annotations.first(where:{$0.page==number && $0.startID==first.id && $0.endID==last.id}) { item.review=true;item.modified=Date() }
        else { let item=Annotation(startID:first.id,endID:last.id,page:number,note:"",category:2,review:true);item.highlighted=false;context.insert(item) }
        save()
    }
    private func navigate(_ step:Int) { let target=number+step;if (1...604).contains(target),target != number {rememberPosition();lastInteraction=Date();focusID=nil;model.adoptPreparedPage(target);number=target} }
    private func jump(_ page:Int,_ reference:String?) {
        rememberPosition();session=UUID();browsing=false
        if number==page { focusID=model.page?.words.first { $0.id==reference || $0.verseKey==reference }?.id;model.selected=nil;model.recitationAnchor=model.page?.words.first{$0.id==focusID};rememberPosition() }
        else { pendingReference=reference;number=page }
    }
    private func followVoice() async {
        guard let location=voice.location else { return }
        if voice.active {lastInteraction=Date()}
        guard model.page?.id==number,voice.allowedWordIDs?.contains(location.wordID) != false else{return}
        if autoPage,voice.active,scenePhase == .active,voice.pageGate?.ids.last==location.wordID,number<604,
           studySession==nil || studySession?.words.contains(where:{$0.page==number+1 && $0.chapter==location.chapter})==true {
            if let next=model.bookPages[number+1]?.page {
                let allowed=studySession?.wordIDs
                let words=next.words.filter{!$0.isMarker && allowed?.contains($0.id) != false}
                if let first=words.first,voice.advancePage(ids:words.map(\.id),first:.init(chapter:first.chapter,verse:first.verse,word:first.position)) {
                    continuousPage=number+1
                    trackingID=nil
                }
            }
            navigate(1)
            return
        }
        if voice.pageGate==nil,autoPage,voice.active,scenePhase == .active,
           let page=try? await CorpusRepository.shared.pageForReference(chapter:location.chapter,verse:location.verse) {
            guard voice.location==location,voice.active,scenePhase == .active else {return}
            if page>number {rememberPosition();pendingReference=location.wordID;model.adoptPreparedPage(page);number=page}
        }
        model.recitationAnchor=model.page?.words.first {$0.id==location.wordID} ?? model.page?.words.first {$0.verseKey==location.reference}
        if voice.active {focusID=nil}
        if voiceTracking {
            trackingID=VerifiedVoiceWords.words[location.wordID] == nil ? nil : location.wordID
            if voice.active && !translationOpen {model.selected=nil}
            if translationOpen {if let word=model.page?.words.first(where:{$0.id==location.wordID}) {model.selected=word} else {pendingReference=location.wordID}}
            if trackingID==nil {focusID=model.page?.words.first {$0.verseKey==location.reference}?.id}
        } else {trackingID=nil}
        if let studySession,voice.active,!advancingStudy,scenePhase == .active,
           let scope=studySession.passage(chapter:location.chapter),location.verse==scope.lastVerse,location.word==scope.lastWord {
            advancingStudy=true
            trackingID=location.wordID;model.recitationAnchor=model.page?.words.first {$0.id==location.wordID}
            await voice.stop();countStudyTake()
            if let next=studySession.nextChapter(after:location.chapter),let word=studySession.words.first(where:{$0.chapter==next}),let passage=studySession.passage(chapter:next) {
                pendingReference=word.id
                if number != word.page {restartOnPage=true;number=word.page}
                else {focusID=word.id;pendingReference=nil;await voice.start(passage:passage,resuming:true)}
            }
            advancingStudy=false
            return
        }
        if studySession==nil,(guidedReader || voice.usingGuidedPassage),voice.active,scenePhase == .active,
           let chapter=model.navigation?.chapter(location.chapter),location.verse==chapter.verseCount,
           VerifiedVoiceWords.words[location.wordID] != nil,
           VerifiedVoiceWords.words["\(location.reference):\(location.word+1)"]==nil,
           let next=model.navigation?.chapter(location.chapter+1) {
            await voice.continuePassage(.init(chapter:next.id,firstVerse:1,lastVerse:next.verseCount));return
        }
    }
    @State private var continuousPage:Int?
    @State private var restartOnPage=false
    private func load() async {
        let target=number
        let continuing=continuousPage==target && voice.active
        continuousPage=nil
        if !continuing,voice.pageGate != nil {
            if textMasked {revealed.formUnion(voice.readableWords)}
            trackingID=nil
            restartOnPage=restartOnPage || voice.active
            await voice.leavePage()
        }
        guard !Task.isCancelled,number==target else{return}
        if !continuing {voice.allowedWordIDs=[]}
        let resume=lastWord
        await model.load(number)
        if let first=model.page?.words.first(where:{!$0.isMarker}) {
            voice.visiblePageStart = .init(chapter:first.chapter,verse:first.verse,word:first.position)
        }
        guard model.page?.id == number else { return }
        guard !Task.isCancelled,number==target,let visible=model.page else{return}
        let scope=studySession?.wordIDs
        let ids=visible.words.filter{!$0.isMarker && scope?.contains($0.id) != false}.map(\.id)
        if !continuing {voice.pageGate=PageVoiceGate(ids:ids);voice.allowedWordIDs=Set(ids)}
        let resumePage=restartOnPage
        let shouldStart=(startReciting && !opened) || resumePage
        restartOnPage=false
        focusID=nil
        if !opened {
            #if DEBUG
            if CommandLine.arguments.contains("--uitest-voice-pagination") {autoPage=true;voiceTracking=true}
            #endif
            if let initialReference { focusID=model.page?.words.first { $0.id==initialReference || $0.verseKey==initialReference }?.id }
            else { focusID=model.page?.words.first { $0.id==resume }?.id }
            opened=true
        }
        if let reference=pendingReference { let target=model.page?.words.first { $0.id==reference || $0.verseKey==reference };focusID=target?.id;if translationOpen {model.selected=target};pendingReference=nil }
        if let focusID {model.recitationAnchor=model.page?.words.first {$0.id==focusID}}
        if voice.active,let location=voice.location,let current=model.page?.words.first(where:{$0.id==location.wordID}) {model.recitationAnchor=current;focusID=nil;if translationOpen {model.selected=current}}
        lastPage=number;hasRead=true;lastInteraction=Date();record(validated:false)
        if continuing {
            if voice.active,voice.location != nil {await followVoice()}
        }else if shouldStart,!ids.isEmpty {
            let first=visible.words.first{$0.id==ids.first}
            var target=studySession==nil && !guidedReader ? nil:readerPassage
            if let first,let bounds=target,bounds.chapter==first.chapter,first.verse>bounds.firstVerse {
                target = .init(chapter:first.chapter,firstVerse:first.verse,lastVerse:bounds.lastVerse,firstWord:first.position,lastWord:bounds.lastWord)
            }
            if resumePage,let first {
                if let studySession {target=studySession.passage(chapter:first.chapter)}
                else if guidedReader,let chapter=model.navigation?.chapter(first.chapter){
                    target = .init(chapter:first.chapter,firstVerse:first.verse,lastVerse:chapter.verseCount,firstWord:first.position)
                }
                if let bounds=target,bounds.chapter==first.chapter,bounds.lastVerse>=first.verse {
                    target = .init(chapter:first.chapter,firstVerse:first.verse,lastVerse:bounds.lastVerse,firstWord:first.position,lastWord:bounds.lastWord)
                }
            }
            await voice.start(passage:target,resuming:resumePage)
        }
        #if DEBUG
        if CommandLine.arguments.contains("--uitest-translation") {openTranslation()}
        if CommandLine.arguments.contains("--uitest-masked") {textMasked=true}
        if CommandLine.arguments.contains("--uitest-annotation"),let word=model.page?.words.first {model.selected=word;annotate=true}
        if CommandLine.arguments.contains("--uitest-validation") {validation = .learning}
        #endif
        do { try await Task.sleep(for:.milliseconds(800));guard model.page?.id==number,!Task.isCancelled else { return };rememberPosition() } catch {}
    }
    private func toggleImmersion() {
        lastInteraction=Date()
        withAnimation(reduceMotion ? nil : .easeInOut(duration:0.2)) {immersive.toggle()}
    }
    private func select(_ word:QuranWord,_ long:Bool) { guard !model.loading,model.page?.id==number else {return};if !long && !word.isMarker && voice.active {voice.pin(.init(chapter:word.chapter,verse:word.verse,word:word.position));return};focusID=nil;model.selected=word;lastInteraction=Date();if long || word.isMarker {annotationWordFocused=long && !word.isMarker;panel=ReaderPanel(word:word)} else {immersive=false;translationOpen=true} }
    private func openTranslation() {
        guard !model.loading else {return}
        if model.selected==nil {model.selected=model.page?.words.first(where:{$0.id==trackingID || $0.id==focusID}) ?? model.page?.words.first}
        translationOpen=model.selected != nil
    }
    private func adjacentTranslation(_ step:Int) {
        guard let current=model.selected,let navigation=model.navigation else {return}
        var chapter=current.chapter,verse=current.verse+step
        if verse<1 {chapter-=1;guard let previous=navigation.chapter(chapter) else {return};verse=previous.verseCount}
        if let value=navigation.chapter(chapter),verse>value.verseCount {chapter+=1;verse=1}
        guard let target=navigation.chapter(chapter),(1...target.verseCount).contains(verse),let page=navigation.pageForReference(chapter:chapter,verse:verse) else {return}
        let reference="\(chapter):\(verse)"
        if page==number {model.selected=model.page?.words.first {$0.verseKey==reference}}
        else {pendingReference=reference;number=page}
        lastInteraction=Date()
    }
    private func rememberPosition() {
        guard let page=model.page,page.id==number,
              let word=model.selected ?? page.words.first(where:{$0.id==trackingID}) ?? page.words.first(where:{$0.id==focusID}) ?? page.words.first(where:{$0.id==model.recitationAnchor?.id}) ?? page.words.first else { return }
        lastWord=word.id
        if let studySession,studySession.wordIDs.contains(word.id) {
            let key=learning.archive.profileID.uuidString
            UserDefaults.standard.set(word.id,forKey:"studyResume."+key)
            if studySession.isRecovery {UserDefaults.standard.set(word.id,forKey:"recoveryResume."+key)}
        }
        ReadingHistoryStore.shared.record(chapter:word.chapter,verse:word.verse,page:number,session:session,wordID:word.id)
    }
    private func toggleBookmark() {bookmarkRequest=BookmarkTarget(page:number,word:nil)}
    private func flushReading(_ now:Date) {
        defer {lastTick=now}
        guard model.page != nil,!validationChoices,validation==nil,now.timeIntervalSince(lastInteraction)<60 else {return}
        let delta=min(15,max(0,now.timeIntervalSince(lastTick)))
        guard delta>0.1 else {return}
        do {let day=try today();day.activeSeconds+=delta;try context.save();workSeconds+=delta;learning.recordReading(id:readingSession,started:sessionStarted,page:number,seconds:delta)} catch {self.error=error.localizedDescription}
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
        translationOpen=false
        Task {await AudioPlayer.shared.listen(word.chapter,word.verse)}
    }
}

@MainActor private struct ReaderStudyPanel:View {
    let word:QuranWord
    @Binding var tab:Int
    let choose:(QuranWord)->Void
    let expand:()->Void
    var body:some View {
        VStack(spacing:6){
            HStack{
                Text("\(ChapterNames.name(word.chapter)) · \(word.verseKey)").font(.subheadline.bold())
                Spacer()
                if tab==2 {Button(action:expand){Image(systemName:"arrow.up.left.and.arrow.down.right")}.accessibilityLabel("Agrandir le Tafsir")}
                else {Text(tab==0 ? "Dr. Usama Nonnenmacher":"Muhammad Hamidullah").font(.caption2).foregroundStyle(.secondary)}
            }
            Picker("Lecture",selection:$tab){
                Text("Mot à mot").tag(0)
                Text("Traduction").tag(1)
                Text("Tafsir").tag(2)
            }.pickerStyle(.segmented)
            if tab==0 {
                ScrollViewReader{proxy in
                    ScrollView(.horizontal,showsIndicators:false){
                        HStack(spacing:7){
                            ForEach(VerseCorpus.words(word.verseKey),id:\.id){w in
                                Button {choose(w)} label:{
                                    VStack(spacing:2){
                                        TajwidWord(id:w.id,size:23).frame(height:40)
                                        Text(FrenchTranslation.word(w.id) ?? "—").font(.caption).environment(\.layoutDirection,.leftToRight)
                                    }.padding(.horizontal,9).padding(.vertical,5)
                                    .background(w.id==word.id ? Color.orange.opacity(0.25):Palette.brand.opacity(0.06),in:RoundedRectangle(cornerRadius:10))
                                }.buttonStyle(.plain).id(w.id)
                            }
                        }
                    }.environment(\.layoutDirection,.rightToLeft)
                    .onChange(of:word.id,initial:true){_,key in proxy.scrollTo(key,anchor:.center)}
                }.frame(height:78).accessibilityIdentifier("reader-translation-text")
            } else if tab==1 {
                ScrollView {Text(translation).font(.system(size:18,design:.serif)).frame(maxWidth:.infinity,alignment:.leading)}
                    .id(word.verseKey).frame(height:78).accessibilityIdentifier("reader-translation-text")
            } else {
                UnifiedTafsirReader(reference:word.verseKey,embedded:true).id(word.verseKey).frame(height:255)
            }
        }.padding(.horizontal,14).padding(.top,6).tint(Palette.brand)
    }
    private var translation:AttributedString {
        let source=FrenchTranslation.verse(word.verseKey) ?? "Traduction indisponible"
        var value=AttributedString(source)
        if let gloss=FrenchTranslation.word(word.id)?.trimmingCharacters(in:.punctuationCharacters),!gloss.isEmpty,
           let regex=try? NSRegularExpression(pattern:"(?i)(?<![\\p{L}])"+NSRegularExpression.escapedPattern(for:gloss)+"(?![\\p{L}])"),
           regex.numberOfMatches(in:source,range:NSRange(source.startIndex...,in:source))==1,
           let match=regex.firstMatch(in:source,range:NSRange(source.startIndex...,in:source)),
           let limits=Range(match.range,in:source),let range=Range(limits,in:value) {
            value[range].backgroundColor=Color.orange.opacity(0.3)
        }
        return value
    }
}

enum ReaderMaskMode:String,CaseIterable {
    case all="Tous les mots", progressive="Masquage progressif", errors="Mes erreurs uniquement"
    func targets(_ ids:[String],percent:Int,errors:Set<String>)->Set<String>{
        switch self {
        case .all:return Set(ids)
        case .errors:return errors.intersection(ids)
        case .progressive:
            let count=Int((Double(ids.count)*Double(min(100,max(0,percent)))/100).rounded())
            guard count>0 else{return []}
            var result=Set<String>()
            for index in 0..<count {
                let position=(2*index+1)*ids.count/(2*count)
                result.insert(ids[position])
            }
            return result
        }
    }
}
private struct ReaderMaskSheet:View {
    @Environment(\.dismiss) private var dismiss
    @State var mode:ReaderMaskMode
    @State var percent:Double
    let hasErrors:Bool
    let apply:(ReaderMaskMode,Double)->Void
    var body:some View {
        VStack(spacing:12){
            Text("Masquage").font(.title3.bold())
            Text("Ampoule : toucher pour le mot, maintenir pour la première lettre.").font(.caption).foregroundStyle(.secondary)
            ForEach(ReaderMaskMode.allCases,id:\.self){option in
                Button{mode=option}label:{
                    HStack{Image(systemName:mode==option ? "checkmark.circle.fill":"circle");Text(option.rawValue);Spacer()}
                        .padding(10).background(Palette.brand.opacity(mode==option ? 0.1:0.03),in:RoundedRectangle(cornerRadius:12))
                }
            }
            if mode == .progressive {
                HStack{Slider(value:$percent,in:10...90,step:10);Text("\(Int(percent)) %").monospacedDigit()}
            }
            if mode == .errors && !hasErrors {Text("Aucune erreur à revoir sur cette page.").font(.caption)}
            Button("Appliquer"){apply(mode,percent);dismiss()}.buttonStyle(StudyPrimaryButton()).disabled(mode == .errors && !hasErrors)
        }.padding().tint(Palette.brand).presentationDetents([.height(365),.large]).presentationDragIndicator(.visible)
    }
}
