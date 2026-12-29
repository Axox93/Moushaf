import SwiftUI
import SwiftData

@MainActor struct LibraryView:View {
    let open:(Int)->Void
    let openReference:(Int,Int)->Void
    let openPosition:(Int,String?)->Void
    var modal=false
    var openStudy:((StudySessionDestination)->Void)?=nil
    @Environment(\.dismiss) private var dismiss
    @State private var scope=0
    @State private var allHistory=false
    @State private var mastered=Set<Int>()
    @State private var learning=LearningProgramStore.shared
    @Query(sort:\Bookmark.created,order:.reverse) private var bookmarks:[Bookmark]
    @State private var history=ReadingHistoryStore.shared
    @State private var catalog:QuranNavigation?
    @State private var matches:[OfflineVerse]=[]
    @State private var search=""
    @State private var section=0
    @State private var ascending=true
    @State private var sort="Croissant"
    @State private var preciseChapter:NavigationChapter?
    @State private var preciseVerse="1"
    @State private var error:String?
    private let inset:CGFloat=18
    private var query:String { search.trimmingCharacters(in:.whitespacesAndNewlines) }
    private var chapters:[NavigationChapter] {
        guard scope<2 || query.isEmpty else {return []}
        let all=catalog?.chapters ?? []
        let filtered=query.isEmpty ? all : all.filter { $0.name.localizedStandardContains(query) || $0.frenchName.localizedStandardContains(query) || $0.arabicName.contains(query) || String($0.id)==query }
        switch sort {
        case "Décroissant":return Array(filtered.reversed())
        case "Alphabétique":return filtered.sorted {$0.name.localizedStandardCompare($1.name) == .orderedAscending}
        case "Récent":return filtered.sorted { a,b in (history.positions.firstIndex {$0.chapter==a.id} ?? 999)<(history.positions.firstIndex {$0.chapter==b.id} ?? 999) }
        default:return filtered
        }
    }
    var body:some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment:.leading,spacing:0,pinnedViews:[.sectionHeaders]) {
                    header
                    searchField.padding(.horizontal,inset)
                    filters

                    if query.isEmpty {
                        resumeSection.padding(.bottom,9)
                        if let openStudy {StudyStrip(store:learning,open:openStudy).padding(.horizontal,inset)} else {QuranDailyLinks(store:learning,open:open).padding(.horizontal,inset)}
                    }
                    Section {
                        if !query.isEmpty { searchResults }
                        else if section==0 { suraList }
                        else if section==1 { divisionList }
                        else if section==2 {pagesGrid} else { favoritesList }
                    } header:{ tabs }
                    if let error { Text(error).font(.footnote).foregroundStyle(.red).padding(inset) }
                    Color.clear.frame(height:20)
                }
            }
            .background(Palette.ivory)
            .toolbar(.hidden,for:.navigationBar)
            .tint(Palette.burgundy)
            .sheet(isPresented:$allHistory){
                NavigationStack {
                    ReadingTimeline {p,id in allHistory=false;openPosition(p,id)}
                        .navigationTitle("Historique de lecture").navigationBarTitleDisplayMode(.inline)
                        .toolbar{Button("Fermer"){allHistory=false}}
                }.tint(Palette.burgundy)
            }
            .task(id:learning.revision) {
                await learning.prepare()
                let known=learning.learned
                mastered=Set(Dictionary(grouping:learning.words,by:{$0.chapter}).compactMap {entry in
                    entry.value.allSatisfy {known.contains($0.id)} ? entry.key : nil
                })
            }
            .task { do { catalog=try QuranNavigation.bundled() } catch { self.error=error.localizedDescription } }
            .task(id:String(scope)+search) {
                do {
                    try await Task.sleep(for:.milliseconds(250))
                    var found:[OfflineVerse]=[]
                    if scope==0 || scope==2 {found=try await OfflineLibrary.shared.searchVerses(query)}
                    if (scope==0 || scope==3),query.count>=2,let edition=FrenchTranslation.edition {
                        let refs=edition.verses.filter {$0.value.localizedStandardContains(query)}.keys.sorted().prefix(40)
                        for ref in refs where !found.contains(where:{$0.id==ref}) {
                            let parts=ref.split(separator:":").compactMap {Int($0)}
                            if parts.count==2,let verse=try await OfflineLibrary.shared.verse(chapter:parts[0],verse:parts[1]) { found.append(verse) }
                        }
                    }
                    guard !Task.isCancelled else { return };matches=found
                } catch is CancellationError {} catch { self.error=error.localizedDescription }
            }
            .sheet(item:$preciseChapter) { chapter in NavigationStack { Form { TextField("Verset de 1 à \(chapter.verseCount)",text:$preciseVerse).keyboardType(.numberPad);Button("Ouvrir") { if let verse=Int(preciseVerse),(1...chapter.verseCount).contains(verse) { preciseChapter=nil;openReference(chapter.id,verse) } } }.navigationTitle(chapter.name).toolbar { Button("Fermer") { preciseChapter=nil } } }.presentationDetents([.height(260)]) }
        }
    }
    private var header:some View {
        ZStack {
            SunsetMosque(hour:14,preview:Palette.burgundy).scaleEffect(x:-1,y:1).opacity(0.25).frame(height:58).clipped().allowsHitTesting(false)
            Text("Coran").font(.system(.title2,design:.serif).bold())
            if modal {
                HStack {Spacer();Button {dismiss()} label:{Image(systemName:"xmark").frame(width:36,height:36).background(Palette.surface,in:Circle())}.accessibilityLabel("Revenir à la lecture")}.padding(.horizontal,15)
            }
        }.foregroundStyle(Palette.burgundy)
    }
    private var filters:some View {
        HStack(spacing:5) {
            ForEach(0..<4,id:\.self) {n in
                Button {scope=n} label:{
                    HStack(spacing:3) {
                        Image(systemName:["square.grid.2x2.fill","book","doc.text","character.book.closed"][n])
                        Text(["Tout","Sourate","Verset","Traduction"][n])
                    }.font(.system(size:12,weight:.medium)).lineLimit(1).minimumScaleFactor(0.76)
                        .padding(.horizontal,8).frame(height:33)
                        .background(scope==n ? Palette.burgundy.opacity(0.13) : Palette.surface,in:Capsule())
                }.accessibilityAddTraits(scope==n ? .isSelected : [])
            }
        }.frame(maxWidth:.infinity).padding(.vertical,10)
    }
    private var pagesGrid:some View {
        LazyVGrid(columns:[GridItem(.adaptive(minimum:48))],spacing:8) {
            ForEach(1...604,id:\.self) {page in
                Button {open(page)} label:{Text(String(page)).font(.subheadline.monospacedDigit()).frame(maxWidth:.infinity,minHeight:44).background(history.positions.first?.page==page ? Palette.burgundy.opacity(0.13) : Palette.surface,in:RoundedRectangle(cornerRadius:10))}.accessibilityLabel("Page \(page)")
            }
        }.padding(inset)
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
            HStack {
                Text("Lectures récentes").font(.headline)
                Spacer()
                if !history.positions.isEmpty {Button("Tout voir") {allHistory=true}.font(.caption.bold())}
            }.foregroundStyle(Palette.burgundy).padding(.horizontal,inset)
            if history.positions.isEmpty {
                Text("Tes vingt dernières lectures apparaîtront ici.").font(.subheadline).foregroundStyle(.secondary).padding(.horizontal,inset).padding(.vertical,10)
            } else {
                ScrollView(.horizontal,showsIndicators:false) {
                    HStack(spacing:12) {
                        ForEach(Array(history.positions.prefix(3).enumerated()),id:\.element.id) { index,position in
                            Button { openPosition(position.page,position.wordID ?? position.reference) } label:{
                                VStack(alignment:.leading,spacing:9) {
                                    HStack { Text(catalog?.chapter(position.chapter)?.name ?? ChapterNames.name(position.chapter)).font(.subheadline.bold()).lineLimit(1);Spacer(minLength:8);Image(systemName:"arrow.up.right").font(.caption.bold()).foregroundStyle(index==0 ? Palette.gold : .secondary) }
                                    Text("\(position.reference) · Page \(position.page)").font(.caption).foregroundStyle(index==0 ? Color.white.opacity(0.85) : .secondary)
                                }.padding(9).frame(width:136,alignment:.leading).background(index==0 ? Palette.brand : Palette.surface,in:RoundedRectangle(cornerRadius:18)).foregroundStyle(index==0 ? .white : Palette.burgundy)
                            }.buttonStyle(.plain).accessibilityLabel("Reprendre \(position.reference), page \(position.page)").contextMenu { Button("Retirer des lectures récentes",role:.destructive) { history.remove(position.id) } }
                        }
                    }.padding(.horizontal,inset)
                }
            }
        }
    }
    private var tabs:some View {
        HStack(spacing:0) {
            ForEach(Array(["Sourates","Juz et Hizb","Pages","Favoris"].enumerated()),id:\.offset) { index,label in
                Button { section=index } label:{
                    VStack(spacing:8) {
                        HStack(spacing:3) {
                            Image(systemName:["book","square.3.layers.3d","doc.text","bookmark"][index])
                            Text(label)
                        }.lineLimit(1).minimumScaleFactor(0.7).font(.system(size:12,weight:section==index ? .bold : .medium)).foregroundStyle(section==index ? Palette.burgundy : .secondary)
                        Rectangle().fill(section==index ? Palette.burgundy : Color.clear).frame(height:2)
                    }.frame(maxWidth:.infinity).padding(.top,12)
                }.buttonStyle(.plain).accessibilityAddTraits(section==index ? .isSelected : [])
            }
        }.background(Palette.ivory).overlay(alignment:.bottom) { Divider() }.padding(.horizontal,inset)
    }
    private var suraList:some View {
        VStack(spacing:0) {
            HStack {
                Menu { ForEach(["Croissant","Décroissant","Alphabétique","Récent"],id:\.self) { value in Button(value) { sort=value } } } label:{ Label(sort,systemImage:"arrow.up.arrow.down") }
                Spacer();Text("114 sourates")
            }.font(.caption).foregroundStyle(.secondary).padding(.horizontal,inset+6).padding(.vertical,10)
            ForEach(chapters) { chapter in chapterRow(chapter) }
        }
    }
    private func chapterRow(_ chapter:NavigationChapter)->some View {
        let current=history.positions.first?.chapter==chapter.id
        return Button { openReference(chapter.id,1) } label:{
            HStack(spacing:12) {
                ZStack {
                    SuraRosette().fill(current ? Palette.brand : Palette.surface)
                    SuraRosette().stroke(Palette.gold.opacity(0.7),lineWidth:1.3)
                    Text("\(chapter.id)").font(.system(size:12,weight:.semibold)).foregroundStyle(current ? Color.white : Palette.burgundy)
                }.frame(width:31,height:31)
                VStack(alignment:.leading,spacing:2) {
                    Text(chapter.name).font(.subheadline.bold())
                    Text("\(chapter.frenchName) · \(chapter.verseCount) versets · p. \(catalog?.pageForReference(chapter:chapter.id,verse:1) ?? chapter.startPage)").font(.system(size:11)).foregroundStyle(.secondary).lineLimit(2)
                }
                Spacer(minLength:0)
                if mastered.contains(chapter.id) {Image(systemName:"checkmark.circle.fill").font(.caption).foregroundStyle(.green).accessibilityLabel("Sourate mémorisée")}
                Text(chapter.arabicName).font(.custom("AmiriQuran-Regular",size:20)).lineLimit(1)
                Image(systemName:"chevron.right").font(.caption2).foregroundStyle(.secondary)
            }.padding(.horizontal,10).padding(.vertical,6).frame(maxWidth:.infinity,minHeight:48,alignment:.leading).background(current ? Palette.burgundy.opacity(0.09) : Palette.surface,in:RoundedRectangle(cornerRadius:13)).foregroundStyle(Palette.burgundy).padding(.bottom,2)
        }.buttonStyle(.plain).padding(.horizontal,12).contextMenu { Button("Début de la sourate") { openReference(chapter.id,1) };Button("Choisir un verset") { preciseVerse="1";preciseChapter=chapter } }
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
                                    Text("Hizb \(hizb.number) · p. \(hizb.page)").font(.subheadline.bold())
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
                    if parts.count>=2 { openPosition(bookmark.page,bookmark.wordID) } else { open(bookmark.page) }
                } label:{ HStack { Image(systemName:"bookmark.fill");Text("Page \(bookmark.page)");Spacer();if let word=bookmark.wordID { Text(word.split(separator:":").prefix(2).joined(separator:":")).font(.caption) };Image(systemName:"chevron.right") }.padding(18) }.buttonStyle(.plain)
                Divider()
            }
        }.padding(.horizontal,inset).foregroundStyle(Palette.burgundy)
    }
    private var searchResults:some View {
        VStack(alignment:.leading,spacing:10) {
            if scope==0,let page=Int(query.lowercased().replacingOccurrences(of:"p.",with:"").trimmingCharacters(in:.whitespaces)),(1...604).contains(page) { Button { open(page) } label:{ Label("Page \(page) · ouvrir cette page",systemImage:"book.pages").font(.headline).padding(18) };if page<=114 { Text("Ce numéro correspond aussi à une sourate, listée ci-dessous.").font(.caption).foregroundStyle(.secondary).padding(.horizontal,inset) } }
            ForEach(chapters) { chapter in chapterRow(chapter) }
            ForEach(matches) { verse in
                Button { openReference(verse.chapter,verse.verse) } label:{ VStack(alignment:.leading,spacing:8) { Text(verse.id).font(.caption.monospacedDigit());Text(verse.text).font(.custom("AmiriQuran-Regular",size:25)).frame(maxWidth:.infinity,alignment:.trailing).multilineTextAlignment(.trailing);if let french=FrenchTranslation.verse(verse.id) { Text(french).font(.subheadline).lineLimit(3) } }.padding(18) }.buttonStyle(.plain)
                Divider().padding(.horizontal,inset)
            }
            if chapters.isEmpty && matches.isEmpty && (scope != 0 || Int(query)==nil) && !query.lowercased().hasPrefix("p.") { Text("Aucun résultat.").foregroundStyle(.secondary).padding(inset) }
        }.foregroundStyle(Palette.burgundy)
    }
}

struct SuraRosette:Shape {
    func path(in rect:CGRect)->Path {
        var path=Path()
        for i in 0..<16 {
            let angle=CGFloat(i)*CGFloat.pi/8
            let radius=min(rect.width,rect.height)*(i.isMultiple(of:2) ? 0.49 : 0.39)
            let point=CGPoint(x:rect.midX+cos(angle)*radius,y:rect.midY+sin(angle)*radius)
            if i==0 {path.move(to:point)} else {path.addLine(to:point)}
        }
        path.closeSubpath()
        return path
    }
}
