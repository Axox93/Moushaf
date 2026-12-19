"""Build the requested personal offline library from original downloaded sources.
No text generation, translation or inferred verse-to-commentary alignment.
"""
import argparse,json,sqlite3,xml.etree.ElementTree as ET,zlib,hashlib,shutil
from pathlib import Path
parser=argparse.ArgumentParser();parser.add_argument('--cache',type=Path,required=True);parser.add_argument('--require-complete',action='store_true');args=parser.parse_args()
root=Path(__file__).resolve().parents[1];resources=root/'Moushaf/Resources/Library';resources.mkdir(parents=True,exist_ok=True)
db=sqlite3.connect(resources/'library.sqlite.staging')
db.executescript('''DROP TABLE IF EXISTS chapters; DROP TABLE IF EXISTS verses; DROP TABLE IF EXISTS page_starts; DROP TABLE IF EXISTS books; DROP TABLE IF EXISTS tafsir_pages; DROP TABLE IF EXISTS contents; DROP TABLE IF EXISTS notices;
CREATE TABLE chapters(id INTEGER PRIMARY KEY,name TEXT,arabicName TEXT,verseCount INTEGER);
CREATE TABLE verses(chapter INTEGER,verse INTEGER,text TEXT,PRIMARY KEY(chapter,verse));
CREATE TABLE page_starts(page INTEGER PRIMARY KEY,chapter INTEGER,verse INTEGER);
CREATE TABLE books(id INTEGER PRIMARY KEY,title TEXT,author TEXT,expectedPages INTEGER,downloadedPages INTEGER,frenchPages INTEGER,source TEXT);
CREATE TABLE tafsir_pages(book INTEGER,page INTEGER,printedPage TEXT,tome TEXT,body BLOB,bodySize INTEGER,footnote BLOB,footnoteSize INTEGER,sourceRevision INTEGER,PRIMARY KEY(book,page));
CREATE TABLE contents(id INTEGER PRIMARY KEY,book INTEGER,page INTEGER,title TEXT,depth INTEGER);
CREATE INDEX contents_book ON contents(book,page);
CREATE TABLE notices(source TEXT PRIMARY KEY,notice TEXT,url TEXT);
''')
metadata=ET.parse(resources/'quran-data.xml').getroot()
for sura in metadata.find('suras'):
 a=sura.attrib;db.execute('INSERT INTO chapters VALUES(?,?,?,?)',(int(a['index']),a['tname'],a['name'],int(a['ayas'])))
verse_count=0
text=(resources/'quran-uthmani.txt').read_text(encoding='utf-8-sig')
db.execute('INSERT INTO notices VALUES(?,?,?)',('Tanzil','\n'.join(line for line in text.splitlines() if line.startswith('#')),'https://tanzil.net/docs/Text_License'))
db.execute('INSERT INTO notices VALUES(?,?,?)',('Amiri Quran',(resources/'Amiri-OFL.txt').read_text(encoding='utf-8-sig'),'https://github.com/aliftype/amiri'))
db.execute('INSERT INTO notices VALUES(?,?,?)',('Kutub','Textes français publics de Kutub. Conditions 7.1–7.3 : utilisation et partage autorisés en respectant les œuvres et leur source. Traductions assistées par IA (section 8), susceptibles d’erreurs. As-Sa’di et Al-Qurtubi ; aucun commentaire généré par Moushaf.','https://kutub.io/fr/legal/terms'))
for line in text.splitlines():
 if not line or line.startswith('#'):continue
 chapter,verse,arabic=line.split('|',2)
 db.execute('INSERT INTO verses VALUES(?,?,?)',(int(chapter),int(verse),arabic));verse_count+=1
assert verse_count==6236
assert db.execute('SELECT count(*) FROM chapters').fetchone()[0]==114
for ch,count in db.execute('SELECT id,verseCount FROM chapters'):
 assert db.execute('SELECT count(*) FROM verses WHERE chapter=?',(ch,)).fetchone()[0]==count
for page in metadata.find('pages'):
 a=page.attrib;db.execute('INSERT INTO page_starts VALUES(?,?,?)',(int(a['index']),int(a['sura']),int(a['aya'])))
assert db.execute('SELECT count(*) FROM page_starts').fetchone()[0]==604
cache=sqlite3.connect((args.cache/'personal-tafsir-cache.sqlite').resolve().as_uri()+'?mode=ro',uri=True)
manifest={'schema':2,'quran':{'source':'https://tanzil.net','version':'1.1','chapters':114,'verses':6236,'license':'CC BY 3.0 and Tanzil verbatim text conditions','sha256':hashlib.sha256((resources/'quran-uthmani.txt').read_bytes()).hexdigest()},'font':{'name':'AmiriQuran-Regular','source':'https://github.com/aliftype/amiri','license':'SIL Open Font License 1.1','sha256':hashlib.sha256((resources/'AmiriQuran.ttf').read_bytes()).hexdigest()},'tafsirs':[]}
for book,title,author in [(42,"Tafsir As-Sa’di","Abd al-Rahman al-Sa’di"),(20855,"Tafsir Al-Qurtubi","Al-Qurtubi")]:
 nav=json.loads((args.cache/f'kutub{book}-nav-public.json').read_text(encoding='utf-8'))
 expected=max(int(r['max_page']) for r in nav['pageRanges'].values());downloaded=0;french=0;digest=hashlib.sha256();page_keys=set()
 for page,raw,download_hash in cache.execute('SELECT page,payload,sha256 FROM pages WHERE book=? ORDER BY page',(book,)):
  original_response=zlib.decompress(raw)
  assert hashlib.sha256(original_response).hexdigest()==download_hash,f'Corrupt download cache {book}/{page}'
  payload=json.loads(original_response);body=payload.get('corrected_translated_text') or payload.get('translated_text') or ''
  assert payload['page_key'] not in page_keys,f'Duplicate source page key {book}/{page}'
  page_keys.add(payload['page_key'])
  footnote=payload.get('translated_footnote') or ''
  assert isinstance(body,str) and isinstance(footnote,str)
  encoded=body.encode('utf-8');notes=footnote.encode('utf-8')
  digest.update(json.dumps([book,page,body,footnote],ensure_ascii=False,separators=(',',':')).encode('utf-8'))
  db.execute('INSERT INTO tafsir_pages VALUES(?,?,?,?,?,?,?,?,?)',(book,page,str(payload.get('current_page') or ''),str(payload.get('current_tome') or ''),zlib.compress(encoded,9),len(encoded),zlib.compress(notes,9),len(notes),int(payload.get('source_revision') or 0)))
  downloaded+=1;french+=bool(body.strip())
 if args.require_complete:assert downloaded==expected, f'Incomplete download {book}: {downloaded}/{expected}, French {french}'
 db.execute('INSERT INTO books VALUES(?,?,?,?,?,?,?)',(book,title,author,expected,downloaded,french,f'https://kutub.io/fr/book/{book}'))
 details=args.cache/f'kutub{book}-details.json';source_french=None
 if details.exists():
  data=json.loads(details.read_text(encoding='utf-8'))
  source_french=data.get('total_translated_pages')
  def walk(entries,depth=0):
   for entry in entries:
    location=entry.get('page','').split('/')
    if len(location)==2 and location[1].isdigit():db.execute('INSERT INTO contents(book,page,title,depth) VALUES(?,?,?,?)',(book,int(location[1]),entry['title'],depth))
    walk(entry.get('chapters',[]),depth+1)
  walk(data.get('table_content',[]))
 manifest['tafsirs'].append({'book':book,'expected':expected,'downloaded':downloaded,'french':french,'sourceFrenchCount':source_french,'sha256':digest.hexdigest(),'uniqueSourcePages':len(page_keys),'source':f'https://kutub.io/fr/book/{book}','terms':'https://kutub.io/fr/legal/terms','translation':'AI-assisted French translation provided by Kutub, may contain errors'})
cache.close();db.commit();assert db.execute('PRAGMA integrity_check').fetchone()[0]=='ok';db.close()
(resources/'library.sqlite.staging').replace(resources/'library.sqlite')
(resources/'manifest.json').write_text(json.dumps(manifest,ensure_ascii=False,indent=2)+'\n',encoding='utf-8',newline='\n')
print(json.dumps(manifest,ensure_ascii=True,indent=2))
