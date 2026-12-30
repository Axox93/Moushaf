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
    var embedded=false
    @AppStorage("tafsirTextSize") private var fontSize=17.0
    @State private var books:[OfflineBook]=[]
    @State private var error:String?
    @AppStorage("tafsir-preferred-author.v1") private var author=42
    private var parts:[Int] { reference.split(separator:":").compactMap { Int($0) } }
    private var book:OfflineBook? { books.first {$0.id==author} ?? books.first }
    var body:some View {
        VStack(spacing:0) {
            if !embedded { HStack {
                Button { dismiss() } label:{ Image(systemName:"chevron.left").frame(width:44,height:44).background(.background,in:Circle()) }.accessibilityLabel("Revenir au moushaf")
                Spacer();Text("\(ChapterNames.name(parts.first ?? 1)) · \(parts.last ?? 1)").font(.headline);Spacer();Color.clear.frame(width:44,height:44)
            }.padding(.horizontal,16) }
            HStack {
                Menu {
                    Button("As-Sa’di · hors connexion") {author=42}
                    Button("Ibn Kathir · Tafsir.be · hors connexion") {author=IbnKathirFR.id}
                    Button("Ibn Kathir · édition française importée") {author=ImportedTafsirStore.authorID}
                } label:{Label((author==IbnKathirFR.id ? "Ibn Kathir · Tafsir.be" : author==ImportedTafsirStore.authorID ? "Ibn Kathir" : book?.author ?? "As-Sa’di")+" · français",systemImage:"book").font(.subheadline.bold())}.accessibilityIdentifier("tafsir-author-menu")
                Spacer()
                if !embedded {
                Button { adjacent(-1) } label:{ Image(systemName:"chevron.left").frame(width:44,height:44) }.accessibilityLabel("Verset précédent")
                Button { adjacent(1) } label:{ Image(systemName:"chevron.right").frame(width:44,height:44) }.accessibilityLabel("Verset suivant")
                }
            }.padding(.horizontal,18)
            HStack(spacing:18){
                Button("A−"){fontSize=max(13,fontSize-1)}
                Button("Réinitialiser"){fontSize=17}.font(.caption)
                Button("A+"){fontSize=min(32,fontSize+1)}
            }.buttonStyle(.borderless).padding(.vertical,6)
            Divider()
            if author==IbnKathirFR.id,parts.count==2 {IbnKathirReading(chapter:parts[0],verse:parts[1]).id(reference)}
            else if author==ImportedTafsirStore.authorID {ImportedTafsirView(reference:reference)}
            else if let book { NavigationStack { TafsirPageView(book:book,selectedVerse:reference) }.id("\(book.id)-\(reference)") }
            else if let error { ContentUnavailableView("Commentaire indisponible pour ce passage",systemImage:"book.closed",description:Text(error)) }
            else { Spacer();ProgressView();Spacer() }
        }.tint(Palette.burgundy).task {
            if let initialAuthor {author=initialAuthor}
            if author != ImportedTafsirStore.authorID && author != IbnKathirFR.id {author=42}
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

struct IbnKathirFR:Decodable {
    static let id=10002
    struct Passage:Decodable {
        let start:Int
        let end:Int
        let paragraphs:[String]
    }
    let chapter:Int
    let intro:[String]
    let passages:[Passage]
    static func load(_ chapter:Int)throws->Self {
        guard let url=Bundle.main.url(forResource:String(format:"%03d",chapter),withExtension:"json",subdirectory:"Library/IbnKathirFR") else {throw CorpusError.missing}
        return try JSONDecoder().decode(Self.self,from:Data(contentsOf:url))
    }
}
private struct IbnKathirReading:View {
    let chapter:Int
    let verse:Int
    @State private var book:IbnKathirFR?
    @State private var failed=false
    @AppStorage("tafsirTextSize") private var size=17.0
    var body:some View {
        ScrollView {
            LazyVStack(alignment:.leading,spacing:15) {
                if let book {
                    ForEach(book.passages.indices.filter {book.passages[$0].start<=verse && verse<=book.passages[$0].end},id:\.self) {i in
                        let passage=book.passages[i]
                        Text(passage.start==passage.end ? "Verset \(verse)" : "Versets \(passage.start) à \(passage.end)").font(.headline).foregroundStyle(Palette.burgundy)
                        paragraphs(passage.paragraphs)
                    }
                    if !book.intro.isEmpty {DisclosureGroup("Introduction à la sourate") {paragraphs(book.intro)}}
                    Text("Tafsir Ibn Kathir · édition abrégée en français · Tafsir.be").font(.caption).foregroundStyle(.secondary)
                } else if failed {Text("Passage indisponible")} else {ProgressView()}
            }.padding()
        }.task {
            do {let c=chapter;book=try await Task.detached {try IbnKathirFR.load(c)}.value}
            catch {failed=true}
        }
    }
    private func paragraphs(_ lines:[String])->some View {
        ForEach(lines.indices,id:\.self) {i in Text(lines[i]).font(.system(size:size)).lineSpacing(5).textSelection(.enabled)}
    }
}
