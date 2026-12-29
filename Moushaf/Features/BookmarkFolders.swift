import SwiftUI
import SwiftData

struct BookmarkTarget:Identifiable {
    let id=UUID()
    let page:Int
    let word:String?
    var existing:Bookmark?=nil
}
private let folderColors:[Color]=[.blue,.green,.purple,.pink,.orange,.teal,.red]
private func shade(_ n:Int)->Color {folderColors.indices.contains(n) ? folderColors[n]:.gray}
private struct FolderFields:View {
    @Binding var name:String
    @Binding var color:Int
    var body:some View {
        TextField("Nom du dossier",text:$name)
        HStack {ForEach(folderColors.indices,id:\.self){i in
            Button {color=i} label:{Circle().fill(shade(i)).frame(height:28).overlay{if color==i {Image(systemName:"checkmark").foregroundStyle(.white)}}}.buttonStyle(.plain)
        }}
    }
}
struct BookmarkChooser:View {
    let target:BookmarkTarget
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query private var marks:[Bookmark]
    @Query private var folders:[BookmarkCollection]
    @AppStorage("favoriteMarks") private var stars=""
    @State private var selected:UUID?
    @State private var favorite=false
    @State private var name=""
    @State private var color=0
    @State private var creating=false
    @State private var error=""
    private var current:Bookmark? {target.existing ?? marks.first {$0.page==target.page && $0.wordID==target.word}}
    var body:some View {
        NavigationStack {
            Form {
                Section("Page \(target.page) · \(target.word ?? "Page entière")"){
                    Toggle("Favori",isOn:$favorite)
                    if !creating {
                        Button {selected=nil} label:{Label("Sans dossier",systemImage:selected==nil ? "checkmark.circle.fill":"circle")}
                        ForEach(folders){f in Button {selected=f.id} label:{Label(f.name,systemImage:selected==f.id ? "checkmark.circle.fill":"folder.fill").foregroundStyle(shade(f.color))}}
                    }
                    Toggle("Créer un dossier",isOn:$creating)
                    if creating {FolderFields(name:$name,color:$color)}
                }
                if current != nil {Button("Supprimer le signet",role:.destructive){save(remove:true)}}
                if !error.isEmpty {Text(error).foregroundStyle(.red)}
            }.navigationTitle("Classer le signet").navigationBarTitleDisplayMode(.inline)
            .toolbar {ToolbarItem(placement:.cancellationAction){Button("Fermer"){dismiss()}}
                ToolbarItem(placement:.confirmationAction){Button("Enregistrer"){save(remove:false)}.disabled(creating && name.trimmingCharacters(in:.whitespaces).isEmpty)}}
            .onAppear {
                if folders.isEmpty {
                    for (i,title) in ["Lecture du soir","Apprentissage","Versets à méditer"].enumerated(){context.insert(BookmarkCollection(name:title,color:i))}
                    do {try context.save()} catch {context.rollback();self.error=error.localizedDescription}
                }
                if let m=current {selected=m.collectionID;favorite=stars.contains(m.id.uuidString)}
            }
        }.tint(Palette.burgundy)
    }
    private func save(remove:Bool){
        let mark=current ?? Bookmark(page:target.page,wordID:target.word)
        let key=mark.id.uuidString
        if remove {context.delete(mark)} else {
            if current==nil {context.insert(mark)}
            if creating {let f=BookmarkCollection(name:name,color:color);context.insert(f);selected=f.id}
            mark.collectionID=selected
        }
        do {try context.save();stars=stars.replacingOccurrences(of:key,with:"")+((favorite && !remove) ? key:"");dismiss()}
        catch {context.rollback();self.error=error.localizedDescription}
    }
}
struct BookmarksView:View {
    let open:(Int)->Void
    var openPosition:((Int,String?)->Void)?=nil
    @Environment(\.modelContext) private var context
    @Query(sort:\Bookmark.created,order:.reverse) private var marks:[Bookmark]
    @Query private var folders:[BookmarkCollection]
    @AppStorage("favoriteMarks") private var stars=""
    @State private var tab=0
    @State private var search=""
    @State private var target:BookmarkTarget?
    @State private var edit:BookmarkCollection?
    @State private var name=""
    @State private var color=0
    @State private var editor=false
    @State private var error=""
    private func go(_ p:Int,_ w:String?){if let openPosition {openPosition(p,w)} else {open(p)}}
    private func title(_ p:Int,_ w:String?)->String {
        let a=w?.split(separator:":").compactMap{Int($0)} ?? []
        let first=LearningProgramStore.shared.words.first{$0.page==p}
        return "\(ChapterNames.name(a.first ?? first?.chapter ?? 1)) · Verset \(a.count>1 ? a[1]:first?.verse ?? 1) · p. \(p)"
    }
    private func rows(_ list:[Bookmark])->some View {
        ForEach(list){m in
            let label=title(m.page,m.wordID)
            if search.isEmpty || label.localizedStandardContains(search) || m.wordID?.contains(search)==true {
                HStack {
                    Button {go(m.page,m.wordID)} label:{VStack(alignment:.leading){Text(label).bold();Text(m.created.formatted()).font(.caption).foregroundStyle(.secondary)}}
                    Spacer()
                    Button {target=BookmarkTarget(page:m.page,word:m.wordID,existing:m)} label:{Image(systemName:"ellipsis.circle").padding(5)}
                }.buttonStyle(.borderless)
            }
        }
    }
    var body:some View {
        NavigationStack {
            List {
                Picker("Signets",selection:$tab){Text("Favoris").tag(0);Text("Dossiers").tag(1);Text("Historique").tag(2)}.pickerStyle(.segmented)
                if tab==2 {
                    ForEach(ReadingHistoryStore.shared.positions){p in
                        let label=title(p.page,p.reference)
                        if search.isEmpty || label.localizedStandardContains(search) {
                            Button {go(p.page,p.wordID ?? p.reference)} label:{VStack(alignment:.leading){Text(label);Text(p.updatedAt.formatted()).font(.caption)}}
                        }
                    }
                } else if tab==1 {
                    Button("Créer un dossier",systemImage:"folder.badge.plus"){edit=nil;name="";color=0;editor=true}
                    ForEach(folders){f in
                        DisclosureGroup {
                            Button("Modifier"){edit=f;name=f.name;color=f.color;editor=true}
                            rows(marks.filter{$0.collectionID==f.id})
                        } label:{Label(f.name,systemImage:"folder.fill").foregroundStyle(shade(f.color))}
                    }
                    Section("Sans dossier"){rows(marks.filter{m in !folders.contains{$0.id==m.collectionID}})}
                } else {
                    Section("Favoris"){rows(marks.filter{stars.contains($0.id.uuidString)})}
                    Section("Autres signets"){rows(marks.filter{!stars.contains($0.id.uuidString)})}
                }
                NavigationLink("Mes annotations"){NotesView(reviewOnly:false,open:open,openPosition:openPosition)}
            }.font(.subheadline).navigationTitle("Mes signets").searchable(text:$search)
            .sheet(item:$target){BookmarkChooser(target:$0)}
            .sheet(isPresented:$editor){Form {
                FolderFields(name:$name,color:$color)
                Button("Enregistrer"){
                    if let edit {edit.name=name;edit.color=color} else {context.insert(BookmarkCollection(name:name,color:color))}
                    do {try context.save();editor=false} catch {context.rollback();self.error=error.localizedDescription}
                }.disabled(name.isEmpty)
                Text(error)
            }.presentationDetents([.medium])}
        }.tint(Palette.burgundy)
    }
}
