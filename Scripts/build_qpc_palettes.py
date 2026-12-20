"""Preserve actual CPAL palette indices for light/dark/sepia/monochrome paint.

No glyph path, advance, Quran word, line or original font is modified.
"""
import hashlib,json
from pathlib import Path
from fontTools.ttLib import TTFont
root=Path(__file__).resolve().parents[1]/'Moushaf/Resources/Corpus'
manifest=json.loads((root/'manifest.json').read_text(encoding='utf-8'))
for page in manifest['pages']:
    number=page['page'];font=TTFont(root/f'p{number}.ttf',lazy=True)
    palettes=[[[c.red/255,c.green/255,c.blue/255,c.alpha/255] for c in colors] for colors in font['CPAL'].palettes]
    indices={str(cp):[layer.colorID for layer in font['COLR'].ColorLayers.get(name,[])] or [65535] for cp,name in font.getBestCmap().items()}
    assert len(palettes)==6 and all(all(index==65535 or index<len(palettes[0]) for index in values) for values in indices.values())
    data=json.dumps({'palettes':palettes,'indices':indices},separators=(',',':')).encode('utf-8')
    (root/f'p{number}-palettes.json').write_bytes(data)
    page['paletteSha256']=hashlib.sha256(data).hexdigest();font.close()
(root/'manifest.json').write_text(json.dumps(manifest,ensure_ascii=False,indent=2)+'\n',encoding='utf-8')
print('604 authentic QPC palettes/index maps generated; original fonts/outlines unchanged.')
