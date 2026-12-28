import SwiftUI
import SwiftData

@MainActor struct TafsirNoteEditor:View {
    let reference:String
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var note=""
    @State private var existingID:UUID?
    @State private var page:Int?
    @State private var wordID:String?
    @State private var error:String?
    var body:some View {
        NavigationStack { Form {
            Section("Verset \(reference)") { TextEditor(text:$note).frame(minHeight:200).accessibilityLabel("Ma note personnelle") }
            Text("La note est conservée dans Mes annotations, indépendamment du surlignage.").font(.caption).foregroundStyle(.secondary)
            if let error { Text(error).foregroundStyle(.red) }
        }.navigationTitle("Ma note").toolbar {
            ToolbarItem(placement:.cancellationAction) { Button("Annuler") { dismiss() } }
            ToolbarItem(placement:.confirmationAction) { Button("Enregistrer") { save() }.disabled(wordID==nil) }
        }.task {
            let parts=reference.split(separator:":").compactMap {Int($0)}
            guard parts.count==2 else { return }
            do {
                let page=try await CorpusRepository.shared.pageForReference(chapter:parts[0],verse:parts[1]);self.page=page
                let source=try await CorpusRepository.shared.page(page);wordID=source.words.first {$0.verseKey==reference}?.id
                if let item=try context.fetch(FetchDescriptor<Annotation>(sortBy:[SortDescriptor(\.modified,order:.reverse)])).first(where:{$0.startID.hasPrefix(reference+":") && !$0.note.isEmpty}) { existingID=item.id;note=item.note }
            } catch { self.error=error.localizedDescription }
        } }
    }
    private func save() {
        guard let page,let wordID else { return }
        do {
            if let id=existingID,let item=try context.fetch(FetchDescriptor<Annotation>()).first(where:{$0.id==id}) { item.note=note;item.modified=Date() }
            else { let item=Annotation(startID:wordID,endID:wordID,page:page,note:note,category:4,review:false);item.highlighted=false;context.insert(item) }
            try context.save();dismiss()
        } catch { context.rollback();self.error=error.localizedDescription }
    }
}
