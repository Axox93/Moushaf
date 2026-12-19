import SwiftUI
import SwiftData

@MainActor struct ProgrammeView:View {
    let open:(Int)->Void
    @State private var store=LearningProgramStore.shared
    @State private var section=0
    @State private var setup=false
    @State private var session=false
    @State private var date=Date()
    @Query private var annotations:[Annotation]
    var body:some View {
        NavigationStack {
            ScrollView {
                VStack(alignment:.leading,spacing:18) {
                    Picker("Programme",selection:$section) { Text("Aujourd’hui").tag(0);Text("Calendrier").tag(1);Text("Progression").tag(2);Text("Mes erreurs").tag(3) }.pickerStyle(.segmented)
                    if let error=store.error { Text(error).foregroundStyle(.red) }
                    if store.archive.configuration==nil {
                        ContentUnavailableView("Mon programme",systemImage:"calendar.badge.plus",description:Text("Choisissez un passage, votre rythme et vos journées. Vos lectures libres restent indépendantes."))
                        Button("Créer mon programme") { setup=true }.buttonStyle(.borderedProminent)
                    } else {
                        switch section { case 0:today;case 1:calendar;case 2:progress;default:errors }
                    }
                }.padding(18)
            }.background(Palette.ivory).navigationTitle("Programme")
            .toolbar { Button { setup=true } label:{ Image(systemName:"slider.horizontal.3") }.accessibilityLabel("Configurer mon programme") }
            .task { await store.prepare() }
            .sheet(isPresented:$setup) { ProgrammeSetup(store:store) }
            .fullScreenCover(isPresented:$session) { if let draft=store.archive.draft { LearningSessionView(draft:draft) } }
        }
    }
    private var today:some View {
        VStack(alignment:.leading,spacing:16) {
            Text(store.todayType.rawValue).font(.title2.bold())
            if store.learned.isEmpty { Text("Commencez par Sabaq. Sabqi et Manzil apparaîtront lorsque vos premiers passages arriveront à échéance.").foregroundStyle(.secondary) }
            ForEach(LearningBlock.allCases) { block in
                VStack(alignment:.leading,spacing:10) {
                    Text(block.rawValue+" · "+description(block)).font(.headline)
                    if let passage=store.today(block) {
                        Text(passage.label)
                        Text("\(passage.lineCount) lignes · \(passage.pages.count) page(s) · environ \(block == .sabaq ? max(3,passage.lineCount*3) : store.archive.configuration?.reviewMinutes ?? 15) min").font(.caption).foregroundStyle(.secondary)
                        HStack {
                            Button(store.archive.draft?.passage.id==passage.id ? "Reprendre" : "Commencer",systemImage:"play.fill") { store.begin(block,passage:passage);session=true }.buttonStyle(.borderedProminent)
                            Button("Reporter") { store.postpone(block) }
                        }
                    } else { Text("Aucun passage prévu pour ce bloc aujourd’hui.").foregroundStyle(.secondary) }
                }.padding(18).frame(maxWidth:.infinity,alignment:.leading).background(.background,in:RoundedRectangle(cornerRadius:18))
            }
            NavigationLink("Écoute et téléchargements") { AudioView() }
        }
    }
    private func description(_ block:LearningBlock)->String { switch block { case .sabaq:"Nouveau passage";case .sabqi:"Révision récente";case .manzil:"Anciens acquis" } }
    private var calendar:some View {
        VStack(alignment:.leading,spacing:16) {
            DatePicker("Journée",selection:$date,displayedComponents:.date).datePickerStyle(.graphical)
            Text(date,style:.date).font(.headline)
            Picker("Journée type",selection:Binding(get:{store.archive.dayOverrides[store.dayKey(date)] ?? store.archive.configuration?.dayType ?? .morning},set:{store.setDay(date,type:$0)})) { ForEach(LearningDayType.allCases) { Text($0.rawValue).tag($0) } }
            ForEach(store.archive.results.filter { store.clock.calendar.isDate($0.completed,inSameDayAs:date) }) { result in
                VStack(alignment:.leading) { Text("✓ \(result.block.rawValue) · \(result.grade.rawValue)");Text(result.passage.label).font(.caption) }
            }
            Text("Échéances").font(.headline)
            ForEach(store.latest.filter { store.clock.calendar.isDate($0.due,inSameDayAs:date) }) { result in Text(result.passage.label).font(.subheadline) }
        }
    }
    private var progress:some View {
        VStack(alignment:.leading,spacing:14) {
            Text("\(store.uniqueLineCount) lignes apprises").font(.title2.bold())
            Text("\(Int(store.activeSeconds/60)) minutes actives · les répétitions ne multiplient pas les acquis").font(.caption)
            Text("Non commencé ○ · En apprentissage ◐ · Fragile ! · À réviser ↻ · Mémorisé ✓ · Solidement maîtrisé ✓✓").font(.caption)
            LazyVGrid(columns:Array(repeating:GridItem(.flexible()),count:8),spacing:8) {
                ForEach(1...604,id:\.self) { page in
                    Button { open(page) } label:{ VStack(spacing:3) { Text("\(page)").font(.caption.monospacedDigit());Text(pageStatus(page)).font(.caption2) }.frame(maxWidth:.infinity,minHeight:42).background(pageColor(page),in:RoundedRectangle(cornerRadius:7)) }.foregroundStyle(.primary)
                }
            }
        }
    }
    private func pageStatus(_ page:Int)->String {
        let all=store.words.filter { $0.page==page };let known=all.filter { store.learned.contains($0.id) }
        guard !known.isEmpty else { return "○" }
        if known.count<all.count { return "◐" }
        let results=store.latest.filter { $0.passage.pages.contains(page) }
        if results.contains(where:{$0.grade == .forgotten || $0.grade == .difficult}) { return "!" }
        if results.contains(where:{$0.due<=Date()}) { return "↻" }
        return results.allSatisfy {$0.grade == .mastered && $0.interval>=14} ? "✓✓" : "✓"
    }
    private func pageColor(_ page:Int)->Color { switch pageStatus(page) { case "○":Color.secondary.opacity(0.06);case "!":Color.orange.opacity(0.16);case "↻":Color.yellow.opacity(0.2);case "◐":Palette.burgundy.opacity(0.12);default:Color.green.opacity(0.13) } }
    private var errors:some View {
        VStack(alignment:.leading,spacing:14) {
            if store.archive.errors.isEmpty && !annotations.contains(where:{$0.review || $0.category==0}) { Text("Les erreurs que vous confirmez et les passages à revoir apparaîtront ici.").foregroundStyle(.secondary) }
            ForEach(store.archive.errors) { item in
                VStack(alignment:.leading,spacing:8) {
                    Text("\(item.wordID) · \(item.category)").font(.headline)
                    Text("\(item.dates.count) occurrence(s) · \(item.corrected ? "Corrigée" : "À revoir")").font(.caption)
                    HStack { Button("Ouvrir") { open(item.page) };if !item.corrected { Button("Corrigée") { store.correctError(item.id) } } }
                }.padding().background(.background,in:RoundedRectangle(cornerRadius:12))
            }
            ForEach(annotations.filter { $0.review || $0.category==0 }) { item in Button { open(item.page) } label:{ VStack(alignment:.leading) { Text("\(item.startID) · annotation personnelle");Text(item.note).font(.caption) } } }
        }
    }
}

@MainActor struct ProgrammeSetup:View {
    @Bindable var store:LearningProgramStore
    @Environment(\.dismiss) private var dismiss
    @State private var config=LearningConfiguration()
    @State private var validation:String?
    var body:some View {
        NavigationStack { Form {
            Section("Objectif") {
                Picker("Passage",selection:Binding(get:{config.chapter ?? 0},set:{config.chapter=$0==0 ? nil : $0})) { Text("Coran entier / pages").tag(0);ForEach(1...114,id:\.self) { Text(ChapterNames.name($0)).tag($0) } }
                Stepper("Début : page \(config.startPage)",value:$config.startPage,in:1...604).onChange(of:config.startPage) { _,page in config.endPage=max(config.endPage,page) }
                Stepper("Fin : page \(config.endPage)",value:$config.endPage,in:config.startPage...604)
                TextField("Début précis, ex. 2:6 ou 2:6:3",text:Binding(get:{config.startReference ?? ""},set:{config.startReference=$0.isEmpty ? nil : $0})).textInputAutocapitalization(.never)
                TextField("Fin précise facultative",text:Binding(get:{config.endReference ?? ""},set:{config.endReference=$0.isEmpty ? nil : $0})).textInputAutocapitalization(.never)
            }
            Section("Journée et quantité") {
                Picker("Journée type",selection:$config.dayType) { ForEach(LearningDayType.allCases) { Text($0.rawValue).tag($0) } }.onChange(of:config.dayType) { _,type in config.dailyLines=type.defaultLines;config.reviewMinutes=type.defaultReview }
                Stepper("\(config.dailyLines) nouvelles lignes",value:$config.dailyLines,in:0...30)
                Picker("Unité",selection:Binding(get:{config.quantityMode ?? "Lignes"},set:{config.quantityMode=$0})) { ForEach(["Lignes","Versets","Fraction de page","Pages"],id:\.self) { Text($0) } }
                if config.quantityMode != nil && config.quantityMode != "Lignes" { Stepper("Quantité : \(config.quantity ?? 1,specifier:"%.2g")",value:Binding(get:{config.quantity ?? 1},set:{config.quantity=$0}),in:(config.quantityMode=="Fraction de page" ? 0.25 : 1)...30,step:config.quantityMode=="Fraction de page" ? 0.25 : 1) }
                Toggle("Terminer le dernier verset",isOn:Binding(get:{config.finishVerse ?? false},set:{config.finishVerse=$0}))
                Text("Un objectif par lignes peut s’arrêter au milieu d’un verset. La séance conserve le dernier mot exact ; cette option prolonge jusqu’à sa fin.").font(.caption)
                Stepper("\(config.reviewMinutes) min de révision",value:$config.reviewMinutes,in:5...120,step:5)
                ForEach(1...7,id:\.self) { day in Toggle(Calendar.current.weekdaySymbols[day-1],isOn:Binding(get:{config.weekdays.contains(day)},set:{ on in config.weekdays.removeAll {$0==day};if on { config.weekdays.append(day) } })) }
            }
            Section("Écoute") {
                Text(config.reciter)
                Stepper("\(config.repeats) répétitions",value:$config.repeats,in:1...20)
                Text("Les enregistrements autorisés déjà importés sont partagés avec le lecteur.").font(.caption)
            }
            Section { Text("Les modifications gardent vos acquis et vos bilans. Aucun rappel n’est activé sans votre choix.").font(.caption) }
            if let validation { Text(validation).foregroundStyle(.red) }
        }.navigationTitle("Mon programme").toolbar { ToolbarItem(placement:.cancellationAction) { Button("Fermer") { dismiss() } };ToolbarItem(placement:.confirmationAction) { Button("Enregistrer") { save() } } }.onAppear { config=store.archive.configuration ?? .init() } }
    }
    private func save() {
        let candidates=store.words.filter { $0.page>=config.startPage && $0.page<=config.endPage && (config.chapter==nil || $0.chapter==config.chapter) }
        for reference in [config.startReference,config.endReference].compactMap({$0}) {
            guard candidates.contains(where:{$0.id==reference || "\($0.chapter):\($0.verse)"==reference}) else { validation="Référence invalide ou située hors de votre objectif : \(reference)";return }
        }
        if let start=config.startReference,let end=config.endReference,
           let a=candidates.firstIndex(where:{$0.id==start || "\($0.chapter):\($0.verse)"==start}),let b=candidates.lastIndex(where:{$0.id==end || "\($0.chapter):\($0.verse)"==end}),a>b { validation="La fin doit suivre le début dans l’ordre de récitation.";return }
        store.configure(config);dismiss()
    }
}

@MainActor struct LearningSessionView:View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @State var draft:LearningDraft
    @State private var store=LearningProgramStore.shared
    @State private var reader=ReaderModel()
    @State private var voice=RecitationController()
    @State private var mask=100.0
    @State private var firstWord=false
    @State private var grade:LearningGrade = .correct
    @State private var note=""
    @State private var tomorrow=false
    @State private var finished=false
    @State private var showAudio=false
    @State private var lastTick=Date()
    private let ticker=Timer.publish(every:1,on:.main,in:.common).autoconnect()
    private var words:[LearningWord] { draft.passage.words.filter {$0.page==draft.page} }
    private var hidden:Set<String> {
        guard draft.stage==2 else { return [] }
        let all=words.filter { !draft.revealed.contains($0.id) }
        let firsts=Set(Dictionary(grouping:words,by:{$0.verse}).values.compactMap {$0.first?.id})
        return Set(all.enumerated().filter { index,word in !(firstWord && firsts.contains(word.id)) && Double(index)/Double(max(all.count,1))*100<mask }.map { $0.element.id })
    }
    var body:some View {
        VStack(spacing:8) {
            HStack { Button { save();dismiss() } label:{ Image(systemName:"xmark").frame(width:44,height:44) };Spacer();Text(draft.passage.label).font(.headline).lineLimit(2);Spacer();Image(systemName:"book") }.padding(.horizontal)
            if finished { result }
            else if draft.stage==3 { evaluation }
            else {
                Picker("Étape",selection:$draft.stage) { Text("Écouter").tag(0);Text("Lire").tag(1);Text("Réciter").tag(2) }.pickerStyle(.segmented).padding(.horizontal)
                if let page=reader.page,let vectors=reader.vectors {
                    ZoomableMushaf(page:page,vectors:vectors,bismillah:reader.bismillah,bismillahVectors:reader.bismillahVectors,headings:Dictionary(uniqueKeysWithValues:(reader.navigation?.chapters ?? []).map { ($0.id,$0.arabicName) }),selectedID:nil,trackingID:voice.location?.wordID,maskedIDs:hidden,annotations:[:],monochrome:false,mode:.vector,onWord:{ word,_ in reveal(word) },onBlank:{},onPage:{ step in movePage(step) })
                } else { Spacer();ProgressView();Spacer() }
                if draft.stage==2 {
                    Toggle("Premier mot visible",isOn:$firstWord).padding(.horizontal)
                    HStack { Text("Masquage \(Int(mask)) %");Slider(value:$mask,in:0...100,step:25) }.padding(.horizontal)
                    VoiceControls(voice:voice,passage:voicePassage)
                    HStack { Button("Tout afficher") { mask=0 };Spacer();Text("\(draft.hints.count) indice(s)") }.padding(.horizontal)
                } else if draft.stage==1 { Stepper("\(draft.repetitions) répétitions lues",value:$draft.repetitions,in:0...100).padding(.horizontal) }
                HStack {
                    Button("Réécouter",systemImage:"headphones") { Task { await voice.stop();showAudio=true } }
                    Spacer();Button(draft.stage==2 ? "Évaluer le passage" : "Étape suivante",systemImage:"arrow.right") { draft.stage+=1;save();Task { await voice.stop() } }.buttonStyle(.borderedProminent)
                }.padding()
            }
        }.background(Palette.ivory)
        .task(id:draft.page) { await reader.load(draft.page) }
        .onReceive(ticker) { now in defer {lastTick=now};if phase == .active && !finished { draft.seconds+=min(1,max(0,now.timeIntervalSince(lastTick))) } }
        .onChange(of:draft.stage) { _,_ in save();Task { await voice.stop() } }
        .onChange(of:voice.location) { _,location in
            guard let location,VerifiedVoiceWords.words[location.wordID] != nil,draft.passage.words.contains(where:{$0.id==location.wordID}) else { return }
            if !draft.revealed.contains(location.wordID) { draft.revealed.append(location.wordID) }
            if let word=draft.passage.words.first(where:{$0.id==location.wordID}) { draft.page=word.page };save()
        }
        .onChange(of:phase) { _,phase in if phase != .active { save();Task { await voice.stop() } };lastTick=Date() }
        .onDisappear { if !finished { save() };Task { await voice.stop() } }
        .sheet(isPresented:$showAudio) { AudioView() }
    }
    private var voicePassage:RecitationPassage? {
        guard let first=words.first,let last=words.last,first.chapter==last.chapter else { return nil }
        return .init(chapter:first.chapter,firstVerse:first.verse,lastVerse:last.verse)
    }
    private func reveal(_ word:QuranWord) {
        guard hidden.contains(word.id),draft.passage.words.contains(where:{$0.id==word.id}) else { return }
        if !draft.hints.contains(word.id) { draft.hints.append(word.id) }
        if !draft.revealed.contains(word.id) { draft.revealed.append(word.id) };save()
    }
    private func save() { store.update(draft) }
    private func movePage(_ step:Int) { let pages=draft.passage.pages;if let i=pages.firstIndex(of:draft.page),pages.indices.contains(i+step) { draft.page=pages[i+step];save() } }
    private var evaluation:some View {
        Form {
            Section("Comment as-tu récité ?") { Picker("Autoévaluation",selection:$grade) { ForEach(LearningGrade.allCases,id:\.self) { Text($0.rawValue).tag($0) } }.pickerStyle(.inline);TextField("Ma remarque",text:$note,axis:.vertical);Toggle("Revoir demain",isOn:$tomorrow) }
            Section("Retours automatiques à vérifier") {
                ForEach(voice.alerts.filter { alert in draft.passage.words.contains {$0.id==alert.location.wordID} }) { alert in
                    VStack(alignment:.leading,spacing:8) {
                        Text(alert.label);Text("\(alert.location.wordID) · \(VerifiedVoiceWords.words[alert.location.wordID] ?? "Passage")")
                        HStack { Button("Confirmer") { store.confirmError(wordID:alert.location.wordID,page:draft.passage.words.first {$0.id==alert.location.wordID}?.page ?? draft.page,category:alert.rule);voice.ignore(alert.id) };Button("Ignorer") { voice.ignore(alert.id) } }
                    }
                }
            }
            Button("✓ Terminer la séance") { store.complete(draft,grade:grade,note:note,tomorrow:tomorrow);finished=true }.buttonStyle(.borderedProminent)
        }
    }
    private var result:some View {
        VStack(spacing:20) {
            Image(systemName:"checkmark.seal.fill").font(.system(size:56)).foregroundStyle(Palette.gold)
            Text("Séance terminée").font(.title.bold())
            Text(draft.passage.label)
            Text("\(Int(draft.seconds/60)) min · \(draft.passage.lineCount) lignes · \(draft.hints.count) indices")
            Text(grade.rawValue)
            if let record=store.archive.results.first(where:{$0.id==draft.id}) { Text("Prochaine révision : \(record.due.formatted(date:.abbreviated,time:.omitted))") }
            Button("Retour au programme") { dismiss() }.buttonStyle(.borderedProminent)
        }.padding().frame(maxHeight:.infinity)
    }
}
