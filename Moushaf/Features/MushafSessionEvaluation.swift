import SwiftUI

@MainActor struct MushafSessionEvaluation:View {
    let session:StudySessionDestination
    let seconds:Double
    @Environment(\.dismiss) private var dismiss
    @State private var assessment:ManualAssessment = .fluent
    @State private var saved=false
    @State private var error:String?
    var body:some View {
        NavigationStack {Form {
            Section(session.title) {
                Text(LearningPassage(words:session.words).label)
                Text("\(Set(session.words.map {"\($0.chapter):\($0.verse)"}).count) versets · \(Set(session.words.map(\.page)).count) page(s)")
                Text("Seul le passage prévu pour cette séance sera validé, même si d’autres versets sont visibles sur les pages.").font(.caption).foregroundStyle(.secondary)
            }
            Section("Mon évaluation") {Picker("Évaluation",selection:$assessment) {ForEach(ManualAssessment.allCases) {Text($0.rawValue).tag($0)}}.pickerStyle(.inline)}
            Section {
                Button(saved ? "Validation enregistrée" : session.block == .sabaq ? "Valider mon apprentissage" : "Valider ma révision") {
                    do {try LearningProgramStore.shared.validateManual(wordIDs:session.wordIDs,block:session.block,assessment:assessment,activeSeconds:seconds,id:session.id,scheduled:session.scheduledDate);saved=true}
                    catch {self.error=error.localizedDescription}
                }.disabled(saved).accessibilityIdentifier("study-session-save")
                Text(saved ? "Ton programme et ton bilan ont été actualisés." : "La validation est possible avec ou sans microphone. Elle reflète ton auto-évaluation.").font(.caption).foregroundStyle(.secondary)
                if let error {Text(error).foregroundStyle(.red)}
            }
        }.navigationTitle("Évaluer la séance").navigationBarTitleDisplayMode(.inline).toolbar {Button("Fermer") {dismiss()}}}.tint(Palette.burgundy)
    }
}
