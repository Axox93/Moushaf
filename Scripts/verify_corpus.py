"""Offline corpus and Xcode structure checks. Python 3, no dependencies."""
import json,sqlite3,hashlib,unittest,re,plistlib
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
RES=ROOT/'Moushaf/Resources/Corpus'
class CorpusChecks(unittest.TestCase):
    @classmethod
    def setUpClass(cls):cls.db=sqlite3.connect(f'file:{(RES/"corpus.sqlite").as_posix()}?mode=ro',uri=True)
    @classmethod
    def tearDownClass(cls):cls.db.close()
    def test_sqlite_integrity(self):self.assertEqual(self.db.execute('PRAGMA integrity_check').fetchone()[0],'ok')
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
            vectors=json.loads((RES/f'p{page}-vectors.json').read_text())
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
                self.assertGreater(advance,0)
    def test_font_hashes(self):
        manifest=json.loads((RES/'manifest.json').read_text())
        for source in manifest['sources']:
            if source['type']=='font':self.assertEqual(hashlib.sha256((RES/f'p{source["page"]}.ttf').read_bytes()).hexdigest(),source['sha256'])
        for page in manifest['pages']:
            id=page['page']
            normalized={'lines':self.db.execute('SELECT number,kind,centered,chapter FROM lines WHERE page=? ORDER BY number',(id,)).fetchall(),'words':self.db.execute('SELECT id,line,chapter,verse,position,kind,glyph FROM words WHERE page=? ORDER BY line,chapter,verse,position',(id,)).fetchall()}
            actual=hashlib.sha256(json.dumps(normalized,ensure_ascii=False,separators=(',',':')).encode()).hexdigest()
            self.assertEqual(actual,page['semanticSha256'])
    def test_no_invented_text(self):
        # Bootstrap deliberately contains no unlicensed translation or copied glyph-as-Unicode.
        manifest=json.loads((RES/'manifest.json').read_text())
        if 'enrichment' not in manifest:self.assertEqual(self.db.execute('SELECT count(*) FROM words WHERE unicode IS NOT NULL OR french IS NOT NULL').fetchone()[0],0)
    def test_xcode_references_and_info(self):
        pbx=(ROOT/'Moushaf.xcodeproj/project.pbxproj').read_text()
        for file in ROOT.rglob('*.swift'):self.assertIn(file.relative_to(ROOT).as_posix(),pbx)
        ids=re.findall(r'^([0-9A-F]{24}) /\*',pbx,re.M)
        self.assertEqual(len(ids),len(set(ids)))
        for ref in re.findall(r'\b[0-9A-F]{24}\b',pbx):self.assertIn(ref,ids)
        info=plistlib.loads((ROOT/'Moushaf/Info.plist').read_bytes())
        self.assertEqual(info['UIBackgroundModes'],['audio'])
if __name__=='__main__':unittest.main(verbosity=2)
