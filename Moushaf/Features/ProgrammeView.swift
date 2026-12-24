import SwiftUI
import SwiftData

@MainActor struct ProgrammeView:View {
    let open:(Int)->Void
    var initialSection:Int = -1
    var openPosition:((Int,String?)->Void)?=nil
    @State private var store=LearningProgramStore.shared
    @State private var section = -1
    @State private var setup=false
    @State private var weekly=false
    @State private var advancedSetup=false
    @State private var presentedDraft:LearningDraft?
    @State private var date=Date()
    @State private var progressScope=0
    @State private var errorQuery=""
    @State private var errorStatus=0
    @State private var errorCategory="Toutes"
    @State private var recentErrors=false
    @Query private var annotations:[Annotation]
    var body:some View {
        NavigationStack {
            Group {
                if (section==0 || section==1),store.archive.configuration != nil {WeeklyPlanningView(store:store,open:open)}
                else {ScrollView {
                VStack(alignment:.leading,spacing:18) {
                    MemoryTestEntry(store:store)
                    if section>=0 {Button("Mon programme",systemImage:"chevron.left") {section = -1};Picker("Programme",selection:$section) { Text("Aujourd’hui").tag(0);Text("Calendrier").tag(1);Text("Progression").tag(2);Text("Mes erreurs").tag(3);if section==4 {Text("Séances").tag(4)};if section==5 {Text("Journée").tag(5)} }.pickerStyle(.segmented)}
                    if let error=store.error { Text(error).foregroundStyle(.red) }
                    if store.archive.configuration==nil {
                        ContentUnavailableView("Mon programme",systemImage:"calendar.badge.plus",description:Text("Choisissez un passage, votre rythme et vos journées. Vos lectures libres restent indépendantes."))
                        Button("Créer mon programme") { setup=true }.buttonStyle(.borderedProminent)
                    } else {
                        switch section { case -1:overview;case 4:today;case 5:calendar;case 2:progress;default:NavigationLink("Mots à retravailler") {ErrorsScreen(open:{page,ref in if let openPosition {openPosition(page,ref)} else {open(page)}})} }
                    }
                }.padding(18)
                }}
            }.background(Palette.ivory).navigationTitle((section==0 || section==1) && store.archive.configuration != nil ? "Mon planning" : "Mon programme").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement:.topBarLeading) {if section==0 || section==1 {Button("Mon programme",systemImage:"chevron.left") {section = -1}}}
                ToolbarItemGroup(placement:.topBarTrailing) {
                Button {setup=true} label:{Image(systemName:"slider.horizontal.3")}.accessibilityLabel("Configurer mon programme")
                Menu {
                    Button("Mes séances") {section=0}
                    Button("Progression détaillée") {section=2}
                    Button("Mes erreurs") {section=3}
                    Button("Adapter mes séances") {section=4}
                    Button("Adapter une journée") {section=5}
                    Button("Options avancées") {advancedSetup=true}
                } label:{Image(systemName:"ellipsis.circle")}.accessibilityLabel("Autres options du programme")
            } }
            .task {
                await store.prepare();store.ensureCurrentDayPlan()
                if initialSection>=0 {section=initialSection}
                #if DEBUG
                if CommandLine.arguments.contains("--uitest-programme-progress") {
                    if store.archive.configuration==nil {store.configure(.init())}
                    store.declareAcquired(wordIDs:Set(store.words.filter {$0.chapter>=78}.map(\.id)))
                    section=2
                }
                if (1...4).contains(where:{CommandLine.arguments.contains("--uitest-setup-step-\($0)")}) {setup=true}
                if CommandLine.arguments.contains("--uitest-learning-bilan") {
                    if store.archive.configuration==nil { store.configure(.init()) }
                    let words=store.words.filter {$0.chapter==1 && $0.verse==1}
                    if !words.isEmpty {
                        store.begin(.sabqi,passage:.init(words:words))
                        if var draft=store.archive.draft { draft.stage=3;store.update(draft) }
                        presentSession()
                    }
                }
                #endif
            }
            .sheet(isPresented:$weekly) {NavigationStack {WeeklyPlanningView(store:store,open:open).toolbar {Button("Fermer") {weekly=false}}}}
            .sheet(isPresented:$setup) { ProgrammeWizard(store:store) }
            .onChange(of:initialSection) {_,value in section=value}
            .sheet(isPresented:$advancedSetup) { ProgrammeSetup(store:store) }
            .fullScreenCover(item:$presentedDraft) {draft in LearningSessionView(draft:draft)}
        }
    }
    private var overview:some View {
        VStack(alignment:.leading,spacing:22) {
            ProgrammeSummaryCard(store:store)
            PlanningCard(store:store,openDay:{weekly=true},openWeek:{weekly=true})
            VStack(alignment:.leading,spacing:16) {
                Label("Cycle de révision",systemImage:"calendar").font(.headline)
                Divider()
                Text("Tous mes acquis en \(store.reviewCycleLabel)")
                Text("Les versets à risque passent en premier. Une courte reprise peut s’ajouter si un passage risque d’être oublié avant la prochaine séance.").font(.subheadline).foregroundStyle(.secondary)
                if let config=store.archive.configuration {
                    Text([2,3,4,5,6,7,1].filter {config.weekdays.contains($0)}.map {Calendar.current.weekdaySymbols[$0-1].capitalized}.joined(separator:" · ")).font(.subheadline).foregroundStyle(.secondary)
                }
                if let next=store.latest.filter({$0.due>store.clock.now()}).map(\.due).min() {Text("Prochaine révision le \(next.formatted(date:.abbreviated,time:.omitted))").font(.caption)}
            }.dashboardCard()
            Button {setup=true} label:{Label("Modifier mon programme",systemImage:"pencil").font(.headline).frame(maxWidth:.infinity).padding(.vertical,18).background(Palette.burgundy,in:RoundedRectangle(cornerRadius:20)).foregroundStyle(.white)}.accessibilityIdentifier("programme-edit")
            HStack {Button("Mes séances") {section=0};Spacer();Button("Progression") {section=2};Spacer();Button("Mes erreurs") {section=3}}.font(.subheadline)
        }.foregroundStyle(Palette.burgundy)
    }
    private var today:some View {
        VStack(alignment:.leading,spacing:16) {
            Text((store.archive.configuration?.level=="Intensif" ? "Intensif · " : "")+store.todayType.rawValue).font(.title2.bold())
            if store.learned.isEmpty { Text("Commence par le nouvel apprentissage. Les révisions apparaîtront lorsque tes premiers passages arriveront à échéance.").foregroundStyle(.secondary) }
            ForEach(LearningBlock.allCases) { block in
                VStack(alignment:.leading,spacing:10) {
                    Text(block.title+" · "+description(block)).font(.headline)
                    if let passage=store.today(block) {
                        Text(passage.label)
                        if block == .sabaq,let config=store.archive.configuration,config.effectiveQuantityMode=="Pages" {Text("Objectif : \(config.quantityLabel) par séance").font(.subheadline.bold()).foregroundStyle(Palette.burgundy)}
                        Text("\(passage.lineCount) lignes · \(passage.pages.count) page(s) travaillée(s) · environ \(block == .sabaq ? max(3,passage.lineCount*3) : store.todaySettings.reviewMinutes) min").font(.caption).foregroundStyle(.secondary)
                        HStack {
                            Button(store.archive.draft?.passage.id==passage.id ? "Reprendre" : "Commencer",systemImage:"play.fill") { store.begin(block,passage:passage);presentSession() }.buttonStyle(.borderedProminent)
                            Button("Reporter") { store.postpone(block) }
                            if passage.lineCount>1 { Button("Réduire") {
                                if let short=LearningSchedule.passage(from:passage.words,after:[],lines:max(1,passage.lineCount/2)) { store.begin(block,passage:short);presentSession() }
                            } }
                        }
                    } else { Text("Aucun passage prévu pour ce bloc aujourd’hui.").foregroundStyle(.secondary) }
                }.padding(18).frame(maxWidth:.infinity,alignment:.leading).background(.background,in:RoundedRectangle(cornerRadius:18))
            }
            NavigationLink("Écoute et téléchargements") { AudioView() }
            NavigationLink("Exercices sur mes acquis") { LearningExercisesView(store:store) }
        }
    }
    private func description(_ block:LearningBlock)->String { switch block { case .sabaq:"Nouveau passage";case .sabqi:"Révision récente";case .manzil:"Anciens acquis" } }
    private func presentSession() {presentedDraft=store.archive.draft}
    private var calendar:some View {
        VStack(alignment:.leading,spacing:16) {
            DatePicker("Journée",selection:$date,displayedComponents:.date).datePickerStyle(.graphical)
            Text(date,style:.date).font(.headline)
            if let config=store.archive.configuration {
                let type=store.archive.dayOverrides[store.dayKey(date)] ?? config.dayType
                let settings=config.days?[type.rawValue]
                let enabled=config.weekdays.contains(store.clock.calendar.component(.weekday,from:date))
                Text(enabled ? type == .busy ? "Révisions seules · \(settings?.reviewMinutes ?? type.defaultReview) min" : "Charge prévue : \(config.effectiveQuantityMode=="Lignes" ? "\(settings?.lines ?? type.defaultLines) lignes" : config.quantityLabel) · \(settings?.reviewMinutes ?? type.defaultReview) min de révision" : "Journée sans apprentissage prévu").font(.caption)
                ForEach(LearningBlock.allCases) { block in if store.archive.postponed.contains(store.dayKey(date)+block.rawValue) { Text("\(block.title) · reporté").font(.caption) } }
                if store.clock.calendar.isDateInToday(date) {
                    ForEach(([store.archive.draft].compactMap {$0})+(store.archive.suspendedDrafts ?? []),id:\.id) { draft in Text("Séance partielle · \(draft.block.title) · \(draft.passage.label)").font(.caption) }
                }
            }
            Picker("Journée type",selection:Binding(get:{store.archive.dayOverrides[store.dayKey(date)] ?? store.archive.configuration?.dayType ?? .morning},set:{store.setDay(date,type:$0)})) { ForEach(LearningDayType.allCases) { Text($0.rawValue).tag($0) } }
            ForEach(store.archive.results.filter { store.clock.calendar.isDate($0.completed,inSameDayAs:date) }) { result in
                VStack(alignment:.leading) { Text("✓ \(result.block.title) · \(result.grade.rawValue)");Text(result.passage.label).font(.caption) }
            }
            Text("Échéances").font(.headline)
            ForEach(store.latest.filter { store.clock.calendar.isDate($0.due,inSameDayAs:date) }) { result in Text(result.passage.label).font(.subheadline) }
        }
    }
    private var progress:some View {
        let states=pageStates
        return VStack(alignment:.leading,spacing:14) {
            Text("\(store.uniqueLineCount) lignes apprises").font(.title2.bold()).accessibilityIdentifier("programme-learned-lines")
            Text("\(Int(store.activeSeconds/60)) minutes actives · les répétitions ne multiplient pas les acquis").font(.caption)
            Text("Non commencé ○ · En apprentissage ◐ · Fragile ! · À réviser ↻ · Mémorisé ✓ · Solidement maîtrisé ✓✓").font(.caption)
            Picker("Passage",selection:$progressScope) {
                Text("Tout le Coran").tag(0)
                ForEach(1...30,id:\.self) { Text("Juz \($0)").tag(1000+$0) }
                ForEach(1...114,id:\.self) { Text(ChapterNames.name($0)).tag($0) }
            }
            Text("Cette semaine : \(Int(store.archive.results.filter { $0.profileID==store.archive.profileID && Calendar.current.isDate($0.completed,equalTo:Date(),toGranularity:.weekOfYear) }.reduce(0) {$0+$1.activeSeconds}/60)) min actives").font(.caption)
            LazyVGrid(columns:Array(repeating:GridItem(.flexible()),count:8),spacing:8) {
                ForEach(progressPages,id:\.self) { page in
                    Button { open(page) } label:{ VStack(spacing:3) { Text("\(page)").font(.caption.monospacedDigit());Text(states[page] ?? "○").font(.caption2) }.frame(maxWidth:.infinity,minHeight:42).background(pageColor(states[page] ?? "○"),in:RoundedRectangle(cornerRadius:7)) }.foregroundStyle(.primary)
                }
            }
        }
    }
    private var progressPages:[Int] {
        guard progressScope != 0 else { return Array(1...604) }
        let navigation=try? QuranNavigation.bundled()
        return Array(Set(store.words.filter { word in
            progressScope>1000 ? navigation?.divisions(chapter:word.chapter,verse:word.verse).juz==progressScope-1000 : word.chapter==progressScope
        }.map(\.page))).sorted()
    }
    private var pageStates:[Int:String] {
        let learned=store.learned,latest=store.latest
        let grouped=Dictionary(grouping:store.words,by:{$0.page})
        var resultsByPage:[Int:[LearningResult]]=[:]
        for result in latest {for page in result.passage.pages {resultsByPage[page,default:[]].append(result)}}
        var states:[Int:String]=[:]
        for (page,all) in grouped {
            let count=all.filter { learned.contains($0.id) }.count
            if count==0 { states[page]="○";continue }
            if count<all.count { states[page]="◐";continue }
            let results=resultsByPage[page] ?? []
            if results.contains(where:{$0.grade == .forgotten || $0.grade == .difficult}) { states[page]="!" }
            else if results.contains(where:{$0.due<=Date()}) { states[page]="↻" }
            else { states[page]=results.allSatisfy {$0.grade == .mastered && $0.interval>=14} ? "✓✓" : "✓" }
        }
        return states
    }
    private func pageColor(_ status:String)->Color { switch status { case "○":Color.secondary.opacity(0.06);case "!":Color.orange.opacity(0.16);case "↻":Color.yellow.opacity(0.2);case "◐":Palette.burgundy.opacity(0.12);default:Color.green.opacity(0.13) } }
    private var errors:some View {
        VStack(alignment:.leading,spacing:14) {
            TextField("Passage, référence ou catégorie",text:$errorQuery).textFieldStyle(.roundedBorder)
            Picker("Statut",selection:$errorStatus) { Text("Toutes").tag(0);Text("À revoir").tag(1);Text("Corrigées").tag(2) }.pickerStyle(.segmented)
            Picker("Catégorie",selection:$errorCategory) { ForEach(["Toutes"]+Array(Set(store.archive.errors.map(\.category))).sorted(),id:\.self) { Text($0) } }
            Toggle("Sept derniers jours",isOn:$recentErrors)
            if store.archive.errors.isEmpty && !annotations.contains(where:{$0.review || $0.category==0}) { Text("Les erreurs que vous confirmez et les passages à revoir apparaîtront ici.").foregroundStyle(.secondary) }
            ForEach(filteredErrors) { item in
                VStack(alignment:.leading,spacing:8) {
                    Text("\(item.wordID) · \(item.category)").font(.headline)
                    Text("\(item.dates.count) occurrence(s) · \(item.corrected ? "Corrigée" : item.successfulReads==1 ? "Jaune · 1 récitation correcte sur 2" : "Rouge · À revoir")").font(.caption)
                    HStack { Button("Ouvrir") { open(item.page) };Button("Séance ciblée") { review(item.wordID) } }
                    Menu("Bilan de cette difficulté") {
                        Button("Toujours une erreur") { store.confirmError(wordID:item.wordID,page:item.page,category:item.category) }
                        Button("Hésitation") { store.confirmError(wordID:item.wordID,page:item.page,category:"Hésitation") }
                        Button("Corrigée") { store.correctError(item.id) }
                    }
                    DisclosureGroup("Historique") {
                        ForEach(Array(item.dates.enumerated()),id:\.offset) { _,date in Text("Erreur · "+date.formatted(date:.abbreviated,time:.shortened)).font(.caption) }
                        ForEach(Array(item.corrections.enumerated()),id:\.offset) { _,date in Text("Correction · "+date.formatted(date:.abbreviated,time:.shortened)).font(.caption) }
                    }
                }.padding().background(.background,in:RoundedRectangle(cornerRadius:12))
            }
            ForEach(annotations.filter { ($0.review || $0.category==0) && (errorQuery.isEmpty || ($0.startID+" "+$0.note).localizedStandardContains(errorQuery)) && (errorStatus==0 || $0.corrected == (errorStatus==2)) && (!recentErrors || $0.modified>=Date().addingTimeInterval(-7*86400)) }) { item in
                VStack(alignment:.leading) { Button { open(item.page) } label:{ Text("\(item.startID) · annotation personnelle") };Text(item.note).font(.caption);Button("Réviser ce passage") { review(item.startID) } }
            }
        }
    }
    private var filteredErrors:[LearningPersonalError] {
        store.archive.errors.filter { item in
            item.profileID==store.archive.profileID && (errorStatus==0 || item.corrected == (errorStatus==2)) && (errorCategory=="Toutes" || item.category==errorCategory) && (errorQuery.isEmpty || (item.wordID+" "+item.category+" "+ChapterNames.name(Int(item.wordID.split(separator:":").first ?? "") ?? 1)).localizedStandardContains(errorQuery)) && (!recentErrors || item.dates.contains {$0>=Date().addingTimeInterval(-7*86400)})
        }
    }
    private func review(_ id:String) {
        let reference=id.split(separator:":").prefix(2).joined(separator:":")
        let words=store.words.filter { "\($0.chapter):\($0.verse)"==reference }
        guard !words.isEmpty else { return }
        store.begin(.sabqi,passage:.init(words:words));presentSession()
    }
}

@MainActor struct ProgrammeSetup:View {
    @Bindable var store:LearningProgramStore
    @Environment(\.dismiss) private var dismiss
    @State private var config=LearningConfiguration()
    @State private var validation:String?
    @State private var reminderTime=Date()
    @State private var reminder=false
    @State private var acquired=false
    var body:some View {
        NavigationStack { Form {
            Section("Objectif") {
                Picker("Niveau",selection:Binding(get:{config.level ?? "Débutant"},set:{config.level=$0})) { ForEach(["Débutant","Intermédiaire","Intensif","Avancé"],id:\.self) { Text($0) } }
                Picker("Passage",selection:Binding(get:{config.juz.map {1000+$0} ?? config.chapter ?? 0},set:changeGoal)) { Text("Coran entier / pages").tag(0);ForEach(1...30,id:\.self) { Text("Juz \($0)").tag(1000+$0) };ForEach(1...114,id:\.self) { Text(ChapterNames.name($0)).tag($0) } }
                Toggle("Sourates dans l’ordre décroissant",isOn:Binding(get:{config.reverseChapters ?? false},set:{config.reverseChapters=$0}))
                Stepper("Début : page \(config.startPage)",value:$config.startPage,in:1...604).onChange(of:config.startPage) { _,page in config.endPage=max(config.endPage,page) }
                Stepper("Fin : page \(config.endPage)",value:$config.endPage,in:config.startPage...604)
                TextField("Début précis, ex. 2:6 ou 2:6:3",text:Binding(get:{config.startReference ?? ""},set:{config.startReference=$0.isEmpty ? nil : $0})).textInputAutocapitalization(.never)
                TextField("Fin précise facultative",text:Binding(get:{config.endReference ?? ""},set:{config.endReference=$0.isEmpty ? nil : $0})).textInputAutocapitalization(.never)
                if config.startPage>1 { Toggle("Je connais déjà les pages 1 à \(config.startPage-1)",isOn:$acquired);Text("Cette déclaration ajoute des acquis à réviser, sans inventer de temps de travail passé.").font(.caption) }
            }
            Section("Journée et quantité") {
                Picker("Journée type",selection:$config.dayType) { ForEach(LearningDayType.allCases) { Text($0.rawValue).tag($0) } }.onChange(of:config.dayType) { old,type in changeDay(from:old,to:type) }
                Stepper("\(config.dailyLines) nouvelles lignes",value:$config.dailyLines,in:0...30)
                Picker("Unité",selection:Binding(get:{config.quantityMode ?? "Lignes"},set:{config.quantityMode=$0;config.quantity=$0=="Fraction de page" ? 0.25 : 1})) { ForEach(["Lignes","Versets","Fraction de page","Pages"],id:\.self) { Text($0) } }
                if config.quantityMode != nil && config.quantityMode != "Lignes" { Stepper("Quantité : \(config.quantity ?? 1,specifier:"%.2g")",value:Binding(get:{config.quantity ?? 1},set:{config.quantity=$0}),in:(config.quantityMode=="Fraction de page" ? 0.25 : 1)...(config.quantityMode=="Fraction de page" ? 1 : 30),step:config.quantityMode=="Fraction de page" ? 0.25 : 1) }
                if config.quantityMode=="Pages" { Text("Une première page partielle compte comme la page courante. Les limites suivent les vraies pages du moushaf.").font(.caption) }
                Toggle("Terminer le dernier verset",isOn:Binding(get:{config.finishVerse ?? false},set:{config.finishVerse=$0}))
                Text("Un objectif par lignes peut s’arrêter au milieu d’un verset. La séance conserve le dernier mot exact ; cette option prolonge jusqu’à sa fin.").font(.caption)
                Stepper("\(config.reviewMinutes) min de révision",value:$config.reviewMinutes,in:5...120,step:5)
                ForEach(1...7,id:\.self) { day in Toggle(Calendar.current.weekdaySymbols[day-1],isOn:Binding(get:{config.weekdays.contains(day)},set:{ on in config.weekdays.removeAll {$0==day};if on { config.weekdays.append(day) } })) }
            }
            Section("Écoute") {
                Picker("Récitateur",selection:$config.reciter) { ForEach(Array(Set(AudioPlayer.shared.tracks.map(\.reciter)+[config.reciter])).sorted(),id:\.self) { Text($0) } }
                Stepper("\(config.repeats) répétitions",value:$config.repeats,in:1...20)
                Text("Les enregistrements autorisés déjà importés sont partagés avec le lecteur.").font(.caption)
            }
            Section("Règles de révision") {
                ForEach(LearningGrade.allCases,id:\.self) { grade in
                    Stepper("\(grade.rawValue) : J+\(config.reviewIntervals?[grade.rawValue] ?? LearningSchedule.interval(grade:grade,previous:nil))",value:Binding(get:{config.reviewIntervals?[grade.rawValue] ?? LearningSchedule.interval(grade:grade,previous:nil)},set:{ value in var rules=config.reviewIntervals ?? [:];rules[grade.rawValue]=value;config.reviewIntervals=rules }),in:0...60)
                }
                Text("Sans règle personnalisée : Maîtrisé progresse de J+7 à J+14 puis J+30. Une règle personnalisée et le choix Revoir demain priment.").font(.caption)
                Button("Rétablir les intervalles par défaut") { config.reviewIntervals=nil }
            }
            Section("Rappel facultatif · \(config.dayType.rawValue)") {
                DatePicker("Heure",selection:$reminderTime,displayedComponents:.hourAndMinute)
                if reminder { Button("Désactiver ce rappel",role:.destructive) { reminder=false } }
                else { Button("Activer ce rappel") { Task { do { reminder=try await LearningReminders.activate();if !reminder { validation="Les notifications sont désactivées dans les réglages iOS." } } catch { validation=error.localizedDescription } } } }
            }
            estimation
            Section { Text("Les modifications gardent vos acquis et vos bilans. Aucun rappel n’est activé sans votre choix.").font(.caption) }
            if let validation { Text(validation).foregroundStyle(.red) }
        }.navigationTitle("Mon programme").toolbar { ToolbarItem(placement:.cancellationAction) { Button("Fermer") { dismiss() } };ToolbarItem(placement:.confirmationAction) { Button("Enregistrer") { save() } } }.onAppear { config=store.archive.configuration ?? .init();if let day=config.days?[config.dayType.rawValue],let hour=day.reminderHour,let minute=day.reminderMinute { reminder=true;reminderTime=Calendar.current.date(bySettingHour:hour,minute:minute,second:0,of:Date()) ?? Date() } } }
    }
    private func save() {
        let navigation=try? QuranNavigation.bundled()
        let candidates=config.candidateWords(from:store.words,navigation:navigation,applyReferences:false)
        for reference in [config.startReference,config.endReference].compactMap({$0}) {
            guard candidates.contains(where:{$0.id==reference || "\($0.chapter):\($0.verse)"==reference}) else { validation="Référence invalide ou située hors de votre objectif : \(reference)";return }
        }
        if let start=config.startReference,let end=config.endReference,
           let a=candidates.firstIndex(where:{$0.id==start || "\($0.chapter):\($0.verse)"==start}),let b=candidates.lastIndex(where:{$0.id==end || "\($0.chapter):\($0.verse)"==end}),a>b { validation="La fin doit suivre le début dans l’ordre de récitation.";return }
        var days=config.days ?? [:]
        let time=Calendar.current.dateComponents([.hour,.minute],from:reminderTime)
        days[config.dayType.rawValue] = .init(lines:config.dailyLines,reviewMinutes:config.reviewMinutes,reminderHour:reminder ? time.hour : nil,reminderMinute:reminder ? time.minute : nil)
        config.days=days;store.configure(config);if acquired { store.declareAcquired(before:config.startPage) };dismiss()
    }
    private var estimation:some View {
        Section("Durée disponible et estimation") {
            Stepper("Temps disponible : \(config.availableMinutes ?? 30) min",value:Binding(get:{config.availableMinutes ?? 30},set:{config.availableMinutes=$0}),in:5...180,step:5)
            Toggle("Définir une date cible",isOn:Binding(get:{config.targetDate != nil},set:{config.targetDate=$0 ? Calendar.current.date(byAdding:.month,value:1,to:Date()) : nil}))
            if config.targetDate != nil { DatePicker("Date cible",selection:Binding(get:{config.targetDate ?? Date()},set:{config.targetDate=$0}),in:Date()...,displayedComponents:.date) }
            Text("Estimation indicative : \(estimatedDays) journées d’apprentissage à ce rythme. La quantité reste votre choix et la maîtrise reste manuelle.").font(.caption)
            if let target=config.targetDate { Text("Environ \(targetLines(target)) lignes par jour d’apprentissage pour cette date.").font(.caption);Button("Appliquer cette quantité") { config.quantityMode="Lignes";config.dailyLines=min(30,max(1,targetLines(target))) } }
        }
    }
    private var remainingLines:Int { let known=store.learned,navigation=try? QuranNavigation.bundled();return Set(store.words.filter { config.contains($0,navigation:navigation) && !known.contains($0.id) }.map(\.lineKey)).count }
    private var estimatedDays:Int { Int(ceil(Double(remainingLines)/Double(max(1,config.dailyLines)))) }
    private func targetLines(_ date:Date)->Int {
        let calendar=Calendar.current;let today=calendar.startOfDay(for:Date())
        let days=max(1,(calendar.dateComponents([.day],from:today,to:date).day ?? 0)+1)
        var available=(days/7)*Set(config.weekdays).count
        for offset in 0..<(days%7) { if let day=calendar.date(byAdding:.day,value:offset,to:today),config.weekdays.contains(calendar.component(.weekday,from:day)) { available+=1 } }
        return Int(ceil(Double(remainingLines)/Double(max(1,available))))
    }
    private func changeDay(from old:LearningDayType,to type:LearningDayType) {
        var days=config.days ?? [:];let time=Calendar.current.dateComponents([.hour,.minute],from:reminderTime)
        days[old.rawValue] = .init(lines:config.dailyLines,reviewMinutes:config.reviewMinutes,reminderHour:reminder ? time.hour : nil,reminderMinute:reminder ? time.minute : nil)
        config.days=days
        let day=days[type.rawValue] ?? .init(lines:type.defaultLines,reviewMinutes:type.defaultReview)
        config.dailyLines=day.lines;config.reviewMinutes=day.reviewMinutes;reminder=day.reminderHour != nil
        if let hour=day.reminderHour,let minute=day.reminderMinute { reminderTime=Calendar.current.date(bySettingHour:hour,minute:minute,second:0,of:Date()) ?? Date() }
    }
    private func changeGoal(_ value:Int) {
        config.juz=value>1000 ? value-1000 : nil;config.chapter=(1...114).contains(value) ? value : nil
        config.startReference=nil;config.endReference=nil
        guard let navigation=try? QuranNavigation.bundled() else { return }
        if let juz=config.juz,let start=navigation.juzs.first(where:{$0.number==juz}) { config.startPage=start.page;config.endPage=navigation.juzs.first(where:{$0.number==juz+1})?.page ?? 604 }
        else if let chapter=config.chapter { config.startPage=navigation.chapter(chapter)?.startPage ?? 1;config.endPage=navigation.chapter(chapter+1)?.startPage ?? 604 }
        else { config.startPage=1;config.endPage=604 }
    }
}

@MainActor struct LearningSessionView:View {
    @AppStorage("voiceTracking.v1") private var voiceTracking=true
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
    @State private var voiceChapter:Int?
    @State private var audio=AudioPlayer.shared
    @State private var audioError:String?
    @State private var audioWordID:String?
    @State private var translation:QuranWord?
    private let ticker=Timer.publish(every:1,on:.main,in:.common).autoconnect()
    init(draft:LearningDraft) { _draft=State(initialValue:draft);_mask=State(initialValue:draft.mask ?? 100);_firstWord=State(initialValue:draft.firstWordOnly ?? false) }
    private var words:[LearningWord] { draft.passage.words.filter {$0.page==draft.page} }
    private var hidden:Set<String> {
        hiddenWords(page:draft.page)
    }
    private func hiddenWords(page:Int)->Set<String> {
        guard draft.stage==2 else { return [] }
        let words=draft.passage.words.filter {$0.page==page}
        let firsts=Set(Dictionary(grouping:words,by:{$0.chapter*1000+$0.verse}).values.compactMap {$0.first?.id})
        return Set(words.enumerated().filter { index,word in !draft.revealed.contains(word.id) && !(firstWord && firsts.contains(word.id)) && Double(index)/Double(max(words.count,1))*100<mask }.map { $0.element.id })
    }
    var body:some View {
        VStack(spacing:8) {
            HStack { Button { save();dismiss() } label:{ Image(systemName:"xmark").frame(width:44,height:44) };Spacer();Text(draft.passage.label).font(.headline).lineLimit(2);Spacer();Image(systemName:"book") }.padding(.horizontal)
            if finished { result }
            else if draft.stage==3 { evaluation }
            else {
                Picker("Étape",selection:$draft.stage) { Text("Écouter").tag(0);Text("Lire").tag(1);Text("Réciter").tag(2) }.pickerStyle(.segmented).padding(.horizontal)
                if let page=reader.page,let vectors=reader.vectors {
                    MushafBookView(page:page,requestedPage:draft.page,pages:reader.bookPages,bismillah:reader.bismillah,bismillahVectors:reader.bismillahVectors,headings:Dictionary(uniqueKeysWithValues:(reader.navigation?.chapters ?? []).map { ($0.id,$0.arabicName) }),selectedID:audioWordID,trackingID:voiceTracking ? voice.location?.wordID : nil,maskedIDs:hidden,errorWordIDs:Set(voice.alerts.map {$0.location.wordID}.filter {VerifiedVoiceWords.words[$0] != nil}),annotations:store.recoveryHighlights(page:page.id),monochrome:false,mode:.vector,onWord:{ word,_ in if draft.stage==2 { reveal(word) } else { translation=word } },onBlank:{},onPage:{ step in movePage(step) },highlightsForPage:{store.recoveryHighlights(page:$0.id)},maskForPage:{hiddenWords(page:$0.id)},allowedPages:Set(draft.passage.pages),allowsPaging:!reader.loading)
                } else { Spacer();ProgressView();Spacer() }
                if draft.stage==2 {
                    Toggle("Premier mot visible",isOn:$firstWord).padding(.horizontal)
                    HStack { Text("Masquage \(Int(mask)) %");Slider(value:$mask,in:0...100,step:25) }.padding(.horizontal)
                    VoiceDock(voice:voice,passage:voicePassage,allowedWordIDs:Set(draft.passage.words.map(\.id)))
                    if Set(draft.passage.words.map(\.chapter)).count>1 {
                        Picker("Passage vocal guidé",selection:Binding(get:{voiceChapter ?? draft.passage.words.first?.chapter ?? 1},set:{ value in voiceChapter=value;Task { await voice.stop() } })) { ForEach(Array(Set(draft.passage.words.map(\.chapter))).sorted(),id:\.self) { Text(ChapterNames.name($0)).tag($0) } }.padding(.horizontal)
                        Text("Le moteur traite une sourate à la fois. Changez de passage vocal à la transition ; le masquage et le bilan restent communs.").font(.caption).padding(.horizontal)
                    }
                    HStack { Button("Tout afficher") { mask=0 };Spacer();Text("\(draft.hints.count) indice(s)") }.padding(.horizontal)
                    Button("Recommencer le passage") { draft.revealed=[];draft.page=draft.passage.pages.first ?? draft.page;mask=100;save();Task { await voice.stop() } }.font(.subheadline)
                } else if draft.stage==1 { Stepper("\(draft.repetitions) répétitions lues",value:$draft.repetitions,in:0...100).padding(.horizontal) }
                if draft.stage==0 {
                    Button(audio.playing ? "Pause" : "Écouter mon passage",systemImage:audio.playing ? "pause.fill" : "play.fill") { if audio.playing { audio.pause() } else { playPassage() } }.buttonStyle(.borderedProminent)
                    MiniPlayer()
                    Text("Suivi au verset : aucun minutage de mot n’est inventé.").font(.caption).foregroundStyle(.secondary)
                    if let audioError { Text(audioError).font(.caption).foregroundStyle(.secondary) }
                }
                HStack {
                    Button("Réécouter",systemImage:"headphones") { playPassage() }
                    Spacer();Button(draft.stage==2 ? "Évaluer le passage" : "Étape suivante",systemImage:"arrow.right") { draft.stage+=1;save();Task { await voice.stop() } }.buttonStyle(.borderedProminent)
                }.padding()
            }
        }.background(Palette.ivory)
        .task(id:draft.page) {let pages=draft.passage.pages;let index=pages.firstIndex(of:draft.page) ?? 0;let neighbors=[index-1,index+1].filter {pages.indices.contains($0)}.map {pages[$0]};await reader.load(draft.page,neighbors:neighbors)}
        .onReceive(ticker) { now in defer {lastTick=now};if phase == .active && !finished { draft.seconds+=min(1,max(0,now.timeIntervalSince(lastTick))) } }
        .onChange(of:draft.stage) { _,_ in save();Task { await voice.stop() } }
        .onChange(of:mask) { _,_ in save() }
        .onChange(of:firstWord) { _,_ in save() }
        .onChange(of:voice.location) { _,location in
            guard let location,VerifiedVoiceWords.words[location.wordID] != nil,draft.passage.words.contains(where:{$0.id==location.wordID}) else { return }
            if !(draft.localizedWords ?? []).contains(location.wordID) { draft.localizedWords=(draft.localizedWords ?? [])+[location.wordID];save() }
            guard voiceTracking else { return }
            if !draft.revealed.contains(location.wordID) { draft.revealed.append(location.wordID) }
            if let word=draft.passage.words.first(where:{$0.id==location.wordID}) { draft.page=word.page };save()
        }
        .onChange(of:phase) { _,phase in if phase != .active { save();Task { await voice.stop() } };lastTick=Date() }
        .onDisappear { if !finished { save() };audio.onVerse=nil;audio.allowedReferenceRange=nil;Task { await voice.dispose() } }
        .sheet(isPresented:$showAudio) { AudioView() }
        .sheet(item:$translation) { word in VerseTranslationPanel(reference:word.verseKey) }
    }
    private var voicePassage:RecitationPassage? {
        let chapter=voiceChapter ?? draft.passage.words.first?.chapter
        let segment=draft.passage.words.filter {$0.chapter==chapter}
        guard let first=segment.first,let last=segment.last else { return nil }
        return .init(chapter:first.chapter,firstVerse:first.verse,lastVerse:last.verse,firstWord:VerifiedVoiceWords.words[first.id] != nil ? first.position : first.position>1 ? Int.max : 1,lastWord:VerifiedVoiceWords.words[last.id] != nil ? last.position : nil)
    }
    private func reveal(_ word:QuranWord) {
        guard hidden.contains(word.id),draft.passage.words.contains(where:{$0.id==word.id}) else { return }
        draft.hints.append(word.id)
        if !draft.revealed.contains(word.id) { draft.revealed.append(word.id) };save()
    }
    private func save() { draft.mask=mask;draft.firstWordOnly=firstWord;store.update(draft) }
    private func playPassage() {
        guard let first=draft.passage.words.first,let last=draft.passage.words.last else { return }
        guard let track=audio.tracks.first(where:{$0.chapter==first.chapter && $0.verse==first.verse && $0.reciter.localizedStandardContains(store.archive.configuration?.reciter ?? "Al-Husary")}) ?? audio.tracks.first(where:{$0.chapter==first.chapter && $0.verse==first.verse}) else { audioError="Importez un enregistrement autorisé de ce passage depuis Écoute et téléchargements.";showAudio=true;return }
        Task {
            await voice.stop()
            audio.allowedReferenceRange=(first.chapter*1000+first.verse)...(last.chapter*1000+last.verse)
            audio.repeatCount=store.archive.configuration?.repeats ?? 3
            audio.onVerse={ track in
                if let word=draft.passage.words.first(where:{$0.chapter==track.chapter && $0.verse==track.verse}) { draft.page=word.page;audioWordID=word.id }
            }
            audio.load(track);audio.play()
        }
    }
    private func movePage(_ step:Int) { let pages=draft.passage.pages;if let i=pages.firstIndex(of:draft.page),pages.indices.contains(i+step) { draft.page=pages[i+step];reader.adoptPreparedPage(draft.page);save() } }
    private var evaluation:some View {
        Form {
            Section("Bilan du passage") {
                Text(draft.passage.label)
                Text("\(Int(draft.seconds/60)) min actives · \(draft.hints.count) indices")
                Text("\(Set(draft.localizedWords ?? []).count) mots localisés sur \(draft.passage.words.count)")
                Text("Une localisation ne valide pas la prononciation. Les mots sans retour explicite du moteur restent sans verdict. La maîtrise dépend de votre autoévaluation.").font(.caption)
            }
            Section("Comment as-tu récité ?") { Picker("Autoévaluation",selection:$grade) { ForEach(LearningGrade.allCases,id:\.self) { Text($0.rawValue).tag($0) } }.pickerStyle(.inline);TextField("Ma remarque",text:$note,axis:.vertical);Toggle("Revoir demain",isOn:$tomorrow) }
            Section("Retours automatiques à vérifier") {
                ForEach(voice.alerts.filter { alert in draft.passage.words.contains {$0.id==alert.location.wordID} }) { alert in
                    VStack(alignment:.leading,spacing:8) {
                        Text(alert.label);Text("\(alert.location.wordID) · \(VerifiedVoiceWords.words[alert.location.wordID] ?? "Passage")")
                        HStack { Button("Confirmer") { store.confirmError(wordID:alert.location.wordID,page:draft.passage.words.first {$0.id==alert.location.wordID}?.page ?? draft.page,category:alert.label,eventID:alert.id);voice.ignore(alert.id) };Button("Ignorer") { voice.ignore(alert.id) } }
                    }
                }
            }
            Button("✓ Terminer la séance") { store.complete(draft,grade:grade,note:note,tomorrow:tomorrow);finished=true }.buttonStyle(.borderedProminent).accessibilityIdentifier("learning-session-complete")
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
