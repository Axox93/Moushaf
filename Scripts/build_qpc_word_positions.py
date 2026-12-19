"""Preserve original font shaping advances, including first-word hizb marks."""
import json,sqlite3,hashlib
from pathlib import Path
from fontTools.ttLib import TTFont
import uharfbuzz as hb
root=Path(__file__).resolve().parents[1]/'Moushaf/Resources/Corpus'
db=sqlite3.connect(root/'corpus.sqlite');positions={};count=0
for page in range(1,605):
 tt=TTFont(root/f'p{page}.ttf');cmap=tt.getBestCmap();order=tt.getGlyphOrder();font=hb.Font(hb.Face((root/f'p{page}.ttf').read_bytes()))
 for location,text in db.execute('SELECT id,glyph FROM words WHERE page=?',(page,)):
  buffer=hb.Buffer();buffer.add_str(text);buffer.direction='rtl';buffer.script='arab';buffer.language='ar';hb.shape(font,buffer)
  expected=[cmap[ord(c)] for c in reversed(text)];actual=[order[i.codepoint] for i in buffer.glyph_infos]
  assert expected==actual,(page,location,'Unsupported glyph substitution')
  assert not any(p.x_offset or p.y_offset for p in buffer.glyph_positions),(page,location,'Unsupported positioning offset')
  raw=[tt['hmtx'][name][0] for name in expected];shaped=[p.x_advance for p in buffer.glyph_positions]
  assert sum(shaped)>=0,(page,location)
  if raw!=shaped:positions.setdefault(str(page),{})[location]=shaped;count+=1
 tt.close()
data=(json.dumps(positions,ensure_ascii=False,indent=2)+'\n').encode('utf-8');(root/'word-positions.json').write_bytes(data)
manifest=json.loads((root/'manifest.json').read_text(encoding='utf-8'));manifest['wordPositions']={'groups':count,'sha256':hashlib.sha256(data).hexdigest(),'source':'Original TTF shaping verified with HarfBuzz; no glyph outlines or font files modified'}
(root/'manifest.json').write_text(json.dumps(manifest,ensure_ascii=False,indent=2)+'\n',encoding='utf-8',newline='\n')
print('Original QPC shaping: all 604 pages checked;',count,'source word groups require advances beyond raw hmtx; preserved in word-positions.json')
