"""Offline corpus and Xcode structure checks. Python 3, no dependencies."""
import json,sqlite3,hashlib,unittest,re,plistlib,zlib,struct,argparse,sys
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
parser=argparse.ArgumentParser(add_help=False);parser.add_argument('--corpus-dir',type=Path);parser.add_argument('--library-dir',type=Path);args,unittest_args=parser.parse_known_args()
RES=args.corpus_dir or ROOT/'Moushaf/Resources/Corpus'
LIB=args.library_dir or ROOT/'Moushaf/Resources/Library'
class CorpusChecks(unittest.TestCase):
    @classmethod
    def setUpClass(cls):cls.db=sqlite3.connect((RES/'corpus.sqlite').resolve().as_uri()+'?mode=ro',uri=True)
    @classmethod
    def tearDownClass(cls):cls.db.close()
    def test_sqlite_integrity(self):self.assertEqual(self.db.execute('PRAGMA integrity_check').fetchone()[0],'ok')
    def test_complete_pages_and_canonical_verse_endings(self):
        self.assertEqual([r[0] for r in self.db.execute('SELECT DISTINCT page FROM lines ORDER BY page')],list(range(1,605)))
        library=sqlite3.connect(LIB/'library.sqlite')
        expected=set(library.execute('SELECT chapter,verse FROM verses'))
        actual=list(self.db.execute('SELECT chapter,verse FROM words WHERE kind="end"'))
        self.assertEqual(len(actual),6236);self.assertEqual(set(actual),expected)
        library.close()
    def test_navigation_uses_actual_qpc_pagination(self):
        navigation=json.loads((LIB/'navigation.json').read_text(encoding='utf-8'))
        self.assertEqual(navigation['pageLayout'],19);self.assertEqual(len(navigation['pageStarts']),604)
        for division in navigation['pageStarts']:
            start=self.db.execute('SELECT chapter,verse FROM words WHERE page=? ORDER BY line,chapter,verse,position LIMIT 1',(division['page'],)).fetchone()
            self.assertEqual(start,(division['chapter'],division['verse']))
        references=[(chapter['id'],1,chapter['startPage']) for chapter in navigation['chapters']]
        references += [(d['chapter'],d['verse'],d['page']) for d in navigation['juzs']+navigation['hizbs']]
        for ch,verse,page in references:
            actual=self.db.execute('SELECT page FROM words WHERE chapter=? AND verse=? ORDER BY position LIMIT 1',(ch,verse)).fetchone()[0]
            self.assertEqual(actual,page)
    def test_control_pages_and_line_types(self):
        for page in [1,2,520,523,604]:
            rows=self.db.execute('SELECT number,kind FROM lines WHERE page=? ORDER BY number',(page,)).fetchall()
            self.assertEqual([x[0] for x in rows],list(range(1,9 if page<=2 else 16)))
            for number,kind in rows:
                words=self.db.execute('SELECT count(*) FROM words WHERE page=? AND line=?',(page,number)).fetchone()[0]
                self.assertEqual(words>0,kind=='ayah')
    def test_page_520_boundaries(self):
        words=self.db.execute('SELECT id,chapter,verse FROM words WHERE page=520 ORDER BY line,chapter,verse,position').fetchall()
        self.assertEqual(words[0][0],'50:36:1');self.assertEqual(words[-1][1:],(51,6))
        self.assertEqual(self.db.execute('SELECT number,kind,chapter FROM lines WHERE page=520 AND number IN (12,13)').fetchall(),[(12,'surah_name',51),(13,'basmallah',None)])
    def test_video_verses(self):
        for verse in [1,2,8]:self.assertGreater(self.db.execute('SELECT count(*) FROM words WHERE page=523 AND chapter=52 AND verse=?',(verse,)).fetchone()[0],0)
    def test_stable_ids_and_markers(self):
        words=self.db.execute('SELECT id,chapter,verse,position,kind FROM words').fetchall()
        self.assertEqual(len(words),len(set(x[0] for x in words)))
        for id,ch,v,pos,kind in words:self.assertEqual(id,f'{ch}:{v}:{pos}');self.assertIn(kind,['word','end'])
        verses=self.db.execute('SELECT chapter,verse,sum(kind="end") FROM words GROUP BY chapter,verse').fetchall()
        self.assertTrue(all(n<=1 for _,_,n in verses))
    def test_vectors_cover_all_words(self):
        for (page,) in self.db.execute('SELECT DISTINCT page FROM lines'):
            compressed=RES/f'p{page}-vectors.json.zlib'
            if compressed.exists():
                packed=compressed.read_bytes();raw=zlib.decompress(packed[4:]);self.assertEqual(len(raw),struct.unpack('<I',packed[:4])[0]);vectors=json.loads(raw)
            else:vectors=json.loads((RES/f'p{page}-vectors.json').read_text())
            for (text,) in self.db.execute('SELECT glyph FROM words WHERE page=?',(page,)):
                advance=0
                for char in text:
                    glyph=vectors['glyphs'][str(ord(char))]
                    self.assertGreaterEqual(glyph['advance'],0)
                    advance+=glyph['advance']
                    self.assertTrue(glyph['layers'])
                    for layer in glyph['layers']:
                        self.assertEqual(len(layer['color']),4)
                        for operation in layer['ops']:
                            self.assertEqual(len(operation),{'m':3,'l':3,'c':7,'z':1}[operation[0]])
                if advance==0:
                    # Original p475 carries this non-empty zero-advance mark.
                    # HarfBuzz confirms it is not an omitted font advance;
                    # preserve the original outline and placement unchanged.
                    self.assertEqual((page,text),(475,'\ufccb'))
                    self.assertTrue(any(layer['ops'] for ch in text for layer in vectors['glyphs'][str(ord(ch))]['layers']))
                else:self.assertGreater(advance,0)
    def test_font_hashes(self):
        manifest=json.loads((RES/'manifest.json').read_text())
        if 'wordPositions' in manifest:self.assertEqual(hashlib.sha256((RES/'word-positions.json').read_bytes()).hexdigest(),manifest['wordPositions']['sha256'])
        for source in manifest['sources']:
            if source['type']=='font':self.assertEqual(hashlib.sha256((RES/f'p{source["page"]}.ttf').read_bytes()).hexdigest(),source['sha256'])
        for page in manifest['pages']:
            id=page['page']
            normalized={'lines':self.db.execute('SELECT number,kind,centered,chapter FROM lines WHERE page=? ORDER BY number',(id,)).fetchall(),'words':self.db.execute('SELECT id,line,chapter,verse,position,kind,glyph FROM words WHERE page=? ORDER BY line,chapter,verse,position',(id,)).fetchall()}
            actual=hashlib.sha256(json.dumps(normalized,ensure_ascii=False,separators=(',',':')).encode()).hexdigest()
            self.assertEqual(actual,page['semanticSha256'])
            if page.get('vectorSha256'):self.assertEqual(hashlib.sha256((RES/f'p{id}-vectors.json.zlib').read_bytes()).hexdigest(),page['vectorSha256'])
            if page.get('paletteSha256'):self.assertEqual(hashlib.sha256((RES/f'p{id}-palettes.json').read_bytes()).hexdigest(),page['paletteSha256'])
    def test_no_invented_text(self):
        # Bootstrap deliberately contains no unlicensed translation or copied glyph-as-Unicode.
        manifest=json.loads((RES/'manifest.json').read_text())
        if 'enrichment' not in manifest:self.assertEqual(self.db.execute('SELECT count(*) FROM words WHERE unicode IS NOT NULL OR french IS NOT NULL').fetchone()[0],0)
    def test_xcode_references_and_info(self):
        pbx=(ROOT/'Moushaf.xcodeproj/project.pbxproj').read_text()
        for folder in ['Moushaf','MoushafTests']:
            for file in (ROOT/folder).rglob('*.swift'):self.assertIn(file.relative_to(ROOT).as_posix(),pbx)
        ids=re.findall(r'^([0-9A-F]{24}) /\*',pbx,re.M)
        self.assertEqual(len(ids),len(set(ids)))
        for ref in re.findall(r'\b[0-9A-F]{24}\b',pbx):self.assertIn(ref,ids)
        info=plistlib.loads((ROOT/'Moushaf/Info.plist').read_bytes())
        self.assertEqual(info['UIBackgroundModes'],['audio'])
if __name__=='__main__':unittest.main(argv=[sys.argv[0]]+unittest_args,verbosity=2)
