"""Build with the cpfair archive and three QuranLife JSON files in the input directory."""
import sqlite3, json, zipfile, sys
from pathlib import Path
src=Path(sys.argv[1])
root=Path("Moushaf/Resources/Corpus")
z=zipfile.ZipFile(src/"quran-align-data-2016-11-24.zip")
extra=["Yasser_Ad-Dussary_128kbps","MaherAlMuaiqly128kbps","Abdullah_Basfar_192kbps"]
def counts(name):
    db=sqlite3.connect(root/(name+".sqlite"))
    return dict(db.execute("select chapter*1000+verse,count(*) from words where kind='word' group by chapter,verse"))
words=counts("corpus")
assert words==counts("madina1405") and len(words)==6236
db=sqlite3.connect(root/"timings.sqlite")
db.execute("drop table if exists timings")
db.execute("create table timings(folder text,ref integer,data text,primary key(folder,ref)) without rowid")
for name in z.namelist()[2:]+[v+".json" for v in extra]:
    if name.startswith("Abdurrahmaan_"): continue
    records=json.loads(z.read(name) if name in z.namelist() else (src/name).read_bytes())
    total=0
    for row in records:
        ref=row["surah"]*1000+row["ayah"]
        segments=row.get("segments")
        if not segments or ref not in words: continue
        if any(not (0<=i<j<=words[ref] and 0<=a<b) for i,j,a,b in segments): continue
        # Keep valid cues even if the aligner skipped a word. Never synthesize missing timestamps.
        if any(a<prev[3] for prev,(_,_,a,_) in zip(segments,segments[1:])): continue
        data=[[i+1,a,b] for i,j,a,b in segments if j==i+1]
        if not data: continue
        db.execute("insert into timings values(?,?,?)",(name[:-5],ref,json.dumps(data,separators=(",",":"))))
        total+=1
    print(name,total)
db.commit()
db.execute("vacuum")
(root/"TimingCredits.txt").write_text("Word timings, CC BY 4.0 https://creativecommons.org/licenses/by/4.0/\nFiltered and indexed by Tilawa.\nQuranLife https://github.com/QuranLife/TimingFilesCode commit 8060c4f35f21b4d76442b3b0d2822732f69d0f02 (Basfar, Muaiqly, Dussary)\ncpfair https://github.com/cpfair/quran-align (other reciters)\n"+z.read("README").decode(),encoding="utf8")
