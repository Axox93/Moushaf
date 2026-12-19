"""Import public QUL previews + original TTFs into the local SQLite/vector corpus.

No sign-in bypass. Optional licensed Unicode/French enrichment joins stable word IDs.
Run --help. FontTools version is pinned in requirements.txt.
"""
import json, re, sqlite3, hashlib, shutil, sys, argparse, urllib.request, os, html as html_module,zlib,struct
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from fontTools.ttLib import TTFont
from fontTools.pens.basePen import BasePen

ROOT=Path(__file__).resolve().parents[1]
parser=argparse.ArgumentParser(description=__doc__)
parser.add_argument('--pages',default='1,2,520,523,604',help='Comma separated pages, or all (604 pages, large download)')
parser.add_argument('--input',type=Path,required=True,help='Cache containing pageN.html and pN.ttf')
parser.add_argument('--download',action='store_true',help='Download missing files from the documented public URLs')
parser.add_argument('--output',type=Path,default=ROOT/'Moushaf/Resources/Corpus')
parser.add_argument('--enrichment',type=Path,help='JSON mapping stable IDs to licensed unicode/french and explicit kind; see IMPORT.md')
parser.add_argument('--rights-confirmed',action='store_true',help='Required for new downloads or enrichment; confirm applicable non-commercial terms and data rights')
parser.add_argument('--layout-db',type=Path,help='Optional authorized QUL layout SQLite, pages table')
parser.add_argument('--script-db',type=Path,help='Matching authorized QUL script SQLite, words table')
parser.add_argument('--location-column',default='location')
parser.add_argument('--glyph-column',default='text')
parser.add_argument('--kind-column',default='char_type_name',help='Explicit word/end discriminator; adapt to inspected schema, never infer from glyph code')
parser.add_argument('--accept-source-update',action='store_true',help='Accept an intentional font or normalized page change against the shipped manifest')
parser.add_argument('--compress-vectors',action='store_true',help='Store exact outlines as length-prefixed zlib JSON')
args=parser.parse_args()
lock_path=ROOT/'Moushaf/Resources/Corpus/manifest.json'
lock=json.loads(lock_path.read_text()) if lock_path.exists() else {}
font_hashes={s['page']:s['sha256'] for s in lock.get('sources',[]) if s['type']=='font'}
semantic_hashes={p['page']:p.get('semanticSha256') for p in lock.get('pages',[])}
pages=list(range(1,605)) if args.pages=='all' else sorted(set(map(int,args.pages.split(','))))
assert pages and all(1<=p<=604 for p in pages), 'Pages must be within 1...604'
if (args.download or args.enrichment or args.layout_db or args.script_db) and not args.rights_confirmed:
    parser.error('Review Documentation/SOURCES.md, then explicitly pass --rights-confirmed for the resources you may use.')
args.input.mkdir(parents=True,exist_ok=True)
official_sources=[]
if args.layout_db or args.script_db:
    if not(args.layout_db and args.script_db):parser.error('Provide both --layout-db and --script-db')
    for column in [args.location_column,args.glyph_column,args.kind_column]:
        if not re.fullmatch(r'[A-Za-z_][A-Za-z0-9_]*',column):parser.error('Unsafe column identifier')
    layout=sqlite3.connect(f'file:{args.layout_db.resolve().as_posix()}?mode=ro',uri=True)
    script=sqlite3.connect(f'file:{args.script_db.resolve().as_posix()}?mode=ro',uri=True)
    required={'id',args.location_column,args.glyph_column,args.kind_column}
    available={row[1] for row in script.execute('PRAGMA table_info(words)')}
    if not required<=available:
        parser.error(f'Script schema requires adaptation. Available words columns: {sorted(available)}. Required: {sorted(required)}. Do not guess end-marker types; supply a verified discriminator.')
    for page in pages:
        chunks=[]
        rows=layout.execute('SELECT line_number,line_type,is_centered,first_word_id,last_word_id,surah_number FROM pages WHERE page_number=? ORDER BY line_number',(page,)).fetchall()
        for line,kind,centered,first,last,chapter in rows:
            if page<=2 and line>8:continue
            if kind not in ['ayah','surah_name','basmallah']:raise ValueError(f'Unsupported layout kind {kind}')
            klass='line--surah-name' if kind=='surah_name' else 'line--bismillah' if kind=='basmallah' else ''
            chunks.append(f'<div class="line-container" data-line="{line}"><div class="line {klass} {"line--center" if centered else ""}">')
            if kind=='surah_name':chunks.append(f'surah{int(chapter):03d}')
            if kind=='ayah':
                words=script.execute(f'SELECT id,"{args.location_column}","{args.glyph_column}","{args.kind_column}" FROM words WHERE id BETWEEN ? AND ? ORDER BY id',(first,last)).fetchall()
                if len(words)!=last-first+1:raise ValueError(f'Missing words at page {page}, line {line}')
                for id,location,glyph,word_kind in words:
                    if word_kind not in ['word','end']:raise ValueError(f'Unrecognized word type {word_kind}')
                    if not re.fullmatch(r'\d+:\d+:\d+',location):raise ValueError(f'Invalid stable location {location}')
                    chunks.append(f'<span class="char char-{word_kind}" data-word-id="{id}" data-location="{location}"><a>{html_module.escape(glyph)}</a></span>')
            chunks.append('</div></div>')
        (args.input/f'page{page}.html').write_text(''.join(chunks),encoding='utf-8')
    layout.close();script.close()
    for path in [args.layout_db,args.script_db]:official_sources.append({'filename':path.name,'sha256':hashlib.sha256(path.read_bytes()).hexdigest()})
def acquire(page):
    sources=[(f'page{page}.html',f'https://qul.tarteel.ai/mushaf_layouts/19?page_number={page}'),(f'p{page}.ttf',f'https://static-cdn.tarteel.ai/qul/fonts/quran_fonts/v4-tajweed/ttf/p{page}.ttf')]
    for name,url in sources:
        target=args.input/name
        if target.exists():continue
        if not args.download:raise FileNotFoundError(target)
        request=urllib.request.Request(url,headers={'User-Agent':'Moushaf development resource importer/0.1'})
        with urllib.request.urlopen(request,timeout=60) as response:data=response.read()
        if name.endswith('.ttf') and data[:4] not in [b'\x00\x01\x00\x00',b'OTTO']:raise ValueError('Not a font: '+url)
        if name.endswith('.html') and b'data-line=' not in data:raise ValueError('Not a public page preview: '+url)
        temporary=target.with_suffix(target.suffix+'.tmp');temporary.write_bytes(data);temporary.replace(target)
with ThreadPoolExecutor(max_workers=4) as pool:list(pool.map(acquire,pages))
RES=args.output
RES.mkdir(parents=True,exist_ok=True)
class PathPen(BasePen):
    def __init__(self,gs): super().__init__(gs); self.ops=[]
    def _moveTo(self,p): self.ops.append(['m',*p])
    def _lineTo(self,p): self.ops.append(['l',*p])
    def _curveToOne(self,a,b,c): self.ops.append(['c',*a,*b,*c])
    def _closePath(self): self.ops.append(['z'])
    def _endPath(self): pass

temporary_db=RES/'corpus.sqlite.staging'
if temporary_db.exists():temporary_db.unlink()
db=sqlite3.connect(temporary_db)
db.executescript('DROP TABLE IF EXISTS lines; DROP TABLE IF EXISTS words; CREATE TABLE lines(page INTEGER, number INTEGER, kind TEXT, centered INTEGER, chapter INTEGER, PRIMARY KEY(page,number)); CREATE TABLE words(id TEXT PRIMARY KEY, globalID INTEGER, page INTEGER, line INTEGER, chapter INTEGER, verse INTEGER, position INTEGER, kind TEXT, glyph TEXT, unicode TEXT, french TEXT); CREATE INDEX word_page ON words(page,line);')
manifest={'schema':1,'layout':19,'pages':[],'sources':[]}
for page in pages:
    html=(args.input/f'page{page}.html').read_text(encoding='utf-8')
    f=TTFont(args.input/f'p{page}.ttf'); gs=f.getGlyphSet(); cmap=f.getBestCmap()
    font_hash=hashlib.sha256((args.input/f'p{page}.ttf').read_bytes()).hexdigest()
    if page in font_hashes and font_hash!=font_hashes[page] and not args.accept_source_update:raise ValueError(f'Font changed on page {page}. Review before --accept-source-update.')
    if 'COLR' not in f or f['COLR'].version!=0:raise ValueError(f'Unsupported COLR format on page {page}')
    layers={}; palette=f['CPAL'].palettes[0]
    for cp,name in cmap.items():
        painted=[]
        for layer in f['COLR'].ColorLayers.get(name,[]):
            pen=PathPen(gs); gs[layer.name].draw(pen)
            color=palette[layer.colorID] if layer.colorID!=65535 else None
            painted.append({'color':[color.red/255,color.green/255,color.blue/255,color.alpha/255] if color else [0,0,0,1], 'ops':pen.ops})
        if not painted:
            pen=PathPen(gs);gs[name].draw(pen);painted=[{'color':[0,0,0,1],'ops':pen.ops}]
        layers[str(cp)]={'advance':f['hmtx'][name][0],'layers':painted}
    vector={'unitsPerEm':f['head'].unitsPerEm,'ascent':f['hhea'].ascent,'descent':f['hhea'].descent,'glyphs':layers}
    vector_data=json.dumps(vector,separators=(',',':')).encode('utf-8')
    if args.compress_vectors:(RES/f'p{page}-vectors.json.zlib').write_bytes(struct.pack('<I',len(vector_data))+zlib.compress(vector_data,9))
    else:(RES/f'p{page}-vectors.json').write_bytes(vector_data)
    shutil.copyfile(args.input/f'p{page}.ttf',RES/f'p{page}.ttf')
    sections=re.split(r'<div class="line-container" data-line="(\d+)">',html)
    count=0
    for i in range(1,len(sections),2):
        line=int(sections[i]); block=sections[i+1].split('<style>')[0]
        if page<=2 and line>8: continue
        kind='surah_name' if 'line--surah-name' in block else 'basmallah' if 'line--bismillah' in block else 'ayah'
        chapter=re.search(r'surah(\d{3})',block)
        db.execute('INSERT INTO lines VALUES(?,?,?,?,?)',(page,line,kind,int('line--center' in block),int(chapter[1]) if chapter else None))
        for m in re.finditer(r'<span class="char\s+([^"<>]*)"(.*?)</span>',block,re.S):
            attrs=m[2]; loc=re.search(r'data-location="(\d+):(\d+):(\d+)"',attrs)
            glob=re.search(r'data-word-id="(\d+)"',attrs)
            text=re.search(r'<a[^>]*>\s*([^<>]+?)\s*</a>',attrs,re.S)
            if not (loc and glob and text): raise ValueError(f'Unrecognized word {page}:{line}')
            glyph=html_module.unescape(text[1].strip()); assert all(ord(c) in cmap for c in glyph)
            ch,v,pos=map(int,loc.groups()); id=f'{ch}:{v}:{pos}'
            db.execute('INSERT INTO words VALUES(?,?,?,?,?,?,?,?,?,?,?)',(id,int(glob[1]),page,line,ch,v,pos,'end' if 'char-end' in m[1] else 'word',glyph,None,None));count+=1
    line_count=db.execute('SELECT count(*) FROM lines WHERE page=?',(page,)).fetchone()[0]
    if count==0 or line_count!=(8 if page<=2 else 15):raise ValueError(f'Invalid line/word count on page {page}')
    normalized={'lines':db.execute('SELECT number,kind,centered,chapter FROM lines WHERE page=? ORDER BY number',(page,)).fetchall(),'words':db.execute('SELECT id,line,chapter,verse,position,kind,glyph FROM words WHERE page=? ORDER BY line,chapter,verse,position',(page,)).fetchall()}
    semantic_hash=hashlib.sha256(json.dumps(normalized,ensure_ascii=False,separators=(',',':')).encode()).hexdigest()
    if semantic_hashes.get(page) and semantic_hash!=semantic_hashes[page] and not args.accept_source_update:raise ValueError(f'Normalized layout/glyphs changed on page {page}. Review before --accept-source-update.')
    manifest['pages'].append({'page':page,'words':count,'fontPostScript':f['name'].getDebugName(6),'colrVersion':f['COLR'].version,'semanticSha256':semantic_hash})
    if page%20==0 or page==pages[-1]:print(f'Imported QPC page {page}: {count} words/end markers',flush=True)
    for typ,path,url in [('font',RES/f'p{page}.ttf',f'https://static-cdn.tarteel.ai/qul/fonts/quran_fonts/v4-tajweed/ttf/p{page}.ttf'),('public-preview',args.input/f'page{page}.html',f'https://qul.tarteel.ai/mushaf_layouts/19?page_number={page}')]:
        manifest['sources'].append({'type':typ,'page':page,'url':url,'sha256':hashlib.sha256(path.read_bytes()).hexdigest()})
if args.enrichment:
    data=json.loads(args.enrichment.read_text(encoding='utf-8-sig'))
    assert data.get('source') and data.get('license'), 'Enrichment must declare source and license'
    for location,word in data['words'].items():
        assert re.fullmatch(r'\d+:\d+:\d+',location)
        unicode=word.get('unicode');french=word.get('french')
        if unicode:assert not any(0xE000<=ord(c)<=0xF8FF or 0xFB50<=ord(c)<=0xFDFF for c in unicode), 'Glyph code cannot be copied as Unicode text'
        db.execute('UPDATE words SET unicode=?,french=? WHERE id=?',(unicode,french,location))
    manifest['enrichment']={'source':data['source'],'license':data['license'],'sha256':hashlib.sha256(args.enrichment.read_bytes()).hexdigest()}
if official_sources:
    manifest['officialSQLite']=official_sources
    for source in manifest['sources']:
        if source['type']=='public-preview':source['type']='official-sqlite-derived';source.pop('url',None)
db.commit()
assert db.execute('PRAGMA integrity_check').fetchone()[0]=='ok'
db.close()
os.replace(temporary_db,RES/'corpus.sqlite')
(RES/'manifest.json').write_text(json.dumps(manifest,indent=2),encoding='utf-8')
print(json.dumps(manifest['pages'],indent=2))
