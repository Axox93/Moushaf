import Foundation
import SQLite3
import zlib

struct OfflineChapter:Identifiable,Sendable {
    let id:Int
    let name:String
    let arabicName:String
    let verseCount:Int
}
struct OfflineVerse:Identifiable,Sendable {
    let chapter:Int
    let verse:Int
    let text:String
    var id:String { "\(chapter):\(verse)" }
}
struct OfflineBook:Identifiable,Sendable {
    let id:Int
    let title:String
    let author:String
    let expectedPages:Int
    let downloadedPages:Int
    let frenchPages:Int
    let source:String
}
struct OfflineTafsirPage:Sendable {
    let book:Int
    let page:Int
    let printedPage:String
    let tome:String
    let text:String
    let footnote:String
    var containsMissingPages:Bool=false
    var sourceEndPage:Int?=nil
}
struct OfflineContentsEntry:Identifiable,Sendable {
    let id:Int
    let page:Int
    let title:String
    let depth:Int
}
struct OfflineTafsirAnchor:Sendable {
    let chapter:Int
    let verse:Int
    let firstVerse:Int
    let lastVerse:Int
    let page:Int
    let needle:String
    let fromContents:Bool
}
struct TafsirSearchHit:Identifiable,Sendable {
    let page:Int
    let snippet:String
    var id:Int { page }
}
struct OfflineNotice:Identifiable,Sendable {
    let id:String
    let text:String
    let url:String
}
enum TanzilVerseLayout {
    /// Keep the exact source prefix, including the two initial-shadda variants.
    static func basmalahPrefix(firstVerse:String,chapter:Int,reference:String)->String? {
        guard chapter != 1 && chapter != 9 else { return nil }
        let parts=firstVerse.split(separator:" ",maxSplits:4,omittingEmptySubsequences:false)
        guard parts.count==5 else { return nil }
        let prefix=parts.prefix(4).joined(separator:" ")
        func letters(_ text:String)->String {
            let scalars=text.decomposedStringWithCanonicalMapping.unicodeScalars.filter {
                ![Unicode.GeneralCategory.nonspacingMark,.spacingMark,.enclosingMark].contains($0.properties.generalCategory)
            }
            return String(String.UnicodeScalarView(scalars))
        }
        return letters(prefix)==letters(reference) ? prefix : nil
    }
}

/// Immutable bundled texts. No private token or network is needed for reading.
actor OfflineLibrary {
    static let shared=OfflineLibrary()
    private let url:URL?
    init(url:URL?=Bundle.main.url(forResource:"library",withExtension:"sqlite",subdirectory:"Library")) { self.url=url }
    private func read<T>(_ action:(OpaquePointer)throws->T)throws->T {
        guard let url else { throw CorpusError.missing }
        var db:OpaquePointer?
        guard sqlite3_open_v2(url.path,&db,SQLITE_OPEN_READONLY,nil)==SQLITE_OK,let db else {
            if let db { sqlite3_close(db) };throw CorpusError.database("Bibliothèque hors ligne illisible")
        }
        defer { sqlite3_close(db) }
        return try action(db)
    }
    private func rows(_ db:OpaquePointer,_ sql:String,integers:[Int]=[],text:String?=nil,body:(OpaquePointer)throws->Void)throws {
        var s:OpaquePointer?
        guard sqlite3_prepare_v2(db,sql,-1,&s,nil)==SQLITE_OK,let s else { throw CorpusError.database(String(cString:sqlite3_errmsg(db))) }
        defer { sqlite3_finalize(s) }
        for (index,value) in integers.enumerated() { sqlite3_bind_int64(s,Int32(index+1),sqlite3_int64(value)) }
        if let text { text.withCString { _=sqlite3_bind_text(s,Int32(integers.count+1),$0,-1,unsafeBitCast(-1,to:sqlite3_destructor_type.self)) } }
        var result=sqlite3_step(s)
        while result==SQLITE_ROW { try body(s);result=sqlite3_step(s) }
        guard result==SQLITE_DONE else { throw CorpusError.database(String(cString:sqlite3_errmsg(db))) }
    }
    private func string(_ s:OpaquePointer,_ col:Int32)->String { sqlite3_column_text(s,col).map { String(cString:$0) } ?? "" }
    private func integer(_ s:OpaquePointer,_ col:Int32)->Int { Int(sqlite3_column_int64(s,col)) }
    private func inflate(_ s:OpaquePointer,_ column:Int32,sizeColumn:Int32)throws->String {
        let expected=integer(s,sizeColumn)
        guard expected>=0 && expected<=4_000_000 else { throw CorpusError.database("Taille de texte invalide") }
        if expected==0 { return "" }
        let count=Int(sqlite3_column_bytes(s,column))
        guard let bytes=sqlite3_column_blob(s,column),count>0 else { throw CorpusError.database("Texte compressé absent") }
        let compressed=Data(bytes:bytes,count:count)
        var output=Data(count:expected);var actual=uLongf(expected)
        let status=output.withUnsafeMutableBytes { destination in
            compressed.withUnsafeBytes { source in
                uncompress(destination.bindMemory(to:Bytef.self).baseAddress,&actual,source.bindMemory(to:Bytef.self).baseAddress,uLong(count))
            }
        }
        guard status==Z_OK,actual==uLongf(expected),let result=String(data:output,encoding:.utf8) else { throw CorpusError.database("Décompression du texte impossible") }
        return result
    }
    func chapters()throws->[OfflineChapter] {
        try read { db in
            var result:[OfflineChapter]=[]
            try rows(db,"SELECT id,name,arabicName,verseCount FROM chapters ORDER BY id") { s in
                result.append(.init(id:integer(s,0),name:string(s,1),arabicName:string(s,2),verseCount:integer(s,3)))
            };return result
        }
    }
    func verses(chapter:Int)throws->[OfflineVerse] {
        try read { db in
            var result:[OfflineVerse]=[]
            try rows(db,"SELECT chapter,verse,text FROM verses WHERE chapter=? ORDER BY verse",integers:[chapter]) { s in
                result.append(.init(chapter:integer(s,0),verse:integer(s,1),text:string(s,2)))
            };return result
        }
    }
    func verse(chapter:Int,verse:Int)throws->OfflineVerse? {
        try read { db in
            var result:OfflineVerse?
            try rows(db,"SELECT chapter,verse,text FROM verses WHERE chapter=? AND verse=?",integers:[chapter,verse]) { s in result = .init(chapter:integer(s,0),verse:integer(s,1),text:string(s,2)) }
            return result
        }
    }
    func pageAnchor(_ page:Int)throws->(chapter:Int,verse:Int) {
        try read { db in
            var anchor=(chapter:1,verse:1)
            try rows(db,"SELECT chapter,verse FROM page_starts WHERE page=?",integers:[page]) { s in anchor=(integer(s,0),integer(s,1)) };return anchor
        }
    }
    func pageNumber(chapter:Int,verse:Int)throws->Int {
        try read { db in
            var result=1
            try rows(db,"SELECT page FROM page_starts WHERE chapter<? OR (chapter=? AND verse<=?) ORDER BY page DESC LIMIT 1",integers:[chapter,chapter,verse]) { result=integer($0,0) };return result
        }
    }
    func searchVerses(_ input:String)throws->[OfflineVerse] {
        let query=input.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !query.isEmpty else { return [] }
        let parts=query.split(separator:":").compactMap { Int($0) }
        if parts.count==2,let value=try verse(chapter:parts[0],verse:parts[1]) { return [value] }
        let needle=searchKey(query)
        guard !needle.isEmpty else { return [] }
        return try read { db in
            var result:[OfflineVerse]=[]
            try rows(db,"SELECT chapter,verse,text FROM verses ORDER BY chapter,verse") { s in
                let text=string(s,2)
                if result.count<100 && searchKey(text).contains(needle) { result.append(.init(chapter:integer(s,0),verse:integer(s,1),text:text)) }
            };return result
        }
    }
    /// Search only: displayed/stored Quran text remains the exact original.
    private func searchKey(_ text:String)->String {
        let scalars=text.decomposedStringWithCanonicalMapping.unicodeScalars.compactMap { scalar -> Unicode.Scalar? in
            switch scalar.properties.generalCategory {
            case .nonspacingMark,.spacingMark,.enclosingMark: return nil
            default: break
            }
            if scalar.value==0x0640 || (0x200C...0x200F).contains(scalar.value) { return nil }
            return scalar.value==0x0671 ? Unicode.Scalar(0x0627) : scalar
        }
        return String(String.UnicodeScalarView(scalars)).lowercased()
    }
    func books()throws->[OfflineBook] {
        try read { db in
            var result:[OfflineBook]=[]
            try rows(db,"SELECT id,title,author,expectedPages,downloadedPages,frenchPages,source FROM books ORDER BY id") { s in result.append(.init(id:integer(s,0),title:string(s,1),author:string(s,2),expectedPages:integer(s,3),downloadedPages:integer(s,4),frenchPages:integer(s,5),source:string(s,6))) };return result
        }
    }
    func contents(book:Int)throws->[OfflineContentsEntry] {
        try read { db in
            var result:[OfflineContentsEntry]=[]
            try rows(db,"SELECT id,page,title,depth FROM contents WHERE book=? ORDER BY id",integers:[book]) { s in result.append(.init(id:integer(s,0),page:integer(s,1),title:string(s,2),depth:integer(s,3))) };return result
        }
    }
    func tafsirPage(book:Int,page:Int)throws->OfflineTafsirPage? {
        try read { db in
            var result:OfflineTafsirPage?
            try rows(db,"SELECT page,printedPage,tome,body,bodySize,footnote,footnoteSize FROM tafsir_pages WHERE book=? AND page=?",integers:[book,page]) { s in result = .init(book:book,page:integer(s,0),printedPage:string(s,1),tome:string(s,2),text:try inflate(s,3,sizeColumn:4),footnote:try inflate(s,5,sizeColumn:6)) };return result
        }
    }
    func tafsirAnchor(book:Int,chapter:Int,verse:Int)throws->OfflineTafsirAnchor? {
        try read { db in
            var result:OfflineTafsirAnchor?
            try rows(db,"SELECT chapter,verse,firstVerse,lastVerse,page,needle,evidence FROM tafsir_anchors WHERE book=? AND chapter=? AND verse=?",integers:[book,chapter,verse]) { s in
                result = .init(chapter:integer(s,0),verse:integer(s,1),firstVerse:integer(s,2),lastVerse:integer(s,3),page:integer(s,4),needle:string(s,5),fromContents:string(s,6).hasPrefix("Contents interval"))
            };return result
        }
    }
    /// Gather the complete verified section, including continuation pages. Trim
    /// only at exact source needles; never synthesize missing commentary.
    func tafsirSection(book:Int,anchor:OfflineTafsirAnchor)throws->OfflineTafsirPage? {
        return try read { db in
            var first=""
            try rows(db,"SELECT body,bodySize FROM tafsir_pages WHERE book=? AND page=?",integers:[book,anchor.page]) { first=try inflate($0,0,sizeColumn:1) }
            guard !first.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty else { return nil }
            if book==7798 && (anchor.needle.isEmpty || !first.contains(anchor.needle)) { return nil }
            var nextPage:Int?,nextNeedle="",maximum=anchor.page
            try rows(db,"SELECT expectedPages FROM books WHERE id=?",integers:[book]) { maximum=integer($0,0) }
            try rows(db,"SELECT page,needle FROM tafsir_anchors WHERE book=? AND (chapter>? OR (chapter=? AND verse>?)) AND page>=? ORDER BY chapter,verse LIMIT 1",integers:[book,anchor.chapter,anchor.chapter,anchor.lastVerse,anchor.page]) { s in nextPage=integer(s,0);nextNeedle=string(s,1) }
            var hasBoundaries=false
            try rows(db,"SELECT name FROM sqlite_master WHERE type='table' AND name='tafsir_boundaries'") { _ in hasBoundaries=true }
            if hasBoundaries {
                try rows(db,"SELECT endPage,endNeedle FROM tafsir_boundaries WHERE book=? AND startPage=? AND startNeedle=?",integers:[book,anchor.page],text:anchor.needle) { s in nextPage=integer(s,0);nextNeedle=string(s,1) }
            }
            let end=min(maximum,max(anchor.page,nextPage ?? maximum))
            var paragraphs:[String]=[],footnotes:[String]=[],missing=false,lastIncluded=anchor.page
            try rows(db,"SELECT page,body,bodySize,footnote,footnoteSize FROM tafsir_pages WHERE book=? AND page>=? AND page<=? ORDER BY page",integers:[book,anchor.page,end]) { s in
                let page=integer(s,0)
                var text=try inflate(s,1,sizeColumn:2)
                let originallyEmpty=text.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty
                if page==anchor.page,!anchor.needle.isEmpty,let found=text.range(of:anchor.needle) {
                    let beginning=text.range(of:"\n\n",options:.backwards,range:text.startIndex..<found.lowerBound)?.upperBound ?? text.startIndex
                    text=String(text[beginning...])
                }
                if page==nextPage {
                    if !nextNeedle.isEmpty,let found=text.range(of:nextNeedle),found.lowerBound>text.startIndex || page>anchor.page {
                        let ending=text.range(of:"\n\n",options:.backwards,range:text.startIndex..<found.lowerBound)?.upperBound ?? found.lowerBound
                        text=String(text[..<ending])
                    } else if page>anchor.page { return }
                }
                if text.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty {
                    // A next section beginning at the top of its page contributes
                    // no text. It is an intentional boundary, not a missing page.
                    if page==nextPage && !originallyEmpty { return }
                    missing=true
                }
                else { paragraphs.append(text);lastIncluded=page }
                let notes=try inflate(s,3,sizeColumn:4)
                if !notes.isEmpty { footnotes.append(notes) }
            }
            guard !paragraphs.isEmpty else { return nil }
            return .init(book:book,page:anchor.page,printedPage:"",tome:"",text:paragraphs.joined(separator:"\n\n"),footnote:footnotes.joined(separator:"\n\n"),containsMissingPages:missing,sourceEndPage:lastIncluded)
        }
    }
    func searchContents(book:Int,input:String)throws->[OfflineContentsEntry] {
        try contents(book:book).filter { $0.title.localizedStandardContains(input) }
    }
    func searchTafsir(book:Int,query:String)async throws->[TafsirSearchHit] {
        let needle=query.trimmingCharacters(in:.whitespacesAndNewlines)
        guard needle.count>=2 else { return [] }
        return try read { db in
            var result:[TafsirSearchHit]=[]
            try rows(db,"SELECT page,body,bodySize FROM tafsir_pages WHERE book=? ORDER BY page",integers:[book]) { s in
                try Task.checkCancellation()
                guard result.count<100 else { return }
                let text=try inflate(s,1,sizeColumn:2)
                guard let range=text.range(of:needle,options:[.caseInsensitive,.diacriticInsensitive]) else { return }
                let start=text.index(range.lowerBound,offsetBy:-60,limitedBy:text.startIndex) ?? text.startIndex
                let end=text.index(range.upperBound,offsetBy:160,limitedBy:text.endIndex) ?? text.endIndex
                let snippet=String(text[start..<end]).replacingOccurrences(of:"\n",with:" ")
                result.append(.init(page:integer(s,0),snippet:snippet))
            }
            return result
        }
    }
    func storedTafsirCount(book:Int)throws->Int {
        try read { db in
            var count=0
            try rows(db,"SELECT count(*) FROM tafsir_pages WHERE book=?",integers:[book]) { count=integer($0,0) };return count
        }
    }
    func integrity()throws->String {
        try read { db in var result="";try rows(db,"PRAGMA integrity_check") { result=string($0,0) };return result }
    }
    func notices()throws->[OfflineNotice] {
        try read { db in
            var result:[OfflineNotice]=[]
            try rows(db,"SELECT source,notice,url FROM notices ORDER BY source") { s in result.append(.init(id:string(s,0),text:string(s,1),url:string(s,2))) };return result
        }
    }
}
