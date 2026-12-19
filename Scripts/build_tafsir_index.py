"""Index explicit verse/range headings in downloaded editions. No semantic guesses."""
import argparse,json,re,sqlite3,zlib,shutil,collections,unicodedata,functools,hashlib
from pathlib import Path
parser=argparse.ArgumentParser();parser.add_argument('--cache',type=Path,required=True);parser.add_argument('--require-complete',action='store_true');args=parser.parse_args()
root=Path(__file__).resolve().parents[1]/'Moushaf/Resources/Library'
cache=sqlite3.connect(args.cache/'personal-tafsir-cache.sqlite')
staging=root/'library.index-staging.sqlite';shutil.copyfile(root/'library.sqlite',staging)
db=sqlite3.connect(staging)
counts=dict(db.execute('SELECT id,verseCount FROM chapters'))
db.executescript('DROP TABLE IF EXISTS tafsir_anchors;CREATE TABLE tafsir_anchors(book INTEGER,chapter INTEGER,verse INTEGER,firstVerse INTEGER,lastVerse INTEGER,page INTEGER,needle TEXT,evidence TEXT,PRIMARY KEY(book,chapter,verse));')
digits=str.maketrans('٠١٢٣٤٥٦٧٨٩۰۱۲۳۴۵۶۷۸۹','01234567890123456789')
coverage={};conflicts=[]
def add(book,ch,first,last,page,needle,evidence,*,missing_only=False):
 assert all(isinstance(v,int) for v in [book,ch,first,last,page]) and isinstance(needle,str) and isinstance(evidence,str)
 if ch not in counts or not 1<=first<=last<=counts[ch]:return
 for verse in range(first,last+1):
  old=db.execute('SELECT page,firstVerse,lastVerse FROM tafsir_anchors WHERE book=? AND chapter=? AND verse=?',(book,ch,verse)).fetchone()
  if old and missing_only:continue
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
 text=arabic_key(text.replace('ئ','ء').replace('ؤ','ء')).translate(str.maketrans({'ى':'ي','ء':'','ٱ':'ا'}))
 for old,new in [('صلوة','صلاة'),('زكوة','زكاة'),('حيوة','حياة')]:text=text.replace(old,new)
 # Search equivalence only: optional written/dagger alifs differ between
 # Uthmani Tanzil and the edition's ordinary Arabic quotation orthography.
 return ''.join(c for c in text if '\u0621'<=c<='\u064a' and c!='ا')
def quote_page(book,start,end,needle):
 maximum=2175 if book==42 else 7453
 parts=[];offsets=[];offset=0
 for page in range(max(1,start),min(maximum,end)+1):
  text=quote_key(payload(book,page)['original_text']);parts.append(text);offsets.append((offset,page));offset+=len(text)
 location=''.join(parts).find(needle)
 if location<0:return None
 return next(page for offset,page in reversed(offsets) if offset<=location)
def fragment_page(book,start,end,canonical):
 maximum=2175 if book==42 else 7453
 parts=[];offsets=[];offset=0
 for page in range(max(1,start),min(maximum,end)+1):
  text=quote_key(payload(book,page)['original_text']);parts.append(text);offsets.append((offset,page));offset+=len(text)
 combined=''.join(parts);words=canonical.split()
 for size in [8,6,5,4]:
  if len(words)<=size:continue
  for selected in [words[:size],words[-size:]]:
   phrase=' '.join(selected);needle=quote_key(phrase)
   if len(needle)<18 or combined.count(needle)!=1:continue
   location=combined.index(needle)
   return next(page for offset,page in reversed(offsets) if offset<=location),phrase
 return None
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
  page=quote_page(42,start,max(start+1,end),needle)
  if page:add(42,ch,verse,verse,page,'',f'Full Arabic verse quote matched across Uthmani/ordinary orthography within edition TOC section {ch}:{verse}; source Quran text unchanged')
  else:
   found=fragment_page(42,start,max(start+1,end),canonical)
   if found:add(42,ch,verse,verse,found[0],'',f'Unique Arabic quotation fragment within verified TOC section {ch}:{verse}: {found[1]}')
 # An ordered verse-numbered TOC also defines shared commentary sections.
 # These are explicitly grouped entries, never presented as an exact paragraph.
 assert all(1<=v<=counts[ch] for v,_ in anchors)
 starts=sorted(set(v for v,_ in anchors))
 for verse in range(1,counts[ch]+1):
  if db.execute('SELECT 1 FROM tafsir_anchors WHERE book=42 AND chapter=? AND verse=?',(ch,verse)).fetchone():continue
  preceding=[v for v in starts if v<=verse]
  if not preceding:continue
  first=max(preceding);last=next((v-1 for v in starts if v>first),counts[ch]);page=min(p for v,p in anchors if v==first)
  add(42,ch,first,last,page,'',f'Contents interval: chapter {ch}, ordered verse heading {first}, next heading {last+1 if last<counts[ch] else "end of chapter"}; shared commentary section',missing_only=True)
for ch,count in counts.items():
 for verse in range(1,count+1):
  if db.execute('SELECT 1 FROM tafsir_anchors WHERE book=20855 AND chapter=? AND verse=?',(ch,verse)).fetchone():continue
  before=db.execute('SELECT page FROM tafsir_anchors WHERE book=20855 AND chapter=? AND verse<? ORDER BY verse DESC LIMIT 1',(ch,verse)).fetchone()
  after=db.execute('SELECT page FROM tafsir_anchors WHERE book=20855 AND chapter=? AND verse>? ORDER BY verse LIMIT 1',(ch,verse)).fetchone()
  if not before or not after:continue
  text=db.execute('SELECT text FROM verses WHERE chapter=? AND verse=?',(ch,verse)).fetchone()[0];needle=quote_key(text)
  if len(needle)<12:continue
  page=quote_page(20855,before[0],after[0]+1,needle)
  if page:add(20855,ch,verse,verse,page,'',f'Full Arabic verse quote matched between adjacent verified edition headings {ch}:{verse}; source Quran text unchanged')
  else:
   found=fragment_page(20855,before[0],after[0]+1,text)
   if found:add(20855,ch,verse,verse,found[0],'',f'Unique Arabic quotation fragment between verified headings {ch}:{verse}: {found[1]}')
# The edition discusses 6:86's names inside its preceding numbered section.
# This curated anchor is checked against the unique Quran word and actual source.
if not db.execute('SELECT 1 FROM tafsir_anchors WHERE book=20855 AND chapter=6 AND verse=86').fetchone():
 unique=quote_key('واليسع')
 verses=[v for v,text in db.execute('SELECT verse,text FROM verses WHERE chapter=6') if unique in quote_key(text)]
 assert verses==[86],verses
 source=payload(20855,2569);assert unique in quote_key(source['original_text'])
 french=source.get('corrected_translated_text') or source.get('translated_text') or ''
 paragraph=next((p for p in french.split('\n\n') if re.search(r'Yasa|Élisée',p,re.I)),'')
 add(20855,6,86,86,2569,paragraph.strip()[:90],'Curated edition check: quoted واليسع is unique to 6:86 within this surah; actual discussion on source page 2569, between verified 6:85 and 6:87 headings')
for book in [42,20855]:
 covered=db.execute('SELECT count(*) FROM tafsir_anchors WHERE book=?',(book,)).fetchone()[0]
 missing=[f'{ch}:{verse}' for ch,count in counts.items() for verse in range(1,count+1) if not db.execute('SELECT 1 FROM tafsir_anchors WHERE book=? AND chapter=? AND verse=?',(book,ch,verse)).fetchone()]
 coverage[str(book)]={'covered':covered,'total':6236,'missing':missing}
 print(book,'covered',covered,'missing',len(missing),'sample',missing[:35])
 if args.require_complete:assert not missing,(book,missing)
print('Overlapping source headings resolved by the narrower interval / first page:',len(conflicts))
all_anchors=db.execute('SELECT book,chapter,verse,firstVerse,lastVerse,page,needle,evidence FROM tafsir_anchors ORDER BY book,chapter,verse').fetchall()
manifest=json.loads((root/'manifest.json').read_text(encoding='utf-8'))
manifest['tafsirIndex']={'anchors':len(all_anchors),'versesPerBook':6236,'sha256':hashlib.sha256(json.dumps(all_anchors,ensure_ascii=False,separators=(',',':')).encode('utf-8')).hexdigest(),'sharedContentsSections':sum(row[7].startswith('Contents interval') for row in all_anchors)}
db.commit();assert db.execute('PRAGMA integrity_check').fetchone()[0]=='ok';db.close();cache.close()
staging.replace(root/'library.sqlite')
(root/'manifest.json').write_text(json.dumps(manifest,ensure_ascii=False,indent=2)+'\n',encoding='utf-8',newline='\n')
(root/'tafsir-index-report.json').write_text(json.dumps({'coverage':coverage,'conflicts':conflicts},ensure_ascii=False,indent=2),encoding='utf-8',newline='\n')
