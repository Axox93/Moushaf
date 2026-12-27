import SwiftUI
import SwiftData

@MainActor @Observable final class ReaderModel {
    var page: QuranPage?
    var vectors: PageVectors?
    var bismillah: [QuranWord] = []
    var bismillahVectors: PageVectors?
    var available: [Int] = []
    var selected: QuranWord?
    var recitationAnchor:QuranWord?
    var error: String?
    var loading = false
    var navigation:QuranNavigation?
    var bookPages:[Int:MushafBookPage]=[:]
    var activeWord:QuranWord? { selected ?? recitationAnchor ?? page?.words.first }
    var title:String { navigation?.chapter(activeWord?.chapter ?? 1)?.name ?? page?.title ?? "Coran" }
    var divisionLabel:String {
        guard let word=activeWord,let parts=navigation?.divisions(chapter:word.chapter,verse:word.verse) else { return "" }
        return "Juz \(parts.juz) · Hizb \(parts.hizb)"
    }
    private var generation = UUID()
    func adoptPreparedPage(_ number:Int) {
        guard let data=bookPages[number] else {return}
        page=data.page;vectors=data.vectors;selected=nil;recitationAnchor=nil
    }
    func load(_ number:Int,neighbors:[Int]?=nil) async {
        let token=UUID();generation=token;loading=true;error=nil
        defer {if generation==token {loading=false}}
        do {
            let pages=try await CorpusRepository.shared.availablePages()
            navigation=try? QuranNavigation.bundled()
            let result:QuranPage
            if let cached=bookPages[number] {result=cached.page} else {result=try await CorpusRepository.shared.page(number)}
            let first=try await CorpusRepository.shared.page(1)
            guard generation == token else { return }
            let outlines=try FontStore.shared.vectors(number)
            _ = try FontStore.shared.font(number,size:32)
            var prepared=[number:MushafBookPage(page:result,vectors:outlines)]
            for adjacent in neighbors ?? [number-1,number+1,number-2,number+2] where pages.contains(adjacent) {
                if let cached=bookPages[adjacent] {prepared[adjacent]=cached}
                else if let neighbor=try? await CorpusRepository.shared.page(adjacent),let shapes=try? FontStore.shared.vectors(adjacent) {prepared[adjacent] = .init(page:neighbor,vectors:shapes)}
            }
            guard generation==token,!Task.isCancelled else {return}
            bookPages=prepared
            available=pages;page=result;vectors=outlines
            bismillah=first.words.filter { $0.chapter==1 && $0.verse==1 && !$0.isMarker }
            bismillahVectors=try FontStore.shared.vectors(1)
            selected=nil;recitationAnchor=nil;loading=false
            FontStore.shared.preload(pages.filter { abs($0-number)==1 })
        } catch { guard generation == token else { return };self.error=error.localizedDescription;page=nil;vectors=nil;loading=false }
    }
    func selectAdjacentVerse(_ step:Int) {
        guard let page,let selected else { return }
        var keys:[String]=[]
        for word in page.words where !keys.contains(word.verseKey) { keys.append(word.verseKey) }
        guard let index=keys.firstIndex(of:selected.verseKey),keys.indices.contains(index+step) else { return }
        self.selected=page.words.first { $0.verseKey==keys[index+step] }
    }
}
