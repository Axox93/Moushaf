import SwiftUI

/// A draft-only editor: no acquisition or preference is written until step four.
@MainActor struct ProgrammeWizard:View {
    @Bindable var store:LearningProgramStore
    @Environment(\.dismiss) private var dismiss
    @State private var config=LearningConfiguration()
    @State private var step=0
    @State private var search=""
    @State private var known:Set<String>=[]
    @State private var lockedKnown:Set<String>=[]
    @State private var chapters:[NavigationChapter]=[]
    @State private var verseChapter:NavigationChapter?
    @State private var goal="Coran entier"
    @State private var unit="Lignes"
    @State private var cycleUnit="Semaines"
    @State private var cycle=1
    @State private var message:String?
    @State private var loaded=false
    private let accent=Color(red:0.68,green:0.12,blue:0.32)
    var body:some View {
        NavigationStack {
            VStack(spacing:0) {
                HStack(spacing:6) {
                    if step>0 { Button { withAnimation(.easeInOut(duration:0.22)) { step-=1 } } label:{Image(systemName:"arrow.left").frame(width:36,height:36)}.accessibilityLabel("Étape précédente") }
                    ForEach(0..<4) { index in Capsule().fill(index<=step ? accent : Color.secondary.opacity(0.18)).frame(height:5) }
                    Text("Étape \(step+1) sur 4").font(.caption.bold()).foregroundStyle(accent).fixedSize()
                }.padding(.horizontal,20).padding(.vertical,14)
                ScrollView {
                    VStack(alignment:.leading,spacing:22) {
                        switch step { case 0:knowledge;case 1:objective;case 2:rhythm;default:days }
                        if let message { Text(message).font(.footnote).foregroundStyle(.red) }
                    }.padding(20)
                }
            }.background(Palette.ivory)
            .safeAreaInset(edge:.bottom) {
                Button { advance() } label:{ HStack { Spacer();Text(step==3 ? "Actualiser mon programme" : "Continuer").font(.headline);Image(systemName:"arrow.right");Spacer() }.padding(19).background(Palette.brand,in:RoundedRectangle(cornerRadius:20)).foregroundStyle(.white) }
                    .accessibilityIdentifier("programme-continue").padding(.horizontal,20).padding(.vertical,12).background(Palette.ivory)
            }
            .navigationTitle(store.archive.configuration==nil ? "Créer mon programme" : "Modifier mon programme").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement:.topBarLeading) { Button { dismiss() } label:{Image(systemName:"chevron.left").frame(width:32,height:36)}.accessibilityLabel("Fermer le programme") }
            }
            .task { await load() }
            .sheet(item:$verseChapter) {chapter in KnownVersesEditor(chapter:chapter,known:$known,locked:lockedKnown)}
        }.tint(accent)
    }
    private func title(_ text:String)->some View { Text(text).font(.system(size:30,weight:.bold,design:.serif)).foregroundStyle(Palette.burgundy).fixedSize(horizontal:false,vertical:true) }
    private func card<Content:View>(@ViewBuilder content:()->Content)->some View { content().padding(18).frame(maxWidth:.infinity,alignment:.leading).background(Palette.surface,in:RoundedRectangle(cornerRadius:22)).overlay(RoundedRectangle(cornerRadius:22).stroke(.black.opacity(0.045))).shadow(color:.black.opacity(0.025),radius:12,y:4) }
    private var knowledge:some View {
        VStack(alignment:.leading,spacing:18) {
            HStack { Text("Que connais-tu déjà ?").font(.system(size:24,weight:.bold,design:.serif)).foregroundStyle(Palette.burgundy);Spacer();Text("\(known.count) / 6 236").font(.caption.bold()).foregroundStyle(accent).accessibilityIdentifier("programme-known-verse-count") }
            Text("Coche une sourate entière ou touche son nom pour choisir les versets. Tes acquis et tes anciens bilans sont conservés.").foregroundStyle(.secondary)
            Menu("Acquis par juz",systemImage:"checkmark.circle") {
                ForEach(1...30,id:\.self) {juz in Button(juz==30 ? "Juz ’Amma" : juz==29 ? "Juz Tabarak" : "Juz \(juz)") {
                    guard let nav=try? QuranNavigation.bundled() else {return}
                    let keys=Set(store.words.filter {nav.divisions(chapter:$0.chapter,verse:$0.verse).juz==juz}.map {"\($0.chapter):\($0.verse)"})
                    if keys.isSubset(of:known) {known.subtract(keys);known.formUnion(lockedKnown)} else {known.formUnion(keys)}
                }}
            }
            HStack { Image(systemName:"magnifyingglass");TextField("Rechercher une sourate",text:$search) }.padding(14).background(.gray.opacity(0.08),in:RoundedRectangle(cornerRadius:15))
            LazyVStack(spacing:0) {
                ForEach(chapters.filter { search.isEmpty || ($0.name+" "+$0.frenchName+" "+$0.arabicName).localizedStandardContains(search) }) { chapter in
                    HStack(spacing:14) {
                        let count=known.filter {$0.hasPrefix("\(chapter.id):")}.count
                        Button { toggleChapter(chapter) } label:{Image(systemName:count==chapter.verseCount ? "checkmark.circle.fill" : count>0 ? "minus.circle.fill" : "circle").font(.title3).foregroundStyle(count>0 ? accent : .secondary).frame(width:30,height:48)}.accessibilityLabel("Acquis de \(chapter.name)")
                        Button { verseChapter=chapter } label:{ HStack { Text("\(chapter.id)").font(.caption).foregroundStyle(accent);Text(chapter.name).font(.subheadline.bold()).foregroundStyle(.primary);Spacer();Text("\(count) / \(chapter.verseCount)").font(.caption).foregroundStyle(.secondary);Image(systemName:"chevron.right").font(.caption).foregroundStyle(.secondary) } }.frame(minHeight:52).accessibilityIdentifier("knowledge-chapter-\(chapter.id)")
                    }.padding(.horizontal,12).background(known.contains("\(chapter.id):1") ? accent.opacity(0.10) : Palette.surface)
                    Divider().padding(.leading,50)
                }
            }.clipShape(RoundedRectangle(cornerRadius:20))
        }
    }
    private var objective:some View {
        VStack(alignment:.leading,spacing:20) {
            title("Quel est ton objectif ?")
            Text("Choisis ce que tu veux apprendre. Les versets que tu connais resteront dans tes révisions.").foregroundStyle(.secondary)
            LazyVGrid(columns:[GridItem(.flexible()),GridItem(.flexible())],spacing:12) {
                ForEach(Array(zip(["Juz ’Amma","Juz Tabarak","Plusieurs juz","Sourates","Passage","Coran entier"],["moon.stars","sparkles","square.stack","books.vertical","text.alignleft","book"])),id:\.0) { name,icon in
                    Button { chooseGoal(name) } label:{ VStack(alignment:.leading,spacing:16) { HStack {Image(systemName:icon).font(.title3);Spacer();if goal==name {Image(systemName:"checkmark.circle.fill")} };Text(name).font(.subheadline.bold()) }.padding(18).frame(maxWidth:.infinity,minHeight:110,alignment:.leading).background(goal==name ? Palette.brand : Palette.surface,in:RoundedRectangle(cornerRadius:23)).foregroundStyle(goal==name ? .white : Palette.burgundy) }.accessibilityIdentifier("goal-\(name)")
                }
            }
            if goal=="Plusieurs juz" { multiJuz }
            if goal=="Sourates" { multiChapters }
            if goal=="Passage" {
                card { VStack(alignment:.leading,spacing:12) {Stepper("Début : page \(config.startPage)",value:$config.startPage,in:1...604).onChange(of:config.startPage) {_,v in config.endPage=max(config.endPage,v)};Stepper("Fin : page \(config.endPage)",value:$config.endPage,in:config.startPage...604);TextField("Début, ex. 51:1",text:Binding(get:{config.startReference ?? ""},set:{config.startReference=$0}));TextField("Fin, ex. 51:30",text:Binding(get:{config.endReference ?? ""},set:{config.endReference=$0})) }.textInputAutocapitalization(.never).autocorrectionDisabled() }
            }
            Text("Ordre des sourates").font(.headline)
            Picker("Ordre des sourates",selection:Binding(get:{config.reverseChapters ?? false},set:{config.reverseChapters=$0})) { Text("Du début à la fin").tag(false);Text("De la fin au début").tag(true) }.pickerStyle(.segmented)
            HStack { Image(systemName:"flag.fill");TextField("Départ précis facultatif, ex. 51:1",text:Binding(get:{config.startReference ?? ""},set:{config.startReference=$0.isEmpty ? nil : $0})).textInputAutocapitalization(.never).autocorrectionDisabled() }.font(.subheadline).foregroundStyle(accent)
        }
    }
    private var multiJuz:some View {
        LazyVGrid(columns:Array(repeating:GridItem(.flexible()),count:5),spacing:8) { ForEach(1...30,id:\.self) { number in
            Button { var values=Set(config.selectedJuzs ?? []);if !values.insert(number).inserted {values.remove(number)};config.selectedJuzs=values.sorted() } label:{Text("\(number)").frame(maxWidth:.infinity,minHeight:42).background((config.selectedJuzs ?? []).contains(number) ? Palette.brand : Palette.surface,in:RoundedRectangle(cornerRadius:12)).foregroundStyle((config.selectedJuzs ?? []).contains(number) ? .white : Palette.burgundy)}.accessibilityLabel("Juz \(number)")
        } }
    }
    private var multiChapters:some View {
        card { VStack { ForEach(chapters) { chapter in Toggle(chapter.name,isOn:Binding(get:{(config.selectedChapters ?? []).contains(chapter.id)},set:{ on in var values=Set(config.selectedChapters ?? []);if on {values.insert(chapter.id)} else {values.remove(chapter.id)};config.selectedChapters=values.sorted() })) } } }
    }
    private var rhythm:some View {
        VStack(alignment:.leading,spacing:18) {
            title("À quel rythme ?")
            Text("Choisis une quantité par séance. Chaque leçon peut se terminer à la fin d’un verset.").foregroundStyle(.secondary)
            Picker("Unité",selection:$unit) { Text("Lignes").tag("Lignes");Text("Versets").tag("Versets");Text("Pages").tag("Pages");if unit=="Fraction de page" {Text("Fraction").tag("Fraction de page")} }.pickerStyle(.segmented).disabled(config.level=="Intensif").onChange(of:unit) { _,value in if config.level != "Intensif" { config.quantityMode=value } }
            ForEach(Array(zip(["Débutant","Intermédiaire","Intensif"],["leaf","sunrise","flame"])),id:\.0) { name,icon in
                Button { let chosen=name=="Intensif" ? "Pages" : unit=="Versets" ? "Versets" : "Lignes";config.setRhythm(name,unit:chosen);unit=chosen } label:{
                    card { HStack(spacing:14) { Image(systemName:icon).font(.title2).foregroundStyle(accent).frame(width:48,height:48).background(Palette.burgundy.opacity(0.08),in:Circle());VStack(alignment:.leading,spacing:5) {Text(name).font(.headline).foregroundStyle(Palette.burgundy);Text(name=="Intensif" ? "1 page par séance · ajustable" : "\(name=="Débutant" ? 3 : 8) \(unit=="Versets" ? "versets" : "lignes") par séance").font(.subheadline).foregroundStyle(.secondary)};Spacer();Image(systemName:config.level==name ? "checkmark.circle.fill" : "circle").foregroundStyle(config.level==name ? accent : .secondary) } }
                }.accessibilityIdentifier("rhythm-\(name)")
            }
            card { VStack(alignment:.leading,spacing:16) { Text("Quantité personnalisée").font(.headline).foregroundStyle(Palette.burgundy);HStack { Button { changeQuantity(-1) } label:{Image(systemName:"minus").frame(width:46,height:46).background(.gray.opacity(0.06),in:Circle())};Spacer();Text(String(format:"%.2g",config.quantity ?? 3)).font(.system(size:36,weight:.bold)).foregroundStyle(accent);Text(unitLabel).font(.headline);Spacer();Button {changeQuantity(1)} label:{Image(systemName:"plus").frame(width:46,height:46).background(.gray.opacity(0.06),in:Circle())} }.accessibilityIdentifier("programme-quantity");if config.level=="Intensif" { Text("Intensif est toujours calculé en pages réelles du moushaf.").font(.caption).foregroundStyle(.secondary) };Toggle("Terminer le dernier verset",isOn:Binding(get:{config.finishVerse ?? true},set:{config.finishVerse=$0})) } }
        }
    }
    private var effectiveUnit:String { config.level=="Intensif" ? "Pages" : config.quantityMode ?? unit }
    private var unitLabel:String { effectiveUnit=="Fraction de page" ? "page" : config.quantity==1 ? String(effectiveUnit.lowercased().dropLast()) : effectiveUnit.lowercased() }
    private var cycleLabel:String { cycle==1 && cycleUnit != "Mois" ? String(cycleUnit.lowercased().dropLast()) : cycleUnit.lowercased() }
    private var cycleMaximum:Int {cycleUnit=="Mois" ? 12 : cycleUnit=="Semaines" ? 52 : 365}
    private var days:some View {
        VStack(alignment:.leading,spacing:20) {
            title("Quels jours veux-tu apprendre ?")
            Text("Tes leçons et tes révisions seront réparties sur les jours sélectionnés.").foregroundStyle(.secondary)
            LazyVGrid(columns:Array(repeating:GridItem(.flexible()),count:4),spacing:8) {
                ForEach(Array(zip([2,3,4,5,6,7,1],["Lun","Mar","Mer","Jeu","Ven","Sam","Dim"])),id:\.0) { day,label in
                    Button { if config.weekdays.contains(day) {config.weekdays.removeAll {$0==day}} else {config.weekdays.append(day)} } label:{Text(label).font(.subheadline.bold()).frame(maxWidth:.infinity,minHeight:48).background(config.weekdays.contains(day) ? Palette.brand : Palette.surface,in:RoundedRectangle(cornerRadius:17)).foregroundStyle(config.weekdays.contains(day) ? .white : .secondary)}
                }
                Button("Tous") { config.weekdays=Array(1...7) }.frame(maxWidth:.infinity,minHeight:48).background(.pink.opacity(0.09),in:RoundedRectangle(cornerRadius:17))
            }
            card { VStack(alignment:.leading,spacing:18) { Label("Revoir tous mes acquis en",systemImage:"arrow.triangle.2.circlepath").font(.headline).foregroundStyle(Palette.burgundy);Picker("Cycle de révision",selection:$cycleUnit) {ForEach(["Jours","Semaines","Mois"],id:\.self) {Text($0)}}.pickerStyle(.segmented).onChange(of:cycleUnit) {_,_ in cycle=min(cycleMaximum,cycle)};HStack {Button {cycle=max(1,cycle-1)} label:{Image(systemName:"minus").frame(width:44,height:44)};Spacer();Text("\(cycle) \(cycleLabel)").font(.title2.bold()).foregroundStyle(accent);Spacer();Button {cycle=min(cycleMaximum,cycle+1)} label:{Image(systemName:"plus").frame(width:44,height:44)}} } }
            VStack(alignment:.leading,spacing:8) { Text(goal).font(.system(size:26,weight:.bold,design:.serif));Text("\(config.quantityLabel) par séance");if let end=estimatedEnd {Text("Fin estimée le \(end.formatted(date:.long,time:.omitted))").font(.subheadline)};Text("Estimation révisable, sans valider automatiquement la maîtrise.").font(.caption).opacity(0.8) }.padding(22).frame(maxWidth:.infinity,alignment:.leading).background(Palette.brand,in:RoundedRectangle(cornerRadius:24)).foregroundStyle(.white)
        }
    }
    private var estimatedEnd:Date? {
        let nav=try? QuranNavigation.bundled(),learned=store.learned
        let words=config.candidateWords(from:store.words,navigation:nav).filter {!learned.contains($0.id) && !known.contains("\($0.chapter):\($0.verse)")}
        let count=effectiveUnit=="Pages" || effectiveUnit=="Fraction de page" ? Set(words.map(\.page)).count : effectiveUnit=="Versets" ? Set(words.map {"\($0.chapter):\($0.verse)"}).count : Set(words.map(\.lineKey)).count
        if count==0 {return store.clock.day(store.clock.now())}
        let sessions=Int(ceil(Double(count)/max(effectiveUnit=="Fraction de page" ? 0.25 : 1,config.quantity ?? 3)))
        guard !config.weekdays.isEmpty else {return nil}
        var date=store.clock.day(store.clock.now()),remaining=max(1,sessions)
        for _ in 0..<50_000 { if config.weekdays.contains(store.clock.calendar.component(.weekday,from:date)) {remaining-=1;if remaining==0 {return date}};date=store.clock.adding(1,to:date) }
        return nil
    }
    private func toggleChapter(_ chapter:NavigationChapter) {
        let keys=Set((1...chapter.verseCount).map {"\(chapter.id):\($0)"})
        if keys.isSubset(of:known) {known.subtract(keys)} else {known.formUnion(keys)}
        known.formUnion(lockedKnown)
    }
    private func chooseGoal(_ name:String) {
        goal=name;config.chapter=nil;config.juz=nil;config.selectedJuzs=nil;config.selectedChapters=nil;config.startPage=1;config.endPage=604;config.startReference=nil;config.endReference=nil
        if name=="Juz ’Amma" {config.juz=30};if name=="Juz Tabarak" {config.juz=29}
    }
    private func changeQuantity(_ delta:Int) {
        let fraction=effectiveUnit=="Fraction de page",minimum=fraction ? 0.25 : 1.0,maximum=fraction ? 1.0 : effectiveUnit=="Pages" ? 30.0 : 120.0
        config.quantity=min(maximum,max(minimum,(config.quantity ?? 3)+Double(delta)*(fraction ? 0.25 : 1)))
        config.quantityMode=effectiveUnit
        config.dailyLines=effectiveUnit=="Pages" || fraction ? max(1,Int(ceil((config.quantity ?? 1)*15))) : max(1,Int(config.quantity ?? 3))
    }
    private func advance() {
        message=nil
        if step==1 {
            if goal=="Plusieurs juz" && (config.selectedJuzs ?? []).isEmpty {message="Sélectionne au moins un juz.";return}
            if goal=="Sourates" && (config.selectedChapters ?? []).isEmpty {message="Sélectionne au moins une sourate.";return}
            let navigation=try? QuranNavigation.bundled()
            let candidates=config.candidateWords(from:store.words,navigation:navigation,applyReferences:false)
            for ref in [config.startReference,config.endReference].compactMap({$0}).filter({!$0.isEmpty}) { if !candidates.contains(where:{$0.id==ref || "\($0.chapter):\($0.verse)"==ref}) {message="Référence invalide ou hors objectif : \(ref)";return} }
            if let a=config.startReference,let b=config.endReference,let first=candidates.firstIndex(where:{$0.id==a || "\($0.chapter):\($0.verse)"==a}),let last=candidates.lastIndex(where:{$0.id==b || "\($0.chapter):\($0.verse)"==b}),first>last {message="La fin doit suivre le début du passage.";return}
        }
        if step<3 {withAnimation(.easeInOut(duration:0.22)) {step+=1};return}
        guard !config.weekdays.isEmpty else {message="Sélectionne au moins un jour.";return}
        guard store.error==nil else {message=store.error;return}
        if config.level=="Intensif" {config.quantityMode="Pages"}
        config.dailyLines=effectiveUnit=="Pages" || effectiveUnit=="Fraction de page" ? max(1,Int(ceil((config.quantity ?? 1)*15))) : max(1,Int(config.quantity ?? 3))
        config.synchronizeDayQuantity()
        config.reviewCycleDays=min(365,cycle*(cycleUnit=="Jours" ? 1 : cycleUnit=="Semaines" ? 7 : 30))
        store.configure(config)
        store.declareAcquired(wordIDs:Set(store.words.filter {known.contains("\($0.chapter):\($0.verse)")}.map(\.id)))
        store.distributeReviewCycle(days:config.reviewCycleDays ?? 7)
        store.ensureCurrentDayPlan()
        if let error=store.error {message=error;return};dismiss()
    }
    private func load() async {
        guard !loaded else {return};loaded=true
        await store.prepare();config=store.archive.configuration ?? .init();chapters=(try? QuranNavigation.bundled().chapters) ?? []
        let acquired=store.learned,grouped=Dictionary(grouping:store.words,by:{"\($0.chapter):\($0.verse)"})
        known=Set(grouped.filter {$0.value.allSatisfy {acquired.contains($0.id)}}.map(\.key))
        lockedKnown=known
        if config.level==nil {config.setRhythm("Débutant")}
        unit=config.quantityMode ?? "Lignes"
        if config.quantity==nil {config.quantity=Double(config.dailyLines)}
        if config.level=="Intensif" {config.quantityMode="Pages";unit="Pages"}
        goal=config.juz==30 ? "Juz ’Amma" : config.juz==29 ? "Juz Tabarak" : config.juz != nil || !(config.selectedJuzs ?? []).isEmpty ? "Plusieurs juz" : config.chapter != nil || !(config.selectedChapters ?? []).isEmpty ? "Sourates" : config.endReference != nil || config.startPage != 1 || config.endPage != 604 ? "Passage" : "Coran entier"
        if let chapter=config.chapter {config.selectedChapters=[chapter];config.chapter=nil}
        if let juz=config.juz,goal=="Plusieurs juz" {config.selectedJuzs=[juz];config.juz=nil}
        if let value=config.reviewCycleDays {cycleUnit=value%7==0 ? "Semaines" : "Jours";cycle=max(1,value%7==0 ? value/7 : value)}
        #if DEBUG
        for value in 1...4 where CommandLine.arguments.contains("--uitest-setup-step-\(value)") {step=value-1;if value>=3 {config.setRhythm("Intensif");unit="Pages"}}
        #endif
    }
}

@MainActor private struct KnownVersesEditor:View {
    let chapter:NavigationChapter
    @Binding var known:Set<String>
    let locked:Set<String>
    @Environment(\.dismiss) private var dismiss
    @State private var first=1
    @State private var last=1
    @State private var selection:Set<String>=[]
    @State private var initialized=false
    var body:some View {
        NavigationStack { List {
            Section("Ajouter une plage") {Stepper("Du verset \(first)",value:$first,in:1...chapter.verseCount).onChange(of:first) {_,v in last=max(last,v)};Stepper("Au verset \(last)",value:$last,in:first...chapter.verseCount);Button("Ajouter ces versets") {selection.formUnion((first...last).map {"\(chapter.id):\($0)"})}}
            Section("Versets acquis") {ForEach(1...chapter.verseCount,id:\.self) { verse in
                Toggle(isOn:Binding(get:{selection.contains("\(chapter.id):\(verse)")},set:{value in let key="\(chapter.id):\(verse)";if value {selection.insert(key)} else {selection.remove(key)}})) {VStack(alignment:.leading,spacing:5) {Text("Verset \(verse)").font(.headline);if let text=FrenchTranslation.verse("\(chapter.id):\(verse)") {Text(text).font(.caption).foregroundStyle(.secondary).lineLimit(2)}}}.disabled(locked.contains("\(chapter.id):\(verse)")).accessibilityIdentifier("known-verse-\(chapter.id):\(verse)")
            }
            }
        }.navigationTitle(chapter.name).toolbar {Button("Terminer") {known=selection.union(locked);dismiss()}} }
            .interactiveDismissDisabled()
            .onAppear {if !initialized {selection=known;initialized=true}}
    }
}
