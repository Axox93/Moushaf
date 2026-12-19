"""Index explicit verse/range headings in downloaded editions. No semantic guesses."""
import argparse,json,re,sqlite3,zlib,shutil,collections,unicodedata,functools
from pathlib import Path
parser=argparse.ArgumentParser();parser.add_argument('--cache',type=Path,required=True);args=parser.parse_args()
root=Path(__file__).resolve().parents[1]/'Moushaf/Resources/Library'
cache=sqlite3.connect(args.cache/'personal-tafsir-cache.sqlite')
staging=root/'library.index-staging.sqlite';shutil.copyfile(root/'library.sqlite',staging)
db=sqlite3.connect(staging)
counts=dict(db.execute('SELECT id,verseCount FROM chapters'))
db.executescript('DROP TABLE IF EXISTS tafsir_anchors;CREATE TABLE tafsir_anchors(book INTEGER,chapter INTEGER,verse INTEGER,firstVerse INTEGER,lastVerse INTEGER,page INTEGER,needle TEXT,evidence TEXT,PRIMARY KEY(book,chapter,verse));')
digits=str.maketrans('٠١٢٣٤٥٦٧٨٩۰۱۲۳۴۵۶۷۸۹','01234567890123456789')
coverage={};conflicts=[]
def add(book,ch,first,last,page,needle,evidence):
 if ch not in counts or not 1<=first<=last<=counts[ch]:return
 for verse in range(first,last+1):
  old=db.execute('SELECT page,firstVerse,lastVerse FROM tafsir_anchors WHERE book=? AND chapter=? AND verse=?',(book,ch,verse)).fetchone()
  if old and old!=(page,first,last):
   conflicts.append((book,ch,verse,old,(page,first,last)))
   if old[2]-old[1]<=last-first:continue
   db.execute('DELETE FROM tafsir_anchors WHERE book=? AND chapter=? AND verse=?',(book,ch,verse))
  db.execute('INSERT OR IGNORE INTO tafsir_anchors VALUES(?,?,?,?,?,?,?,?)',(book,ch,verse,first,last,page,needle,evidence))
@functools.lru_cache(maxsize=1500)
def payload(book,page):return json.loads(zlib.decompress(cache.execute('SELECT payload FROM pages WHERE book=? AND page=?',(book,page)).fetchone()[0]))
details=json.loads((args.cache/'kutub42-details.json').read_text(encoding='utf-8'))
suras=[]
for entry in details['table_content']:
 match=re.match(r'^(\d+)\.\s',entry['title'])
 if match:suras.append((int(match[1]),int(entry['page'].split('/')[1])))
assert [ch for ch,_ in suras]==list(range(1,115))
numeric=re.compile(r'﴿\s*(\d+(?:\s*[-–—،,]\s*\d+)*)\s*﴾')
def numbers(text):
 values=[]
 for group in re.split(r'\s*(?:[,،]|\bet\b)\s*',text):
  parts=re.split(r'\s*(?:[-–—]|\bà\b)\s*',group)
  if len(parts)==1:values.append(int(parts[0]))
  elif len(parts)==2 and int(parts[0])<=int(parts[1]):values.extend(range(int(parts[0]),int(parts[1])+1))
 return sorted(set(values))
def add_values(book,ch,values,page,needle,evidence):
 if not values:return
 if values==list(range(values[0],values[-1]+1)):add(book,ch,values[0],values[-1],page,needle,evidence)
 else:
  for verse in values:add(book,ch,verse,verse,page,needle,evidence)
for i,(ch,start) in enumerate(suras):
 end=suras[i+1][1] if i+1<len(suras) else 2176
 for page in range(start,end):
  source=payload(42,page);original=source['original_text'].translate(digits)
  french=source.get('corrected_translated_text') or source.get('translated_text') or ''
  for match in numeric.finditer(original):
   values=numbers(match[1]);first=values[0];last=values[-1]
   fr_pattern=r'(?m)(?:^|\s)\(\s*'+str(first)+(r'\s*[-–—à,،]\s*'+str(last) if last!=first else '')+r'\s*\)'
   fr=re.search(fr_pattern,french)
   add_values(42,ch,values,page,fr[0].strip() if fr else '',f'Original numeric heading: {match[0].strip()}; chapter from edition contents {ch}')
details=json.loads((args.cache/'kutub20855-details.json').read_text(encoding='utf-8'))
reference=re.compile(r'\((\d{1,3})\)\s*[:：]\s*(?:les?\s+)?versets?\s*(\d+)(?:\s*(?:à|[-–—])\s*(\d+))?',re.I)
generic=re.compile(r'\bversets?\s*(?:n[°o]\s*)?(\d+(?:\s*(?:à|[-–—]|,|،|et)\s*\d+)*)',re.I)
def walk(entries,context=None):
 for entry in entries:
  title=entry['title'];match=reference.search(title.translate(digits))
  generic_match=generic.search(title.translate(digits))
  if generic_match and (match or context):
   ch=int(match[1]) if match else context
   values=numbers(generic_match[1]);first,last=values[0],values[-1];page=int(entry['page'].split('/')[1])
   french=payload(20855,page).get('corrected_translated_text') or payload(20855,page).get('translated_text') or ''
   line=next((line.strip() for line in french.splitlines() if (m:=generic.search(line.translate(digits))) and numbers(m[1])==values),'')
   add_values(20855,ch,values,page,line,title)
  walk(entry.get('chapters',[]),context)
def reference_chapters(entries):
 result=set()
 for entry in entries:
  if match:=reference.search(entry['title'].translate(digits)):result.add(int(match[1]))
  result.update(reference_chapters(entry.get('chapters',[])))
 return result
assert len(details['table_content'][2:])==114
walk(details['table_content'][:2])
for ch,entry in enumerate(details['table_content'][2:],1):
 ids=reference_chapters(entry.get('chapters',[]));assert ch in ids,(ch,entry['title'],ids)
 walk([entry],ch)
def arabic_key(text):
 return ''.join(c for c in unicodedata.normalize('NFD',text.translate(digits)) if unicodedata.category(c)!='Mn' and c!='ـ')
arabic_heading=re.compile(r'\[+\s*سورة.{0,90}?\((\d{1,3})\)\s*[:：]\s*(?:الايات|الاية|ايات|اية)\s*(\d+(?:\s*(?:الى|الي|[-–—،,]|و)\s*\d+)*)\s*\]+',re.S)
for page, in cache.execute('SELECT page FROM pages WHERE book=20855 ORDER BY page'):
 source=payload(20855,page)
 for match in arabic_heading.finditer(arabic_key(source['original_text'])):
  ch=int(match[1]);raw=re.sub(r'الى|الي','-',match[2]);raw=raw.replace('و',',');values=numbers(raw)
  french=source.get('corrected_translated_text') or source.get('translated_text') or ''
  direct=re.compile(r'\('+str(ch)+r'\s*:\s*'+str(values[0])+r'(?:\D|$)')
  line=next((line.strip() for line in french.splitlines() if ((m:=generic.search(line.translate(digits))) and numbers(m[1])==values) or direct.search(line)), '')
  add_values(20855,ch,values,page,line,'Original edition heading: '+match[0].strip())
# Source TOC numbers explicitly identify verses even when a numeric heading was
# omitted from the extracted paragraph. Remaining gaps need a full Arabic quote
# match within that TOC section; a nearest preceding number alone is never used.
sadi=json.loads((args.cache/'kutub42-details.json').read_text(encoding='utf-8'))
def quote_key(text):
 text=arabic_key(text).translate(str.maketrans({'ى':'ي','ؤ':'و','ئ':'ي','ء':'','ٱ':'ا'}))
 for old,new in [('صلوة','صلاة'),('زكوة','زكاة'),('حيوة','حياة')]:text=text.replace(old,new)
 # Search equivalence only: optional written/dagger alifs differ between
 # Uthmani Tanzil and the edition's ordinary Arabic quotation orthography.
 return ''.join(c for c in text if '\u0621'<=c<='\u064a' and c!='ا')
for entry in sadi['table_content']:
 match=re.match(r'^(\d+)\.\s',entry['title'])
 if not match:continue
 ch=int(match[1]);anchors=[(int(e['title']),int(e['page'].split('/')[1])) for e in entry.get('chapters',[]) if e['title'].isdigit()]
 for verse,page in anchors:
  if not db.execute('SELECT 1 FROM tafsir_anchors WHERE book=42 AND chapter=? AND verse=?',(ch,verse)).fetchone():add(42,ch,verse,verse,page,'',f'Edition contents: {entry["title"]} / {verse}')
 for verse in range(1,counts[ch]+1):
  if db.execute('SELECT 1 FROM tafsir_anchors WHERE book=42 AND chapter=? AND verse=?',(ch,verse)).fetchone():continue
  prior=[(v,p) for v,p in anchors if v<=verse];following=[(v,p) for v,p in anchors if v>verse]
  if not prior:continue
  start=max(prior,key=lambda item:item[0])[1];end=min(following,key=lambda item:item[0])[1] if following else next((p for chapter,p in suras if chapter==ch+1),2176)
  canonical=db.execute('SELECT text FROM verses WHERE chapter=? AND verse=?',(ch,verse)).fetchone()[0]
  needle=quote_key(canonical)
  if len(needle)<12:continue
  for page in range(start,max(start+1,end)):
   if needle in quote_key(payload(42,page)['original_text']):
    add(42,ch,verse,verse,page,'',f'Full Arabic verse quote matched across Uthmani/written-alif variants within edition TOC section {ch}:{verse}; source Quran text unchanged');break
for ch,count in counts.items():
 for verse in range(1,count+1):
  if db.execute('SELECT 1 FROM tafsir_anchors WHERE book=20855 AND chapter=? AND verse=?',(ch,verse)).fetchone():continue
  before=db.execute('SELECT page FROM tafsir_anchors WHERE book=20855 AND chapter=? AND verse<? ORDER BY verse DESC LIMIT 1',(ch,verse)).fetchone()
  after=db.execute('SELECT page FROM tafsir_anchors WHERE book=20855 AND chapter=? AND verse>? ORDER BY verse LIMIT 1',(ch,verse)).fetchone()
  if not before or not after:continue
  text=db.execute('SELECT text FROM verses WHERE chapter=? AND verse=?',(ch,verse)).fetchone()[0];needle=quote_key(text)
  if len(needle)<12:continue
  for page in range(before[0],after[0]+1):
   if needle in quote_key(payload(20855,page)['original_text']):
    add(20855,ch,verse,verse,page,'',f'Full Arabic verse quote matched between adjacent verified edition headings {ch}:{verse}; source Quran text unchanged');break
for book in [42,20855]:
 covered=db.execute('SELECT count(*) FROM tafsir_anchors WHERE book=?',(book,)).fetchone()[0]
 missing=[f'{ch}:{verse}' for ch,count in counts.items() for verse in range(1,count+1) if not db.execute('SELECT 1 FROM tafsir_anchors WHERE book=? AND chapter=? AND verse=?',(book,ch,verse)).fetchone()]
 coverage[str(book)]={'covered':covered,'total':6236,'missing':missing}
 print(book,'covered',covered,'missing',len(missing),'sample',missing[:35])
print('Conflicting headings:',len(conflicts),conflicts[:8])
db.commit();assert db.execute('PRAGMA integrity_check').fetchone()[0]=='ok';db.close();cache.close()
staging.replace(root/'library.sqlite')
(root/'tafsir-index-report.json').write_text(json.dumps({'coverage':coverage,'conflicts':conflicts},ensure_ascii=False,indent=2),encoding='utf-8',newline='\n')
