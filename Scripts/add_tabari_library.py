"""Append a complete public Tabari edition, preserving existing corpus/index.

Only original primary quote headings verified against the canonical chapter are
indexed. Missing anchors stay missing; no nearest-page or introductory fallback.
"""
import argparse,bisect,hashlib,json,re,shutil,sqlite3,unicodedata,zlib
from pathlib import Path
parser=argparse.ArgumentParser();parser.add_argument('--cache',type=Path,required=True);args=parser.parse_args()
root=Path(__file__).resolve().parents[1]/'Moushaf/Resources/Library'
cache=sqlite3.connect((args.cache/'personal-tafsir-cache.sqlite').resolve().as_uri()+'?mode=ro',uri=True)
details=json.loads((args.cache/'kutub7798-details.json').read_text(encoding='utf-8'))
expected=16700
pages=[r[0] for r in cache.execute('SELECT page FROM pages WHERE book=7798 ORDER BY page')]
if pages!=list(range(1,expected+1)):raise SystemExit(f'Complete source required: {len(pages)}/{expected}. Existing app library unchanged.')
staging=root/'library.tabari-staging.sqlite';shutil.copyfile(root/'library.sqlite',staging)
db=sqlite3.connect(staging)
db.execute('DELETE FROM books WHERE id=7798');db.execute('DELETE FROM tafsir_pages WHERE book=7798');db.execute('DELETE FROM contents WHERE book=7798');db.execute('DELETE FROM tafsir_anchors WHERE book=7798')
db.execute('CREATE TABLE IF NOT EXISTS tafsir_boundaries(book INTEGER,startPage INTEGER,startNeedle TEXT,endPage INTEGER,endNeedle TEXT,PRIMARY KEY(book,startPage,startNeedle))')
db.execute('DELETE FROM tafsir_boundaries WHERE book=7798')
chapters=details['table_content'][4:]
assert len(chapters)==114
starts=[int(entry['page'].split('/')[1]) for entry in chapters]
assert starts==sorted(starts) and starts[0]==315 and starts[-1]==16697
digits=str.maketrans('٠١٢٣٤٥٦٧٨٩۰۱۲۳۴۵۶۷۸۹','01234567890123456789')
def key(text):
    text=text.replace('ٱ','ا').replace('ئ','ء').replace('ؤ','ء').replace('ى','ي')
    text=''.join(c for c in unicodedata.normalize('NFD',text) if not unicodedata.combining(c))
    for old,new in [('صلوة','صلاة'),('زكوة','زكاة'),('حيوة','حياة')]:text=text.replace(old,new)
    return ''.join(c for c in text if '\u0621'<=c<='\u064a' and c not in 'اءـ')
canonical={}
for c,v,text in db.execute('SELECT chapter,verse,text FROM verses'):
    canonical.setdefault(c,{})[v]=key(text)
digest=hashlib.sha256();keys=set();french=0;heading_count=0;source_headings=[];indexed=[]
for page,packed,source_hash in cache.execute('SELECT page,payload,sha256 FROM pages WHERE book=7798 ORDER BY page'):
    raw=zlib.decompress(packed);assert hashlib.sha256(raw).hexdigest()==source_hash
    source=json.loads(raw);assert source['page_key'] not in keys;keys.add(source['page_key'])
    text=source.get('corrected_translated_text') or source.get('translated_text') or '';footnote=source.get('translated_footnote') or ''
    assert isinstance(text,str) and isinstance(footnote,str)
    body=text.encode('utf-8');notes=footnote.encode('utf-8');french+=bool(text.strip())
    digest.update(json.dumps([7798,page,text,footnote],ensure_ascii=False,separators=(',',':')).encode('utf-8'))
    db.execute('INSERT INTO tafsir_pages VALUES(?,?,?,?,?,?,?,?,?)',(7798,page,str(source.get('current_page') or ''),str(source.get('current_tome') or ''),zlib.compress(body,9),len(body),zlib.compress(notes,9),len(notes),int(source.get('source_revision') or 0)))
    if page<starts[0]:continue
    chapter=bisect.bisect_right(starts,page)
    original=''.join(c for c in unicodedata.normalize('NFD',source.get('original_text','').translate(digits)) if not unicodedata.combining(c))
    primary=list(re.finditer(r'القول\s+في\s+تاويل.{0,180}?﴿(.{1,4000}?)﴾',original,re.S))
    french_headings=[p.strip() for p in text.split('\n\n') if re.match(r'^(?:(?:L[’\u0027]|Examen de l[’\u0027])\s*)?(?:interprétation|explication|commentaire)\s+(?:de|sur)\s+(?:sa|la)\s+parole',p.strip(),re.I)]
    # Pair only equal, ordered lists of explicit primary headings in both
    # languages. A page's first paragraph is never a substitute for its heading.
    paired=len(primary)==len(french_headings)
    for ordinal,match in enumerate(primary):
        needle=french_headings[ordinal] if paired else ''
        source_headings.append((page,needle))
        if not needle:continue
        quote=match[1];quoted=key(quote)
        numbers=[int(n) for n in re.findall(r'\(\s*(\d{1,3})\s*\)',quote)]
        verified=[v for v in numbers if v in canonical[chapter] and canonical[chapter][v] and canonical[chapter][v] in quoted]
        if not verified:
            verified=[v for v,value in canonical[chapter].items() if value==quoted]
        if not verified:continue
        first,last=min(verified),max(verified)
        if verified!=list(range(first,last+1)):continue
        heading_count+=1
        indexed.append((page,needle,len(source_headings)-1))
        for verse in verified:
            db.execute('INSERT OR IGNORE INTO tafsir_anchors VALUES(?,?,?,?,?,?,?,?)',(7798,chapter,verse,first,last,page,needle,'Explicit original Tabari primary quotation heading; chapter verified by ordered 114-surah edition TOC; canonical verse text matched; no nearest-page inference'))

for page,needle,ordinal in indexed:
    end_page,end_needle=source_headings[ordinal+1] if ordinal+1<len(source_headings) else (expected+1,'')
    # An unaligned later heading on the same page cannot be trimmed reliably.
    if end_page==page and not end_needle:
        db.execute('DELETE FROM tafsir_anchors WHERE book=7798 AND page=? AND needle=?',(page,needle));continue
    db.execute('INSERT OR REPLACE INTO tafsir_boundaries VALUES(?,?,?,?,?)',(7798,page,needle,end_page,end_needle))
db.execute('INSERT INTO books VALUES(?,?,?,?,?,?,?)',(7798,details['translated_book_title'],details['translated_book_author'],expected,len(pages),french,'https://kutub.io/fr/book/7798'))
def walk(entries,depth=0):
    for entry in entries:
        location=entry.get('page','').split('/')
        if len(location)==2 and location[1].isdigit():db.execute('INSERT INTO contents(book,page,title,depth) VALUES(?,?,?,?)',(7798,int(location[1]),entry['title'],depth))
        walk(entry.get('chapters',[]),depth+1)
walk(details['table_content'])
anchors=db.execute('SELECT book,chapter,verse,firstVerse,lastVerse,page,needle,evidence FROM tafsir_anchors ORDER BY book,chapter,verse').fetchall()
missing=[f'{c}:{v}' for c,verses in canonical.items() for v in verses if not db.execute('SELECT 1 FROM tafsir_anchors WHERE book=7798 AND chapter=? AND verse=?',(c,v)).fetchone()]
manifest=json.loads((root/'manifest.json').read_text(encoding='utf-8'))
manifest['tafsirs']=[b for b in manifest['tafsirs'] if b['book']!=7798]+[{'book':7798,'expected':expected,'downloaded':len(pages),'french':french,'sourceFrenchCount':details.get('total_translated_pages'),'sha256':digest.hexdigest(),'uniqueSourcePages':len(keys),'source':'https://kutub.io/fr/book/7798','terms':'https://kutub.io/fr/legal/terms','translation':'AI-assisted French translation provided by Kutub, may contain errors'}]
manifest['tafsirIndex']['anchors']=len(anchors)
manifest['tafsirIndex']['sha256']=hashlib.sha256(json.dumps(anchors,ensure_ascii=False,separators=(',',':')).encode('utf-8')).hexdigest()
manifest['tafsirIndex']['tabariVerifiedVerses']=6236-len(missing)
db.commit();assert db.execute('PRAGMA integrity_check').fetchone()[0]=='ok';db.close();staging.replace(root/'library.sqlite')
(root/'manifest.json').write_text(json.dumps(manifest,ensure_ascii=False,indent=2)+'\n',encoding='utf-8')
(root/'tabari-index-report.json').write_text(json.dumps({'verifiedPrimaryHeadings':heading_count,'covered':6236-len(missing),'missing':missing,'fallback':'Unavailable commentary; never book introduction'},ensure_ascii=False,indent=2),encoding='utf-8')
print('Tabari pages',len(pages),'French',french,'verified verse anchors',6236-len(missing),'missing',len(missing))
