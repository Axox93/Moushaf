import SwiftUI

enum ManualValidationKind:String,Identifiable {
    case learning="Valider mon apprentissage",review="Valider ma révision"
    var id:String {rawValue}
    var block:LearningBlock {self == .learning ? .sabaq : .manzil}
}
@MainActor struct ManualValidationSheet:View {
    let kind:ManualValidationKind
    let page:Int
    var reference:String?=nil
    @Environment(\.dismiss) private var dismiss
    @State private var store=LearningProgramStore.shared
    @State private var mode="Une page"
    @State private var first=1
    @State private var last=1
    @State private var chapter=1
    @State private var references:Set<String>=[]
    @State private var selected:[LearningWord]=[]
    @State private var assessment:ManualAssessment = .fluent
    @State private var minutes=0
    @State private var message:String?
    @State private var loaded=false
    @State private var submitting=false
    @State private var validationID=UUID()
    private let navigation=try? QuranNavigation.bundled()
    private var fingerprint:String {"\(mode)-\(first)-\(last)-\(references.sorted())-\(store.words.count)"}
    var body:some View {
        NavigationStack {
            Form {
                Section("Sélection") {
                    Picker("Passage",selection:$mode) {Text("Une page").tag("Une page");Text("Plusieurs pages").tag("Plusieurs pages");Text("Versets").tag("Versets")}.pickerStyle(.segmented).accessibilityIdentifier("manual-scope")
                    if mode != "Versets" {
                        Stepper("\(mode=="Une page" ? "Page" : "De la page") \(first)",value:$first,in:1...604)
                        if mode=="Plusieurs pages" {Stepper("À la page \(last)",value:$last,in:first...604)}
                    } else {
                        Picker("Sourate",selection:$chapter) {ForEach(navigation?.chapters ?? []) {Text($0.name).tag($0.id)}}
                        Text("\(references.count) versets sélectionnés").font(.caption)
                        ForEach(1...(navigation?.chapter(chapter)?.verseCount ?? 7),id:\.self) {verse in
                            let key="\(chapter):\(verse)"
                            Button {if references.contains(key) {references.remove(key)} else {references.insert(key)}} label:{HStack {Text("\(ChapterNames.name(chapter)) · verset \(verse)");Spacer();Image(systemName:references.contains(key) ? "checkmark.circle.fill" : "circle")}}.accessibilityIdentifier("manual-verse-\(key)")
                        }
                    }
                }
                Section("Mon évaluation") {
                    ForEach(ManualAssessment.allCases) {value in Button {assessment=value} label:{HStack {Text(value.rawValue);Spacer();Image(systemName:assessment==value ? "checkmark.circle.fill" : "circle")}}}
                    Stepper(minutes==0 ? "Temps consacré · non renseigné" : "Temps consacré · \(minutes) min",value:$minutes,in:0...1440)
                    Text("Tu peux valider sans microphone. Cette auto-évaluation sera indiquée dans ton historique.").font(.caption).foregroundStyle(.secondary)
                }
                Section {
                    Text("\(Set(selected.map {"\($0.chapter):\($0.verse)"}).count) versets · \(Set(selected.map(\.page)).count) page(s)").font(.headline)
                    if kind == .learning,assessment == .again {Text("Le passage restera à retravailler et ne sera pas ajouté aux nouveaux acquis.").font(.caption).foregroundStyle(.secondary)}
                    Button {validate()} label:{Text("Enregistrer ma validation")}.buttonStyle(StudyPrimaryButton()).disabled(selected.isEmpty || submitting).accessibilityIdentifier("manual-validation-save")
                }
                if let message {Section {Text(message).foregroundStyle(.red)}}
            }.scrollContentBackground(.hidden).background(Palette.ivory).navigationTitle(kind.rawValue).navigationBarTitleDisplayMode(.inline)
                .toolbar {ToolbarItem(placement:.cancellationAction) {Button("Annuler") {dismiss()}}}
                .task {await store.prepare();guard !loaded else {return};loaded=true;first=page;last=page;if let word=store.words.first(where:{$0.page==page}) {chapter=word.chapter;references=[reference ?? "\(word.chapter):\(word.verse)"]};updateSelection()}
                .task(id:fingerprint) {updateSelection()}
                .onChange(of:first) {_,value in if last<value {last=value}}
        }.tint(Palette.burgundy)
    }
    private func updateSelection() {selected=store.words.filter {word in mode == "Versets" ? references.contains("\(word.chapter):\(word.verse)") : word.page>=first && word.page<=(mode=="Une page" ? first : max(first,last))}}
    private func validate() {
        submitting=true
        do {try store.validateManual(wordIDs:Set(selected.map(\.id)),block:kind.block,assessment:assessment,minutes:minutes,id:validationID);dismiss()}
        catch {message=error.localizedDescription;submitting=false}
    }
}
