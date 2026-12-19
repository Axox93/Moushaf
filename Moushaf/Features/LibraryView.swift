import SwiftUI
import SwiftData

@MainActor struct LibraryView:View {
    let open:(Int)->Void
    let openReference:(Int,Int)->Void
    let openPosition:(Int,String?)->Void
    @Query(sort:\Bookmark.created,order:.reverse) private var bookmarks:[Bookmark]
    @State private var history=ReadingHistoryStore.shared
    @State private var catalog:QuranNavigation?
    @State private var matches:[OfflineVerse]=[]
    @State private var search=""
    @State private var section=0
    @State private var ascending=true
    @State private var error:String?
    private let inset:CGFloat=18
    private var query:String { search.trimmingCharacters(in:.whitespacesAndNewlines) }
    private var chapters:[NavigationChapter] {
        let all=catalog?.chapters ?? []
        let filtered=query.isEmpty ? all : all.filter { $0.name.localizedStandardContains(query) || $0.frenchName.localizedStandardContains(query) || $0.arabicName.contains(query) || String($0.id)==query }
        return ascending ? filtered : Array(filtered.reversed())
    }
    var body:some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment:.leading,spacing:0,pinnedViews:[.sectionHeaders]) {
                    searchField.padding(.horizontal,inset).padding(.bottom,20)
                    if query.isEmpty { resumeSection.padding(.bottom,20) }
                    Section {
                        if !query.isEmpty { searchResults }
                        else if section==0 { suraList }
                        else if section==1 { divisionList }
                        else { favoritesList }
                    } header:{ tabs }
                    if let error { Text(error).font(.footnote).foregroundStyle(.red).padding(inset) }
                    Color.clear.frame(height:20)
                }
            }
            .background(Palette.ivory)
            .navigationTitle("Coran").navigationBarTitleDisplayMode(.inline)
            .task { do { catalog=try QuranNavigation.bundled() } catch { self.error=error.localizedDescription } }
            .task(id:search) {
                do {
                    try await Task.sleep(for:.milliseconds(250))
                    let found=try await OfflineLibrary.shared.searchVerses(query)
                    guard !Task.isCancelled else { return };matches=found
                } catch is CancellationError {} catch { self.error=error.localizedDescription }
            }
        }
    }
    private var searchField:some View {
        HStack(spacing:10) {
            Image(systemName:"magnifyingglass").foregroundStyle(.secondary)
            TextField("Mot, sens, sourate, page ou 71:15",text:$search).font(.subheadline).autocorrectionDisabled().textInputAutocapitalization(.never)
            if !search.isEmpty { Button { search="" } label:{ Image(systemName:"xmark.circle.fill").foregroundStyle(.secondary) }.accessibilityLabel("Effacer la recherche") }
        }.padding(13).background(Color.primary.opacity(0.045),in:RoundedRectangle(cornerRadius:13))
    }
    private var resumeSection:some View {
        VStack(alignment:.leading,spacing:12) {
            Text("Reprendre").font(.title3.bold()).padding(.horizontal,inset)
            if history.positions.isEmpty {
                Text("Tes trois derniÃ¨res lectures apparaÃ®tront ici.").font(.subheadline).foregroundStyle(.secondary).padding(.horizontal,inset).padding(.vertical,10)
            } else {
                ScrollView(.horizontal,showsIndicators:false) {
                    HStack(spacing:12) {
                        ForEach(Array(history.positions.enumerated()),id:\.element.id) { index,position in
                            Button { openPosition(position.page,position.reference) } label:{
                                VStack(alignment:.leading,spacing:9) {
                                    HStack { Text(catalog?.chapter(position.chapter)?.name ?? ChapterNames.name(position.chapter)).font(.subheadline.bold()).lineLimit(1);Spacer(minLength:8);Image(systemName:"arrow.up.right").font(.caption.bold()).foregroundStyle(index==0 ? Palette.gold : .secondary) }
                                    Text("\(position.reference) Â· Page \(position.page)").font(.caption).foregroundStyle(index==0 ? Palette.ivory.opacity(0.85) : .secondary)
                                }.padding(14).frame(width:148,alignment:.leading).background(index==0 ? Palette.burgundy : Color.white.opacity(0.65),in:RoundedRectangle(cornerRadius:18)).foregroundStyle(index==0 ? .white : Palette.burgundy)
                            }.buttonStyle(.plain).accessibilityLabel("Reprendre \(position.reference), page \(position.page)").contextMenu { Button("Retirer de Reprendre",role:.destructive) { history.remove(position.id) } }
                        }
                    }.padding(.horizontal,inset)
                }
            }
        }
    }
    private var tabs:some View {
        HStack(spacing:0) {
            ForEach(Array(["Sourates","Juz et hizb","Favoris"].enumerated()),id:\.offset) { index,label in
                Button { section=index } label:{
                    VStack(spacing:14) {
                        Text(label).font(.subheadline.weight(section==index ? .bold : .regular)).foregroundStyle(section==index ? Palette.burgundy : .secondary)
                        Rectangle().fill(section==index ? Palette.burgundy : Color.clear).frame(height:2)
                    }.frame(maxWidth:.infinity).padding(.top,12)
                }.buttonStyle(.plain).accessibilityAddTraits(section==index ? .isSelected : [])
            }
        }.background(Palette.ivory).overlay(alignment:.bottom) { Divider() }.padding(.horizontal,inset)
    }
    private var suraList:some View {
        VStack(spacing:0) {
            HStack {
                Button { ascending.toggle() } label:{ Label(ascending ? "Croissant" : "DÃ©croissant",systemImage:ascending ? "arrow.up" : "arrow.down") }
                Spacer();Text("114 sourates")
            }.font(.caption).foregroundStyle(.secondary).padding(.horizontal,inset+6).padding(.vertical,16)
            ForEach(chapters) { chapter in chapterRow(chapter) }
        }
    }
    private func chapterRow(_ chapter:NavigationChapter)->some View {
        let current=history.positions.first?.chapter==chapter.id
        return Button { openReference(chapter.id,1) } label:{
            HStack(spacing:12) {
                Text("\(chapter.id)").font(.body.monospacedDigit()).frame(width:39,height:39).overlay { Circle().stroke(current ? Palette.burgundy : Color.primary.opacity(0.10),lineWidth:current ? 2 : 1.5) }
                VStack(alignment:.leading,spacing:6) { Text(chapter.name).font(.subheadline.bold());Text("\(chapter.frenchName) Â· \(chapter.verseCount) versets").font(.caption).foregroundStyle(.secondary).lineLimit(2) }
                Spacer(minLength:10)
                Text(chapter.arabicName).font(.custom("AmiriQuran-Regular",size:23)).lineLimit(1)
            }.padding(.horizontal,12).padding(.vertical,13).frame(maxWidth:.infinity,alignment:.leading).background(current ? Color(red:1,green:0.92,blue:0.89) : .clear,in:RoundedRectangle(cornerRadius:18)).foregroundStyle(Palette.burgundy)
        }.buttonStyle(.plain).padding(.horizontal,12)
    }
    private var divisionList:some View {
        LazyVStack(alignment:.leading,spacing:0) {
            ForEach(catalog?.juzs ?? []) { juz in
                VStack(alignment:.leading,spacing:12) {
                    Text("Juz \(juz.number)").font(.subheadline.bold())
                    HStack(spacing:10) {
                        ForEach((catalog?.hizbs ?? []).filter { ($0.number+1)/2==juz.number }) { hizb in
                            Button { openReference(hizb.chapter,hizb.verse) } label:{
                                VStack(alignment:.leading,spacing:6) {
                                    Text("Hizb \(hizb.number) Â· p. \(hizb.page)").font(.subheadline.bold())
                                    Text("\(catalog?.chapter(hizb.chapter)?.name ?? "") \(hizb.verse)").font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                }.padding(12).frame(maxWidth:.infinity,alignment:.leading).background(Color.primary.opacity(0.035),in:RoundedRectangle(cornerRadius:13))
                            }.buttonStyle(.plain)
                        }
                    }
                }.padding(.vertical,19)
                Divider()
            }
        }.padding(.horizontal,inset).foregroundStyle(Palette.burgundy)
    }
    private var favoritesList:some View {
        VStack(alignment:.leading,spacing:0) {
            if bookmarks.isEmpty { ContentUnavailableView("Aucun favori",systemImage:"bookmark",description:Text("Utilise le marque-page dans le lecteur pour retrouver tes passages ici.")).padding(.top,24) }
            ForEach(bookmarks) { bookmark in
                Button {
                    let parts=bookmark.wordID?.split(separator:":").compactMap { Int($0) } ?? []
                    if parts.count>=2 { openPosition(bookmark.page,"\(parts[0]):\(parts[1])") } else { open(bookmark.page) }
                } label:{ HStack { Image(systemName:"bookmark.fill");Text("Page \(bookmark.page)");Spacer();if let word=bookmark.wordID { Text(word.split(separator:":").prefix(2).joined(separator:":")).font(.caption) };Image(systemName:"chevron.right") }.padding(18) }.buttonStyle(.plain)
                Divider()
            }
        }.padding(.horizontal,inset).foregroundStyle(Palette.burgundy)
    }
    private var searchResults:some View {
        VStack(alignment:.leading,spacing:10) {
            if let page=Int(query),(1...604).contains(page) { Button { open(page) } label:{ Label("Ouvrir la page \(page)",systemImage:"book.pages").font(.headline).padding(18) } }
            ForEach(chapters) { chapter in chapterRow(chapter) }
            ForEach(matches) { verse in
                Button { openReference(verse.chapter,verse.verse) } label:{ VStack(alignment:.leading,spacing:8) { Text(verse.id).font(.caption.monospacedDigit());Text(verse.text).font(.custom("AmiriQuran-Regular",size:25)).frame(maxWidth:.infinity,alignment:.trailing).multilineTextAlignment(.trailing) }.padding(18) }.buttonStyle(.plain)
                Divider().padding(.horizontal,inset)
            }
            if chapters.isEmpty && matches.isEmpty && Int(query)==nil { Text("Aucun rÃ©sultat.").foregroundStyle(.secondary).padding(inset) }
        }.foregroundStyle(Palette.burgundy)
    }
}
