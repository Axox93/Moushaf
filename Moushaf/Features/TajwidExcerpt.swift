import SwiftUI
import SQLite3

@MainActor enum VerseCorpus {
    private static let cache=NSCache<NSString,NSArray>()
    static func words(_ ref:String)->[QuranWord]{
        let parts=ref.split(separator:":").compactMap{Int($0)}
        guard parts.count==2,(1...114).contains(parts[0]),(1...286).contains(parts[1]) else{return []}
        let old=CorpusRepository.preview1405
        let key="\(old)-\(ref)" as NSString
        if let hit=cache.object(forKey:key) as? [QuranWord]{return hit}
        guard let url=Bundle.main.url(forResource:old ? "madina1405":"corpus",withExtension:"sqlite",subdirectory:"Corpus") else{return []}
        var db:OpaquePointer?,s:OpaquePointer?
        defer{sqlite3_finalize(s);sqlite3_close(db)}
        let prefix="\(parts[0]):\(parts[1]):"
        let sql="SELECT id,page,line,position,glyph,unicode FROM words WHERE id >= '\(prefix)' AND id < '\(prefix)~' AND kind='word' ORDER BY position"
        guard sqlite3_open_v2(url.path,&db,SQLITE_OPEN_READONLY,nil)==SQLITE_OK,sqlite3_prepare_v2(db,sql,-1,&s,nil)==SQLITE_OK else{return []}
        var result=[QuranWord]()
        func text(_ n:Int32)->String? {sqlite3_column_text(s,n).map{String(cString:$0)}}
        while sqlite3_step(s)==SQLITE_ROW {
            guard let id=text(0),let glyph=text(4) else{return []}
            result.append(.init(id:id,page:Int(sqlite3_column_int(s,1)),line:Int(sqlite3_column_int(s,2)),chapter:parts[0],verse:parts[1],position:Int(sqlite3_column_int(s,3)),kind:"word",glyph:glyph,unicode:text(5),french:nil))
        }
        if !result.isEmpty {cache.countLimit=160;cache.setObject(result as NSArray,forKey:key)}
        return result
    }
    static func word(_ id:String)->QuranWord?{
        words(id.split(separator:":").prefix(2).joined(separator:":")).first{$0.id==id}
    }
    static func label(_ w:QuranWord)->String{w.unicode ?? VerifiedVoiceWords.words[w.id] ?? ChildText.text[w.id] ?? w.id}
}
private enum ChildText {
    static let text:[String:String]={
        guard let url=Bundle.main.url(forResource:"excerpt-labels",withExtension:"json",subdirectory:"Library"),let data=try? Data(contentsOf:url) else{return [:]}
        return (try? JSONDecoder().decode([String:String].self,from:data)) ?? [:]
    }()
}
struct TajwidWord:View {
    let id:String
    var size:CGFloat=28
    var gardenColors=false
    @Environment(\.colorScheme) var scheme
    @AppStorage("tajweed") var colors=true
    @AppStorage("readingTheme") var paper="Blanc"
    @AppStorage("madina1405") var old=false
    var body:some View {
        if let w=VerseCorpus.word(id),let ink=MushafCanvas.excerpt(w,size:size,dark:!gardenColors && scheme == .dark,sepia:!gardenColors && paper=="Sépia",mono:!gardenColors && (!colors || paper=="Monochrome")){
            Image(uiImage:ink).renderingMode(.original).resizable().scaledToFit().frame(width:ink.size.width,height:ink.size.height).accessibilityLabel(VerseCorpus.label(w))
        }else if let w=VerseCorpus.word(id){Text(VerseCorpus.label(w)).font(.custom("AmiriQuran-Regular",size:size))}
        else {Text("Texte indisponible").font(.caption)}
    }
}
@MainActor struct ArabicExcerpt:View {
    let reference:String
    let selected:Set<String>
    var tint:Color = .orange
    var size:CGFloat=27
    var tracking:String?=nil
    var hidden:String?=nil
    var hint=false
    @State private var retry=0
    @AppStorage("madina1405") var old=false
    static func words(_ ref:String)->[(String,String)] {VerseCorpus.words(ref).map{($0.id,VerseCorpus.label($0))}}
    var body:some View {
        let items=VerseCorpus.words(reference)
        if items.isEmpty {
            Button("Texte indisponible · Réessayer"){retry+=1}.id(retry)
        }else{
            ArabicWordFlow(spacing:4){
                ForEach(items){w in
                    if hidden==w.id {Text("•••").font(.title2).padding(5).background(.yellow.opacity(0.2),in:Capsule())}
                    else {TajwidWord(id:w.id,size:size)
                        .padding(.horizontal,2).background(selected.contains(w.id) ? tint.opacity(0.24):Color.clear,in:RoundedRectangle(cornerRadius:7))
                        .overlay(alignment:.bottom){if tracking==w.id{Capsule().fill(.pink).frame(height:2)}}.id(w.id)}
                }
            }.fixedSize(horizontal:false,vertical:true)
        }
    }
}
