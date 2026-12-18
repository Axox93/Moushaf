import sqlite3,uharfbuzz as hb
from fontTools.ttLib import TTFont
from pathlib import Path
root=Path(__file__).resolve().parents[1]/'Moushaf/Resources/Corpus'
db=sqlite3.connect(root/'corpus.sqlite')
issues=[]
for page in [1,2,520,523,604]:
    tt=TTFont(root/f'p{page}.ttf');cmap=tt.getBestCmap();order=tt.getGlyphOrder()
    font=hb.Font(hb.Face((root/f'p{page}.ttf').read_bytes()))
    for location,text in db.execute('SELECT id,glyph FROM words WHERE page=?',(page,)):
        buffer=hb.Buffer();buffer.add_str(text);buffer.direction='rtl';buffer.script='arab';buffer.language='ar';hb.shape(font,buffer)
        expected=[cmap[ord(c)] for c in reversed(text)]
        actual=[order[i.codepoint] for i in buffer.glyph_infos]
        if actual!=expected or any(p.x_offset or p.y_offset for p in buffer.glyph_positions) or any(p.x_advance!=tt['hmtx'][order[i.codepoint]][0] for i,p in zip(buffer.glyph_infos,buffer.glyph_positions)):issues.append((location,expected,actual,[(p.x_advance,p.x_offset,p.y_offset) for p in buffer.glyph_positions]))
        if len(text)>1:print(location,[(order[i.codepoint],p.x_advance,p.x_offset,p.y_offset) for i,p in zip(buffer.glyph_infos,buffer.glyph_positions)])
print('Shaping exceptions',issues)
assert not issues
