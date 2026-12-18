"""Independent SVG control artifact from the exact bundled COLR/CPAL contours.
Not an iOS screenshot, and never used as the app's reader background.
Optional PNG: pip install resvg-py==0.5.0
"""
import json,sqlite3,sys
from fontTools.ttLib import TTFont
from fontTools.pens.boundsPen import BoundsPen
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
RES=ROOT/'Moushaf/Resources/Corpus'
page=int(sys.argv[1]) if len(sys.argv)>1 else 520
out=ROOT/'Documentation'/f'page-{page}-contours.svg'
db=sqlite3.connect(RES/'corpus.sqlite');db.row_factory=sqlite3.Row
vectors=json.loads((RES/f'p{page}-vectors.json').read_text())
first=json.loads((RES/'p1-vectors.json').read_text())
words=db.execute('SELECT * FROM words WHERE page=? ORDER BY line,chapter,verse,position',(page,)).fetchall()
rows=db.execute('SELECT * FROM lines WHERE page=? ORDER BY number',(page,)).fetchall()
width=1100;height=1800;margin=28;available=width-2*margin;row_height=height/len(rows)
def advance(word,v):return sum(v['glyphs'][str(ord(ch))]['advance'] for ch in word['glyph'])
maximum=max(sum(advance(w,vectors) for w in words if w['line']==r['number']) for r in rows)
def metrics(words,page):
    font=TTFont(RES/f'p{page}.ttf');gs=font.getGlyphSet();cmap=font.getBestCmap();bottom=0;top=0
    for word in words:
        for ch in word['glyph']:
            for layer in font['COLR'].ColorLayers.get(cmap[ord(ch)],[]):
                pen=BoundsPen(gs);gs[layer.name].draw(pen)
                if pen.bounds:bottom=min(bottom,pen.bounds[1]);top=max(top,pen.bounds[3])
    return top,bottom
top,bottom=metrics(words,page)
scale=min(available/maximum,row_height/(top-bottom)*0.9)
svg=[f'<svg xmlns="http://www.w3.org/2000/svg" width="{width}" height="{height}" viewBox="0 0 {width} {height}">','<rect width="100%" height="100%" fill="#fffdf8"/>']
for row in rows:
    y=(row['number']-1)*row_height
    if row['kind']=='surah_name':
        # A deliberate placeholder for the app's original vector heading.
        svg.append(f'<rect x="100" y="{y+14}" width="900" height="{row_height-28}" rx="8" fill="none" stroke="#7a5c33" stroke-width="2"/>')
        svg.append(f'<text x="550" y="{y+row_height/2+8}" text-anchor="middle" font-family="Arial" font-size="25" fill="#35202a">Adh-Dhariyat · 51</text>')
        continue
    v=vectors;s=scale;line_top=top;line_bottom=bottom
    line=[w for w in words if w['line']==row['number']]
    if row['kind']=='basmallah':
        v=first;s=scale*0.85
        line=db.execute('SELECT * FROM words WHERE chapter=1 AND verse=1 AND kind="word" ORDER BY position').fetchall()
        line_top,line_bottom=metrics(line,1)
    if not line:continue
    widths=[advance(w,v)*s for w in line];total=sum(widths)
    centered=row['centered']==1
    gap=8 if centered else max(0,(available-total)/max(len(line)-1,1))
    x=margin+available-(max(0,(available-total-gap*(len(line)-1))/2) if centered else 0)
    baseline=y+row_height/2+(line_top+line_bottom)*s/2
    for word,word_width in zip(line,widths):
        x-=word_width;offset=0
        for ch in reversed(word['glyph']):
            glyph=v['glyphs'][str(ord(ch))]
            for layer in glyph['layers']:
                path=' '.join(op[0].upper()+' '+ ' '.join(map(str,op[1:])) for op in layer['ops'])
                r,g,b,a=layer['color'];color=f'#{round(r*255):02x}{round(g*255):02x}{round(b*255):02x}'
                svg.append(f'<path d="{path}" fill="{color}" fill-opacity="{a}" transform="translate({x+offset} {baseline}) scale({s} {-s})"/>')
            offset+=glyph['advance']*s
        x-=gap
svg.append('</svg>');out.write_text(''.join(svg),encoding='utf-8');print(out)
try:
    import resvg_py
    out.with_suffix('.png').write_bytes(resvg_py.svg_to_bytes(svg_string=''.join(svg)))
    print(out.with_suffix('.png'))
except ImportError:pass
