import SwiftUI

struct TafsirDestination:Identifiable {
    let reference:String
    var author:Int?=nil
    var id:String { "\(author ?? 0)-\(reference)" }
}

@MainActor struct UnifiedTafsirReader:View {
    @Environment(\.dismiss) private var dismiss
    @State var reference:String
    var initialAuthor:Int?=nil
    @State private var books:[OfflineBook]=[]
    @State private var error:String?
    @AppStorage("tafsir-preferred-author.v1") private var author=42
    private var parts:[Int] { reference.split(separator:":").compactMap { Int($0) } }
    private var book:OfflineBook? { books.first {$0.id==author} ?? books.first }
    var body:some View {
        VStack(spacing:0) {
            HStack {
                Button { dismiss() } label:{ Image(systemName:"chevron.left").frame(width:44,height:44).background(.background,in:Circle()) }.accessibilityLabel("Revenir au moushaf")
                Spacer();Text("\(ChapterNames.name(parts.first ?? 1)) · \(parts.last ?? 1)").font(.headline);Spacer();Color.clear.frame(width:44,height:44)
            }.padding(.horizontal,16)
            HStack {
                Menu {
                    Button("As-Sa’di · hors connexion") {author=42}
                    Button("Ibn Kathir · édition française importée") {author=ImportedTafsirStore.authorID}
                } label:{Label((author==ImportedTafsirStore.authorID ? "Ibn Kathir" : book?.author ?? "As-Sa’di")+" · français",systemImage:"book").font(.subheadline.bold())}.accessibilityIdentifier("tafsir-author-menu")
                Spacer()
                Button { adjacent(-1) } label:{ Image(systemName:"chevron.left").frame(width:44,height:44) }.accessibilityLabel("Verset précédent")
                Button { adjacent(1) } label:{ Image(systemName:"chevron.right").frame(width:44,height:44) }.accessibilityLabel("Verset suivant")
            }.padding(.horizontal,18)
            Divider()
            if author==ImportedTafsirStore.authorID {ImportedTafsirView(reference:reference)}
            else if let book { NavigationStack { TafsirPageView(book:book,selectedVerse:reference) }.id("\(book.id)-\(reference)") }
            else if let error { ContentUnavailableView("Commentaire indisponible pour ce passage",systemImage:"book.closed",description:Text(error)) }
            else { Spacer();ProgressView();Spacer() }
        }.tint(Palette.burgundy).task {
            if let initialAuthor {author=initialAuthor}
            if author != ImportedTafsirStore.authorID {author=42}
            do { books=try await OfflineLibrary.shared.books().sorted { rank($0.id)<rank($1.id) } } catch { self.error=error.localizedDescription }
        }
    }
    private func rank(_ id:Int)->Int { id==42 ? 0 : id==7798 ? 1 : 2 }
    private func adjacent(_ step:Int) {
        guard parts.count==2,let navigation=try? QuranNavigation.bundled() else { return }
        var c=parts[0],v=parts[1]+step
        if v<1 { c-=1;guard let chapter=navigation.chapter(c) else { return };v=chapter.verseCount }
        if let chapter=navigation.chapter(c),v>chapter.verseCount { c+=1;v=1 }
        guard let chapter=navigation.chapter(c),(1...chapter.verseCount).contains(v) else { return }
        reference="\(c):\(v)"
    }
}
