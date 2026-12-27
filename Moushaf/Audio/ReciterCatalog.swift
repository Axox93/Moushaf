import Foundation
import SQLite3

struct Reciter:Identifiable,Hashable {
    let id:String
    let name:String
    init(_ id:String,_ name:String) {self.id=id;self.name=name}
    static let all=[
        Reciter("Husary_64kbps","Al-Husary"),
        Reciter("Husary_Muallim_128kbps","Al-Husary · Muallim"),
        Reciter("Minshawy_Murattal_128kbps","Al-Minshawi"),
        Reciter("Minshawy_Mujawwad_192kbps","Al-Minshawi · Mujawwad"),
        Reciter("Alafasy_128kbps","Mishary Alafasy"),
        Reciter("Yasser_Ad-Dussary_128kbps","Yasser Al-Dossari"),
        Reciter("MaherAlMuaiqly128kbps","Maher Al-Muaiqly"),
        Reciter("Abdullah_Basfar_192kbps","Abdullah Basfar"),
        Reciter("Abdul_Basit_Murattal_64kbps","Abdul Basit"),
        Reciter("Abdul_Basit_Mujawwad_128kbps","Abdul Basit · Mujawwad"),
        Reciter("Saood_ash-Shuraym_128kbps","Saoud Al-Shuraim"),
        Reciter("Abu_Bakr_Ash-Shaatree_128kbps","Abu Bakr Ash-Shatri"),
        Reciter("Hani_Rifai_192kbps","Hani Ar-Rifai"),
        Reciter("Mohammad_al_Tablaway_128kbps","Muhammad At-Tablawi")
    ]
    var prefix:String {id=="Husary_64kbps" ? "husary" : id}
    func source(_ c:Int,_ v:Int)->String {"https://everyayah.com/data/"+id+String(format:"/%03d%03d.mp3",c,v)}
    // Bridge only sub-frame gaps between adjacent words. Keep missing words and pauses blank.
    static func position(at ms:Int,in cues:[[Int]])->Int? {
        var previous:[Int]?
        for cue in cues where cue.count==3 {
            if ms<cue[1] {
                if let p=previous,cue[0]==p[0]+1,cue[1]-p[2]<=20 {return p[0]}
                return nil
            }
            if ms<cue[2] {return cue[0]}
            previous=cue
        }
        return nil
    }
    func timings(chapter:Int,verse:Int)->[[Int]] {
        guard let url=Bundle.main.url(forResource:"timings",withExtension:"sqlite",subdirectory:"Corpus") else {return []}
        var db:OpaquePointer?,stmt:OpaquePointer?
        defer {sqlite3_finalize(stmt);sqlite3_close(db)}
        guard sqlite3_open_v2(url.path,&db,SQLITE_OPEN_READONLY,nil)==SQLITE_OK,
              sqlite3_prepare_v2(db,"SELECT data FROM timings WHERE folder=? AND ref=?",-1,&stmt,nil)==SQLITE_OK else {return []}
        sqlite3_bind_text(stmt,1,id,-1,unsafeBitCast(-1,to:sqlite3_destructor_type.self))
        sqlite3_bind_int(stmt,2,Int32(chapter*1000+verse))
        guard sqlite3_step(stmt)==SQLITE_ROW,let text=sqlite3_column_text(stmt,0) else {return []}
        return (try? JSONDecoder().decode([[Int]].self,from:Data(String(cString:text).utf8))) ?? []
    }
}
