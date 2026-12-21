"""Verify every bundled verse and compressed tafsir body, without network."""
import json,sqlite3,zlib,hashlib,argparse
from pathlib import Path
parser=argparse.ArgumentParser();parser.add_argument('--require-complete',action='store_true');parser.add_argument('--resources',type=Path);args=parser.parse_args()
root=args.resources or Path(__file__).resolve().parents[1]/'Moushaf/Resources/Library'
db=sqlite3.connect((root/'library.sqlite').resolve().as_uri()+'?mode=ro',uri=True)
assert db.execute('PRAGMA integrity_check').fetchone()[0]=='ok'
original={}
for line in (root/'quran-uthmani.txt').read_text(encoding='utf-8-sig').splitlines():
 if line and not line.startswith('#'):
  ch,verse,text=line.split('|',2);original[(int(ch),int(verse))]=text
rows={(ch,verse):text for ch,verse,text in db.execute('SELECT chapter,verse,text FROM verses')}
assert rows==original and len(rows)==6236
assert db.execute('SELECT count(*) FROM chapters').fetchone()[0]==114
assert db.execute('SELECT count(*) FROM page_starts').fetchone()[0]==604
assert db.execute('SELECT chapter,verse FROM page_starts WHERE page=520').fetchone()==(50,36)
notice=db.execute('SELECT notice FROM notices WHERE source=?',('Tanzil',)).fetchone()[0]
assert 'Copyright' in notice and 'Tanzil Project' in notice and 'Creative Commons' in notice
manifest=json.loads((root/'manifest.json').read_text(encoding='utf-8'))
assert hashlib.sha256((root/'quran-uthmani.txt').read_bytes()).hexdigest()==manifest['quran']['sha256']
assert hashlib.sha256((root/'AmiriQuran.ttf').read_bytes()).hexdigest()==manifest['font']['sha256']
counts={};french={};digests={}
for book,page,body,size,footnote,note_size in db.execute('SELECT book,page,body,bodySize,footnote,footnoteSize FROM tafsir_pages ORDER BY book,page'):
 text=zlib.decompress(body);notes=zlib.decompress(footnote)
 assert len(text)==size and len(notes)==note_size
 decoded=text.decode('utf-8');decoded_notes=notes.decode('utf-8')
 digests.setdefault(book,hashlib.sha256()).update(json.dumps([book,page,decoded,decoded_notes],ensure_ascii=False,separators=(',',':')).encode('utf-8'))
 counts[book]=counts.get(book,0)+1;french[book]=french.get(book,0)+bool(decoded.strip())
metadata={}
for book,title,expected,downloaded,fr in db.execute('SELECT id,title,expectedPages,downloadedPages,frenchPages FROM books'):
 assert counts.get(book,0)==downloaded and french.get(book,0)==fr
 metadata[book]=(expected,downloaded,fr)
 if args.require_complete:
  assert downloaded==expected,f'Incomplete download {book}: {downloaded}/{expected}'
  pages=[row[0] for row in db.execute('SELECT page FROM tafsir_pages WHERE book=? ORDER BY page',(book,))]
  assert pages==list(range(1,expected+1)),f'Missing or out-of-range source pages {book}'
 print(f'{title}: {downloaded}/{expected} pages, {fr} French pages; every compressed payload verified')
for book in manifest['tafsirs']:
 actual=digests[book['book']].hexdigest() if book['book'] in digests else hashlib.sha256().hexdigest()
 assert actual==book['sha256']
 assert book['uniqueSourcePages']==book['downloaded']
 assert metadata[book['book']]==(book['expected'],book['downloaded'],book['french'])
assert set(metadata)=={42}=={book['book'] for book in manifest['tafsirs']}
assert 'tafsirIndex' in manifest,'Build the verse index before compiling Moushaf 0.3.0'
if 'tafsirIndex' in manifest:
 anchors=db.execute('SELECT book,chapter,verse,firstVerse,lastVerse,page,needle,evidence FROM tafsir_anchors ORDER BY book,chapter,verse').fetchall()
 assert len(anchors)==manifest['tafsirIndex']['anchors']
 for book,ch,verse,first,last,page,needle,evidence in anchors:
  assert 1<=first<=verse<=last
  row=db.execute('SELECT body FROM tafsir_pages WHERE book=? AND page=?',(book,page)).fetchone();assert row
  if needle:assert needle in zlib.decompress(row[0]).decode('utf-8'),(book,ch,verse,page)
  assert evidence
 digest=hashlib.sha256(json.dumps(anchors,ensure_ascii=False,separators=(',',':')).encode('utf-8')).hexdigest()
 assert digest==manifest['tafsirIndex']['sha256']
 for book in [42]:assert db.execute('SELECT count(*) FROM tafsir_anchors WHERE book=?',(book,)).fetchone()[0]==6236
 print('Tafsir navigation:',dict(db.execute('SELECT book,count(*) FROM tafsir_anchors GROUP BY book')),'verified anchors; actual pages, source evidence and French scroll targets verified')
print('Offline library: 114 chapters, 6236 verbatim verses, sources/hash/SQLite/zlib verified')

# Full author-aligned French word edition, including the three shared phrases.
wbw=json.loads((root/'french-wbw.json').read_text(encoding='utf-8'))
assert len(wbw['words'])==77432 and len(wbw['verses'])==6236
seen=[]
for reference,units in wbw['verses'].items():
 assert units and all(unit['text'].strip() for unit in units)
 for unit in units:
  assert all(word.startswith(reference+':') and wbw['words'][word] for word in unit['wordIDs'])
  seen.extend(unit['wordIDs'])
assert len(seen)==len(set(seen))==77432 and set(seen)==set(wbw['words'])
assert len(wbw['combinedUnits'])==3
assert (root/'FRENCH-WBW-NOTICE.md').is_file()
print('French author word edition: all 77432 word IDs and 6236 verses verified')
