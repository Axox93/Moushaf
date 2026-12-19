"""Build factual chapter/division navigation from original public metadata."""
import argparse,json,xml.etree.ElementTree as ET
from pathlib import Path
parser=argparse.ArgumentParser();parser.add_argument('--chapters-json',required=True,type=Path);args=parser.parse_args()
root=Path(__file__).resolve().parents[1]/'Moushaf/Resources/Library'
metadata=ET.parse(root/'quran-data.xml').getroot()
chapters={c['id']:c for c in json.loads(args.chapters_json.read_text(encoding='utf-8'))['chapters']}
assert len(chapters)==114
pages=[(int(p.attrib['sura']),int(p.attrib['aya']),int(p.attrib['index'])) for p in metadata.find('pages')]
def page(chapter,verse):return max(p for ch,v,p in pages if (ch,v)<=(chapter,verse))
result={'chapters':[],'juzs':[],'hizbs':[],'sources':['https://tanzil.net/res/text/metadata/quran-data.xml','https://api.quran.com/api/v4/chapters?language=fr']}
for sura in metadata.find('suras'):
 a=sura.attrib;number=int(a['index']);c=chapters[number];assert c['verses_count']==int(a['ayas'])
 result['chapters'].append({'id':number,'name':c['name_simple'],'frenchName':c['translated_name']['name'],'arabicName':a['name'],'verseCount':int(a['ayas']),'startPage':page(number,1)})
for kind in ['juzs','hizbs']:
 for element in metadata.find(kind):
  a=element.attrib;number=int(a['index'])
  if kind=='hizbs':
   if (number-1)%4:continue
   number=(number-1)//4+1
  ch=int(a['sura']);verse=int(a['aya'])
  result[kind].append({'number':number,'chapter':ch,'verse':verse,'page':page(ch,verse)})
assert len(result['juzs'])==30 and len(result['hizbs'])==60
(root/'navigation.json').write_text(json.dumps(result,ensure_ascii=False,indent=2)+'\n',encoding='utf-8',newline='\n')
print('Navigation: 114 chapters, 30 juz, 60 hizb; original metadata counts agree')
