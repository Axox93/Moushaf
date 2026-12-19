"""Verify official ref-v3 against Tanzil and QUL canonical word locations.

No fuzzy alignment: unequal token counts/text remain verse-only. Original corpus
and original Tanzil are never changed. Pass the official reference as --reference.
"""
import argparse,hashlib,json,sqlite3,unicodedata
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
EXPECTED='9e9cdfa8e6cf394306b0980d9a0db33040aa187fbb1ad2c797271eaf555ed077'
def normalized(value):
    value=value.replace('ٱ','ا').replace('ـ','')
    return ''.join(c for c in unicodedata.normalize('NFD',value) if unicodedata.category(c).startswith('L'))
def build(reference):
    raw=reference.read_bytes()
    if hashlib.sha256(raw).hexdigest()!=EXPECTED:raise ValueError('Référence SDK différente de la révision auditée')
    ref=json.loads(raw);lib=ROOT/'Moushaf/Resources/Library'
    verses={}
    for line in (lib/'quran-uthmani.txt').read_text(encoding='utf-8-sig').splitlines():
        parts=line.split('|',2)
        if len(parts)==3 and parts[0].isdigit():verses[(int(parts[0]),int(parts[1]))]=[w for w in parts[2].split() if normalized(w)]
    db=sqlite3.connect(ROOT/'Moushaf/Resources/Corpus/corpus.sqlite')
    mapping={};rejected=[];locations={}
    for identifier,c,v in db.execute('SELECT id,chapter,verse FROM words WHERE kind="word" ORDER BY chapter,verse,position'):
        locations.setdefault((c,v),[]).append(identifier)
    for ayah in ref['ayahs']:
        c,v=ayah['s'],ayah['a'];canonical=verses.get((c,v),[])
        ids=locations.get((c,v),[])
        if len(ids)!=len(ayah['w']) or len(canonical)!=len(ids) or list(map(normalized,canonical))!=list(map(normalized,ayah['w'])):
            rejected.append(f'{c}:{v}');continue
        for i,(identifier,text) in enumerate(zip(ids,canonical),1):
            if identifier!=f'{c}:{v}:{i}':raise ValueError('Index QUL non contigu')
            mapping[identifier]=text
    notice='\n'.join(line for line in (lib/'quran-uthmani.txt').read_text(encoding='utf-8-sig').splitlines() if line.startswith('#'))
    result={'version':1,'notice':notice,'sdkReferenceSha256':EXPECTED,'method':'Exact normalized token equality to verbatim Tanzil; equal QUL canonical positions/counts; no fuzzy alignment','words':mapping,'verseOnly':rejected}
    (lib/'voice-word-map.json').write_text(json.dumps(result,ensure_ascii=False,separators=(',',':')),encoding='utf-8')
    print(f'{len(mapping)} correspondances de mots vérifiées ; {len(rejected)} versets limités au suivi de verset.')
if __name__=='__main__':
    p=argparse.ArgumentParser();p.add_argument('--reference',type=Path,required=True);build(p.parse_args().reference)
