"""Import QUL's documented French word SQLite format after rights confirmation.

No protected download is attempted. Obtain the source through an authorized
account and provide the applicable licence. Does not align words to prose.
"""
import argparse,hashlib,json,sqlite3
from pathlib import Path
parser=argparse.ArgumentParser();parser.add_argument('source',type=Path);parser.add_argument('--license-file',type=Path,required=True);parser.add_argument('--rights-confirmed',action='store_true');args=parser.parse_args()
if not args.rights_confirmed:raise SystemExit('Confirm redistribution rights after reviewing the actual source licence.')
licence=args.license_file.read_text(encoding='utf-8').strip()
if not licence:raise SystemExit('A real licence notice is required.')
root=Path(__file__).resolve().parents[1]/'Moushaf/Resources'
source=sqlite3.connect(args.source.resolve().as_uri()+'?mode=ro',uri=True)
tables=[]
for name, in source.execute('SELECT name FROM sqlite_master WHERE type="table"'):
    quoted='"'+name.replace('"','""')+'"'
    if {'surah_number','ayah_number','word_number','text'}<={r[1] for r in source.execute(f'PRAGMA table_info({quoted})')}:tables.append(quoted)
if len(tables)!=1:raise SystemExit('Expected exactly one table matching the documented QUL format.')
corpus=sqlite3.connect((root/'Corpus/corpus.sqlite').resolve().as_uri()+'?mode=ro',uri=True)
allowed={r[0] for r in corpus.execute('SELECT id FROM words WHERE kind="word"')}
words={}
for c,v,w,text in source.execute('SELECT surah_number,ayah_number,word_number,text FROM '+tables[0]):
    key=f'{int(c)}:{int(v)}:{int(w)}'
    if key not in allowed:raise ValueError(f'No canonical QPC word: {key}')
    if key in words:raise ValueError(f'Duplicate word: {key}')
    if text and str(text).strip():words[key]=str(text)
if not words:raise SystemExit('No French words found.')
result={'version':1,'source':'https://qul.tarteel.ai/resources/translation/french-wbw-translation','sourceSha256':hashlib.sha256(args.source.read_bytes()).hexdigest(),'license':licence,'alignment':'Word definitions only; no alignment to a fluent French sentence','words':words}
(root/'Library/french-wbw.json').write_text(json.dumps(result,ensure_ascii=False,separators=(',',':')),encoding='utf-8')
(root/'Library/French-WBW-NOTICE.txt').write_text(licence,encoding='utf-8')
print(f'{len(words)} French word definitions imported; {len(allowed)-len(words)} unavailable.')
