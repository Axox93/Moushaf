import sqlite3,uharfbuzz as hb,sys,json
from fontTools.ttLib import TTFont
from pathlib import Path
root=Path(__file__).resolve().parents[1]/'Moushaf/Resources/Corpus'
db=sqlite3.connect(root/'corpus.sqlite')
issues=[]
positions=json.loads((root/'word-positions.json').read_text(encoding='utf-8')) if (root/'word-positions.json').exists() else {}
pages=list(range(1,605)) if '--all' in sys.argv else [1,2,520,523,604]
count=0
for page in pages:
    tt=TTFont(root/f'p{page}.ttf');cmap=tt.getBestCmap();order=tt.getGlyphOrder()
    font=hb.Font(hb.Face((root/f'p{page}.ttf').read_bytes()))
    for location,text in db.execute('SELECT id,glyph FROM words WHERE page=?',(page,)):
        count+=1
        buffer=hb.Buffer();buffer.add_str(text);buffer.direction='rtl';buffer.script='arab';buffer.language='ar';hb.shape(font,buffer)
        expected=[cmap[ord(c)] for c in reversed(text)]
        actual=[order[i.codepoint] for i in buffer.glyph_infos]
        advances=positions.get(str(page),{}).get(location,[tt['hmtx'][name][0] for name in expected])
        if actual!=expected or any(p.x_offset or p.y_offset for p in buffer.glyph_positions) or [p.x_advance for p in buffer.glyph_positions]!=advances:issues.append((location,expected,actual,[(p.x_advance,p.x_offset,p.y_offset) for p in buffer.glyph_positions]))
        if '--verbose' in sys.argv and len(text)>1:print(location,[(order[i.codepoint],p.x_advance,p.x_offset,p.y_offset) for i,p in zip(buffer.glyph_infos,buffer.glyph_positions)])
    tt.close()
print('Checked',len(pages),'pages and',count,'source word/end-marker groups')
print('Shaping exceptions',issues)
assert not issues
