import SwiftUI

enum ManualValidationKind:String,Identifiable {
    case learning="Apprentissage terminé",review="Révision terminée"
    var id:String {rawValue}
    var block:LearningBlock {self == .learning ? .sabaq : .manzil}
}
@MainActor struct ReaderValidationFlow:View {
    let page:Int
    let reference:String?
    let assignment:StudySessionDestination?
    let seconds:Double
    var lastReview:Date?=nil
    let onSaved:()->Void
    @State private var kind:ManualValidationKind?
    var body:some View {
        Group {
            if let kind {ManualValidationSheet(kind:kind,page:page,reference:reference,assignment:assignment,activeSeconds:seconds,onSaved:onSaved)}
            else {
                VStack(alignment:.leading,spacing:12) {
                    Text(assignment == nil ? "Valider la page \(page)" : "Valider ma séance").font(.system(size:18,weight:.bold,design:.serif))
                    if let lastReview {Text("Dernière révision : \(lastReview.formatted(date:.abbreviated,time:.omitted))").font(.caption).foregroundStyle(.secondary)}
                    ForEach([ManualValidationKind.learning,.review]) {value in
                        Button {kind=value} label:{HStack(spacing:12) {Image(systemName:value == .learning ? "graduationcap" : "arrow.triangle.2.circlepath").font(.system(size:20)).foregroundStyle(value == .learning ? Palette.gold : Palette.burgundy);Text(value.rawValue).font(.system(size:14,weight:.semibold));Spacer();Image(systemName:"chevron.right").font(.caption)}.padding(14).background(Palette.surface,in:RoundedRectangle(cornerRadius:13))}.buttonStyle(.plain).accessibilityIdentifier(value == .learning ? "validation-choose-learning" : "validation-choose-review")
                    }
                }.padding(20).foregroundStyle(Palette.burgundy).background(Palette.ivory).presentationDetents([.height(lastReview==nil ? 230 : 255)])
            }
        }.presentationDragIndicator(.visible).tint(Palette.burgundy)
    }
}
@MainActor struct ManualValidationSheet:View {
    let kind:ManualValidationKind
    let page:Int
    var reference:String?=nil
    var assignment:StudySessionDestination?=nil
    var activeSeconds:Double?=nil
    var onSaved:(()->Void)?=nil
    @Environment(\.dismiss) private var dismiss
    @State private var store=LearningProgramStore.shared
    @State private var mode="Une page"
    @State private var first=1
    @State private var last=1
    @State private var chapter=1
    @State private var references:Set<String>=[]
    @State private var selected:[LearningWord]=[]
    @State private var assessment:ManualAssessment = .good
    @State private var message:String?
    @State private var loaded=false
    @State private var submitting=false
    @State private var validationID=UUID()
    @State private var interval=3
    @State private var editing=false
    @State private var detent:PresentationDetent = .height(580)
    private let navigation=try? QuranNavigation.bundled()
    private var fingerprint:String {"\(mode)-\(first)-\(last)-\(references.sorted())-\(store.words.count)"}
    var body:some View {
        NavigationStack {
            Form {
                Section {
                    Text(assignment.map {LearningPassage(words:$0.words).label} ?? (mode=="Une page" ? "Page \(first)" : "Mon passage")).font(.system(size:14,weight:.semibold))
                    Text("\(Set(selected.map {"\($0.chapter):\($0.verse)"}).count) versets · \(Set(selected.map(\.page)).count) page(s)").font(.caption).foregroundStyle(.secondary)
                }
                Section("Niveau de maîtrise") {
                    ForEach(ManualAssessment.allCases) {value in
                        Button {assessment=value} label:{HStack(spacing:10) {Image(systemName:value == .fluent ? "rosette" : "book").font(.system(size:17)).foregroundStyle(value == .again ? .red : value == .hesitant ? .orange : .green);VStack(alignment:.leading,spacing:3) {Text(value.rawValue).font(.system(size:14,weight:.semibold));Text(value.detail).font(.system(size:11)).foregroundStyle(.secondary)};Spacer(minLength:0);Image(systemName:assessment==value ? "largecircle.fill.circle" : "circle").font(.system(size:17))}.padding(.vertical,2)}.buttonStyle(.plain).accessibilityIdentifier("mastery-\(value.grade.rawValue)")
                    }
                }
                Section {
                    HStack {Image(systemName:"calendar");VStack(alignment:.leading,spacing:4) {Text("Prochaine révision").font(.caption).foregroundStyle(.secondary);Text(interval==0 ? "Aujourd’hui" : "Dans \(interval) jour\(interval>1 ? "s" : "") (J+\(interval))").font(.system(size:14,weight:.semibold))}}.accessibilityIdentifier("manual-next-review")
                    if kind == .learning,assessment == .again {Text("Ce passage reste à retravailler, sans être ajouté aux nouveaux acquis.").font(.caption).foregroundStyle(.secondary)}
                }
                if assignment==nil {Section {DisclosureGroup("Modifier le passage",isExpanded:$editing) {selection}}}
                if let message {Section {Text(message).font(.caption).foregroundStyle(.red)}}
            }.font(.system(size:14)).scrollContentBackground(.hidden).background(Palette.ivory).safeAreaInset(edge:.bottom) {saveButton.padding(.horizontal,20).padding(.vertical,10).background(Palette.ivory)}.navigationTitle(kind.rawValue).navigationBarTitleDisplayMode(.inline)
                .toolbar {ToolbarItem(placement:.cancellationAction) {Button("Annuler") {dismiss()}.font(.system(size:14))}}
                .task {await store.prepare();guard !loaded else {return};loaded=true;first=page;last=page;if let assignment {validationID=assignment.id};if let word=store.words.first(where:{$0.page==page}) {chapter=word.chapter;references=[reference ?? "\(word.chapter):\(word.verse)"]};updateSelection()}
                .task(id:fingerprint) {updateSelection()}
                .onChange(of:first) {_,value in if last<value {last=value}}
                .onChange(of:assessment) {_,_ in updateInterval()}
                .onChange(of:editing) {_,value in if value {detent = .large}}
        }.tint(Palette.burgundy).presentationDetents([.height(580),.large],selection:$detent).presentationDragIndicator(.visible)
    }
    private var saveButton:some View {
        Button(action:validate) {Text("Valider").font(.system(size:14,weight:.semibold)).frame(maxWidth:.infinity).padding(.vertical,11).background(Palette.brand,in:RoundedRectangle(cornerRadius:11)).foregroundStyle(.white)}.buttonStyle(.plain).disabled(selected.isEmpty || submitting).accessibilityIdentifier(assignment == nil ? "manual-validation-save" : "study-session-save")
    }
    private var selection:some View {
        Group {
            Picker("Passage",selection:$mode) {Text("Une page").tag("Une page");Text("Plusieurs pages").tag("Plusieurs pages");Text("Versets").tag("Versets")}.pickerStyle(.segmented).accessibilityIdentifier("manual-scope")
            if mode != "Versets" {Stepper("\(mode=="Une page" ? "Page" : "De la page") \(first)",value:$first,in:1...604);if mode=="Plusieurs pages" {Stepper("À la page \(last)",value:$last,in:first...604)}}
            else {
                Picker("Sourate",selection:$chapter) {ForEach(navigation?.chapters ?? []) {Text($0.name).tag($0.id)}}
                ForEach(1...(navigation?.chapter(chapter)?.verseCount ?? 7),id:\.self) {verse in let key="\(chapter):\(verse)";Button {if references.contains(key) {references.remove(key)} else {references.insert(key)}} label:{HStack {Text("\(ChapterNames.name(chapter)) · verset \(verse)");Spacer();Image(systemName:references.contains(key) ? "checkmark.circle.fill" : "circle")}}.accessibilityIdentifier("manual-verse-\(key)")}
            }
        }
    }
    private func updateSelection() {if let assignment {selected=assignment.words} else {selected=store.words.filter {word in mode == "Versets" ? references.contains("\(word.chapter):\(word.verse)") : word.page>=first && word.page<=(mode=="Une page" ? first : max(first,last))}};updateInterval()}
    private func updateInterval() {interval=store.manualReviewInterval(wordIDs:Set(selected.map(\.id)),assessment:assessment)}
    private func validate() {
        submitting=true
        do {try store.validateManual(wordIDs:Set(selected.map(\.id)),block:kind.block,assessment:assessment,activeSeconds:activeSeconds,id:validationID,scheduled:assignment?.scheduledDate);onSaved?();dismiss()}
        catch {message=error.localizedDescription;submitting=false}
    }
}
