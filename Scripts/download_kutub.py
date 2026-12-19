"""Download public Kutub reader pages for the requested personal offline copy.
Uses only the site's observed anonymous reader route; stops on auth denial.
"""
import argparse,sqlite3,json,zlib,time,threading,http.client,concurrent.futures,hashlib,email.utils,datetime
from pathlib import Path
parser=argparse.ArgumentParser();parser.add_argument('--workers',type=int,default=4);parser.add_argument('--limit',type=int);parser.add_argument('--books',default='42,20855');parser.add_argument('--cache',type=Path,required=True);args=parser.parse_args()
root=args.cache.resolve();root.mkdir(parents=True,exist_ok=True)
db=sqlite3.connect(root/'personal-tafsir-cache.sqlite')
db.execute('CREATE TABLE IF NOT EXISTS pages(book INTEGER,page INTEGER,payload BLOB,sha256 TEXT,PRIMARY KEY(book,page))')
local=threading.local()
rate_lock=threading.Lock();next_request=0.0;blocked_until=0.0;request_interval=0.25
def wait_turn():
 global next_request
 while True:
  with rate_lock:
   now=time.monotonic();delay=max(next_request,blocked_until)-now
   if delay<=0:next_request=now+request_interval;return
  time.sleep(min(delay,1))
def get(job):
 book,page=job
 body=json.dumps({'bookId':book,'pageId':page,'lang':'fr','includeNavigation':False}).encode()
 for attempt in range(10):
  try:
   connection=getattr(local,'connection',None)
   if connection is None:connection=http.client.HTTPSConnection('kutub.io',timeout=50);local.connection=connection
   wait_turn()
   connection.request('POST','/api/books/page-content',body=body,headers={'Content-Type':'application/json','Accept':'application/json','User-Agent':'Moushaf personal offline import/0.1'})
   response=connection.getresponse();data=response.read()
   if response.status in (401,403):raise PermissionError(f'Authentication required for {book}/{page}; download stopped')
   if response.status==429:
    retry=response.getheader('Retry-After') or '60'
    try:delay=max(5,int(retry))
    except ValueError:delay=max(5,(email.utils.parsedate_to_datetime(retry)-datetime.datetime.now(datetime.timezone.utc)).total_seconds())
    global blocked_until,request_interval
    with rate_lock:
     blocked_until=max(blocked_until,time.monotonic()+delay)
     request_interval=min(2.0,request_interval*1.6)
    print(f'Kutub rate limit; respecting pause {delay}s',flush=True);continue
   if response.status>=500:raise OSError(f'HTTP {response.status}')
   if response.status!=200:raise ValueError(f'Unexpected HTTP {response.status}: {book}/{page}')
   parsed=json.loads(data)
   if not isinstance(parsed,dict) or 'page_key' not in parsed or 'translated_text' not in parsed:raise ValueError(f'Unexpected reader format {book}/{page}: {list(parsed)[:8]}')
   return book,page,zlib.compress(data,9),hashlib.sha256(data).hexdigest(),bool(parsed.get('corrected_translated_text') or parsed.get('translated_text'))
  except PermissionError:raise
  except (OSError,http.client.HTTPException) as error:
   try:local.connection.close()
   except Exception:pass
   local.connection=None
   if attempt==9:raise
   time.sleep(min(20,2**attempt))
 raise RuntimeError(f'Retry budget exhausted for {book}/{page}')
# Exact routes observed in the public Kutub web reader. No auth tokens.
def acquire_metadata(book):
 for suffix,route,body in [('nav-public',f'/api/books/navigation?bookId={book}',None),('details','/api/books/book-details',json.dumps({'bookId':book,'lang':'fr'}).encode())]:
  path=root/f'kutub{book}-{suffix}.json'
  if path.exists():continue
  connection=http.client.HTTPSConnection('kutub.io',timeout=50)
  connection.request('GET' if body is None else 'POST',route,body=body,headers={'Accept':'application/json','Content-Type':'application/json'})
  response=connection.getresponse();data=response.read();connection.close()
  if response.status!=200:raise RuntimeError(f'Metadata HTTP {response.status} for book {book}')
  parsed=json.loads(data)
  if parsed.get('error'):raise ValueError(f'Metadata error for book {book}')
  path.write_bytes(data)
for book in map(int,args.books.split(',')):acquire_metadata(book)
jobs=[];expected={}
for book in map(int,args.books.split(',')):
 nav=json.loads((root/f'kutub{book}-nav-public.json').read_text(encoding='utf-8'))
 maximum=max(int(r['max_page']) for r in nav['pageRanges'].values());expected[book]=maximum
 cached={r[0] for r in db.execute('SELECT page FROM pages WHERE book=?',(book,))}
 jobs.extend((book,page) for page in range(1,maximum+1) if page not in cached)
print('Expected pages:',expected,'pending',len(jobs),flush=True)
if args.limit:jobs=jobs[:args.limit]
started=time.time();done=0;french=0
with concurrent.futures.ThreadPoolExecutor(max_workers=args.workers) as pool:
 for book,page,payload,digest,available in pool.map(get,jobs):
  db.execute('INSERT OR REPLACE INTO pages VALUES(?,?,?,?)',(book,page,payload,digest));done+=1;french+=available
  if done%20==0:db.commit()
  if done%100==0 or done==len(jobs):
   db.commit();state={'downloaded':done,'pendingInitial':len(jobs),'frenchInBatch':french,'seconds':round(time.time()-started),'counts':dict(db.execute('SELECT book,count(*) FROM pages GROUP BY book')),'expected':expected}
   (root/'tafsir-progress.json').write_text(json.dumps(state),encoding='utf-8');print(json.dumps(state),flush=True)
db.commit();print('Finished',dict(db.execute('SELECT book,count(*) FROM pages GROUP BY book')),flush=True)
