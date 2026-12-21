"""Import the author's copyright-free French WBW, preserving explicit word IDs.
Three source tokens fuse ba'da+ma: those glossary phrases cover both QPC tokens.
No French phrases are generated or aligned to the unrelated Hamidullah edition.
"""
from pathlib import Path
import argparse,urllib.request,urllib.parse,hashlib,zipfile,xml.etree.ElementTree as ET,json,re,sqlite3,unicodedata
ROOT=Path(__file__).resolve().parents[1]
COMMIT='05224712f24ed3242c22fac012e4e6af3d4b3fba'
FILE='Traduction mot a mot du Coran - Dr Usama Nonnenmacher.xlsx'
SOURCE='https://raw.githubusercontent.com/DrUsamaN/CoranMot/'+COMMIT+'/'+urllib.parse.quote(FILE)
def normalized(text):
 return ''.join(c for c in unicodedata.normalize('NFKD',text).translate(str.maketrans({'ٱ':'ا','ى':'ي','ؤ':'و','ئ':'ي'})) if '\u0622'<=c<='\u064a' and c!='ـ')
def run(path):
 ns={'s':'http://schemas.openxmlformats.org/spreadsheetml/2006/main'}
 by_verse={}
 with zipfile.ZipFile(path) as z:
  strings=[''.join(t.itertext()) for t in ET.fromstring(z.read('xl/sharedStrings.xml')).findall('s:si',ns)]
  for row in ET.fromstring(z.read('xl/worksheets/sheet1.xml')).findall('.//s:row',ns):
   values={}
   for c in row.findall('s:c',ns):
    value=c.find('s:v',ns);value=value.text if value is not None else ''
    if c.get('t')=='s':value=strings[int(value)]
    values[re.sub('[0-9]','',c.get('r',''))]=value
   key=values.get('B','')
   if re.fullmatch(r'\d+:\d+:\d+',key):by_verse.setdefault(key.rsplit(':',1)[0],[]).append((key,values.get('D',''),values.get('E','').strip()))
 library=ROOT/'Moushaf/Resources/Library'
 canonical=json.loads((library/'voice-word-map.json').read_text(encoding='utf-8'))['words']
 db=sqlite3.connect(ROOT/'Moushaf/Resources/Corpus/corpus.sqlite');targets={}
 for key,c,v in db.execute('select id,chapter,verse from words where kind="word" order by chapter,verse,position'):targets.setdefault(f'{c}:{v}',[]).append(key)
 output={};verses={};fused=[]
 for ref,ids in targets.items():
  source=sorted(by_verse[ref],key=lambda x:int(x[0].rsplit(':',1)[1]));units=[]
  if len(source)==len(ids):
   for target,(_,arabic,french) in zip(ids,source):
    assert french,(ref,target)
    units.append({'id':target,'wordIDs':[target],'text':french});output[target]=french
  else:
   assert all(key in canonical for key in ids),ref
   a=[normalized(row[1]) for row in source];b=[normalized(canonical[key]) for key in ids]
   assert ''.join(a)==''.join(b),ref
   i=j=0
   while i<len(a):
    si=i;tj=j;x=a[i];y=b[j];i+=1;j+=1
    while len(x)!=len(y):
     if len(x)<len(y):x+=a[i];i+=1
     else:y+=b[j];j+=1
    assert x==y
    keys=ids[tj:j];text=' '.join(row[2] for row in source[si:i]);assert text
    units.append({'id':keys[0],'wordIDs':keys,'text':text})
    for key in keys:output[key]=text
    if i-si!=1 or j-tj!=1:fused.append({'verse':ref,'sourceWords':i-si,'qpcWords':keys})
  verses[ref]=units
 assert len(output)==77432 and len(verses)==6236
 edition={'translator':'Dr Usama Nonnenmacher','source':SOURCE,'commit':COMMIT,'sourceSHA256':hashlib.sha256(path.read_bytes()).hexdigest(),'licence':'Copyright free, confirmed by QUL and the author','words':output,'verses':verses,'combinedUnits':fused}
 (library/'french-wbw.json').write_text(json.dumps(edition,ensure_ascii=False,separators=(',',':')),encoding='utf-8')
 print('French WBW:',len(output),'QPC words;',len(verses),'verses; combined source units:',fused)
if __name__=='__main__':
 p=argparse.ArgumentParser();p.add_argument('--source',type=Path);args=p.parse_args()
 path=args.source or ROOT/'build/french-author.xlsx'
 if not path.exists():path.parent.mkdir(parents=True,exist_ok=True);path.write_bytes(urllib.request.urlopen(SOURCE,timeout=60).read())
 run(path)
