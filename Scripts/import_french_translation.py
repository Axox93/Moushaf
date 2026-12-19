"""Import the original non-commercial Tanzil Hamidullah translation verbatim."""
import argparse,hashlib,json
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
def build(source):
    raw=source.read_bytes();lines=raw.decode('utf-8-sig').splitlines()
    texts=[line for line in lines if line and not line.startswith('#')]
    canonical=[]
    for line in (ROOT/'Moushaf/Resources/Library/quran-uthmani.txt').read_text(encoding='utf-8-sig').splitlines():
        parts=line.split('|',2)
        if len(parts)==3 and parts[0].isdigit():canonical.append(parts[0]+':'+parts[1])
    assert len(texts)==len(canonical)==6236,'Translation must contain all 6236 verses'
    result={'version':1,'translator':'Muhammad Hamidullah','source':'https://tanzil.net/trans/','sourceSha256':hashlib.sha256(raw).hexdigest(),'terms':'Non-commercial use only. Original wording unchanged. https://tanzil.net/trans/','verses':dict(zip(canonical,texts))}
    destination=ROOT/'Moushaf/Resources/Library'
    (destination/'french-hamidullah.json').write_text(json.dumps(result,ensure_ascii=False,separators=(',',':')),encoding='utf-8')
    (destination/'French-Translation-NOTICE.txt').write_text('\n'.join(lines[len(texts):])+ '\nNon-commercial use only: https://tanzil.net/trans/\nOriginal source SHA256: '+result['sourceSha256'],encoding='utf-8')
    print('6236 versets français importés sans modification du texte.')
if __name__=='__main__':
    parser=argparse.ArgumentParser();parser.add_argument('source',type=Path);build(parser.parse_args().source)
