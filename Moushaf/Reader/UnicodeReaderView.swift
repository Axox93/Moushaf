import SwiftUI
import UIKit

@MainActor struct UnicodeReaderView:View {
    var initialPage:Int?=nil
    var initialChapter:Int?=nil
    var initialVerse:Int=1
    var presentedModally=true
    @Environment(\.dismiss) private var dismiss
    @State private var chapter=1
    @State private var targetVerse=1
    @State private var verses:[OfflineVerse]=[]
    @State private var chapterInfo:OfflineChapter?
    @State private var basmalah:String?
    @State private var selected:OfflineVerse?
    @State private var error:String?
    @State private var loading=true
    @State private var scrollToken=0
    @State private var ready=false
    @AppStorage("unicodeTextSize") private var textSize=30.0
    @AppStorage("unicodeLastReference") private var lastReference=""
    @AppStorage("lastPage") private var lastPage=520
    @AppStorage("hasRead") private var hasRead=false
    var body:some View {
        Group {
            if presentedModally { NavigationStack { content } }
            else { content }
        }
        .task {
            guard !ready else { return };ready=true
            do {
                if let initialChapter { chapter=initialChapter;targetVerse=initialVerse }
                else {
                    let anchor=try await OfflineLibrary.shared.pageAnchor(initialPage ?? 1)
                    chapter=anchor.chapter;targetVerse=anchor.verse
                    let saved=lastReference.split(separator:":").compactMap { Int($0) }
                    if hasRead,initialPage==lastPage,saved.count==2 { chapter=saved[0];targetVerse=saved[1] }
                }
                await load()
            } catch { self.error=error.localizedDescription;loading=false }
        }
        .sheet(item:$selected) { verse in
            NavigationStack {
                ScrollView { VStack(alignment:.leading,spacing:20) {
                    Text(verse.text).font(.custom("AmiriQuran-Regular",size:30)).frame(maxWidth:.infinity,alignment:.trailing).multilineTextAlignment(.trailing).textSelection(.enabled)
                    Text("\(chapterInfo?.name ?? "Sourate \(verse.chapter)") · \(verse.id)").font(.headline)
                    NavigationLink { TafsirLibrary(verse:verse.id) } label:{ Label("Consulter les tafsirs français",systemImage:"books.vertical") }.buttonStyle(.borderedProminent)
                    Button("Copier le texte arabe vérifié",systemImage:"doc.on.doc") { UIPasteboard.general.string=verse.text }
                    Text("Texte arabe : Tanzil, version 1.1. Aucune traduction française de verset ni correspondance mot à mot n’est inventée.").font(.caption).foregroundStyle(.secondary)
                }.padding(24) }.navigationTitle(verse.id).toolbar { Button("Fermer") { selected=nil } }
            }.presentationDetents([.medium,.large])
        }
    }
    private var content:some View {
        VStack(spacing:0) {
            if loading { Spacer();ProgressView("Ouverture du Coran…");Spacer() }
            else if let error { ContentUnavailableView("Lecture indisponible",systemImage:"book.closed",description:Text(error)) }
            else {
                ScrollViewReader { proxy in
                    List {
                        Section {
                            Text("Lecture par versets · Tanzil · hors connexion").font(.caption).foregroundStyle(.secondary)
                            if let basmalah {
                                Text(basmalah).font(.custom("AmiriQuran-Regular",size:textSize)).frame(maxWidth:.infinity,alignment:.center).multilineTextAlignment(.center)
                            }
                            ForEach(verses) { verse in
                                VStack(alignment:.trailing,spacing:10) {
                                    Text(displayText(verse)).font(.custom("AmiriQuran-Regular",size:textSize,relativeTo:.title)).lineSpacing(12).multilineTextAlignment(.trailing).frame(maxWidth:.infinity,alignment:.trailing)
                                    HStack { Text(verse.id).font(.caption.monospacedDigit()).foregroundStyle(.secondary);Spacer();Button { select(verse) } label:{ Label("Tafsir et actions",systemImage:"ellipsis.circle") }.font(.caption) }
                                }
                                .padding(.vertical,10).id(verse.verse)
                                .contentShape(Rectangle()).onTapGesture { select(verse) }
                                .accessibilityElement(children:.contain)
                            }
                        }
                        Section { Link("Source et mises à jour Tanzil",destination:URL(string:"https://tanzil.net")!) }
                    }
                    .onAppear { DispatchQueue.main.asyncAfter(deadline:.now()+0.1) { proxy.scrollTo(targetVerse,anchor:.top) } }
                    .onChange(of:scrollToken) { _,_ in DispatchQueue.main.asyncAfter(deadline:.now()+0.1) { proxy.scrollTo(targetVerse,anchor:.top) } }
                }
                HStack {
                    Button { changeChapter(-1) } label:{ Label("Précédente",systemImage:"chevron.left") }.disabled(chapter<=1)
                    Spacer();Text("\(chapter) / 114").font(.caption.monospacedDigit());Spacer()
                    Button { changeChapter(1) } label:{ Label("Suivante",systemImage:"chevron.right") }.disabled(chapter>=114)
                }.font(.caption).padding()
            }
        }
        .navigationTitle(chapterInfo?.name ?? "Le Coran")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if presentedModally { ToolbarItem(placement:.topBarLeading) { Button("Fermer") { dismiss() } } }
            ToolbarItem(placement:.topBarTrailing) { Menu { Button("Agrandir") { textSize=min(54,textSize+2) };Button("Réduire") { textSize=max(22,textSize-2) } } label:{ Image(systemName:"textformat.size") } }
        }
    }
    private func load() async {
        loading=true;error=nil
        do {
            chapterInfo=try await OfflineLibrary.shared.chapters().first { $0.id==chapter }
            verses=try await OfflineLibrary.shared.verses(chapter:chapter)
            basmalah=nil
            if let first=verses.first,let reference=try await OfflineLibrary.shared.verse(chapter:1,verse:1)?.text {
                basmalah=TanzilVerseLayout.basmalahPrefix(firstVerse:first.text,chapter:chapter,reference:reference)
            }
            guard !verses.isEmpty else { throw CorpusError.missing }
            if !verses.contains(where:{$0.verse==targetVerse}) { targetVerse=1 }
            lastReference="\(chapter):\(targetVerse)";hasRead=true
            lastPage=try await OfflineLibrary.shared.pageNumber(chapter:chapter,verse:targetVerse)
            loading=false;scrollToken+=1
        } catch { self.error=error.localizedDescription;loading=false }
    }
    private func displayText(_ verse:OfflineVerse)->String {
        guard verse.verse==1,let basmalah,verse.text.hasPrefix(basmalah+" ") else { return verse.text }
        // Layout separation only: all original characters are still displayed,
        // and the verbatim original remains in SQLite and the bundled source.
        return String(verse.text.dropFirst(basmalah.count+1))
    }
    private func changeChapter(_ offset:Int) { let next=chapter+offset;guard (1...114).contains(next) else { return };chapter=next;targetVerse=1;Task { await load() } }
    private func select(_ verse:OfflineVerse) {
        selected=verse;lastReference=verse.id
        Task { lastPage=(try? await OfflineLibrary.shared.pageNumber(chapter:verse.chapter,verse:verse.verse)) ?? lastPage }
    }
}
