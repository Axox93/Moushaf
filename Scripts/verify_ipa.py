"""Verify the actual IPA payload, not just the source checkout. No network."""
import argparse,hashlib,plistlib,subprocess,sys,tempfile,zipfile
from pathlib import Path

parser=argparse.ArgumentParser()
parser.add_argument('ipa',type=Path)
args=parser.parse_args()
with zipfile.ZipFile(args.ipa) as archive:
 assert archive.testzip() is None,'Corrupt IPA ZIP entry'
 prefix='Payload/Moushaf.app/'
 info=plistlib.loads(archive.read(prefix+'Info.plist'))
 assert info['CFBundleIdentifier']=='org.moushaf.ios'
 assert info['MinimumOSVersion']=='17.0'
 assert 'Library/AmiriQuran.ttf' in info['UIAppFonts']
 assert archive.getinfo(prefix+'Moushaf').file_size>0
 with tempfile.TemporaryDirectory(prefix='moushaf-ipa-check-') as scratch:
  resources=Path(scratch)/'Library';resources.mkdir()
  corpus=Path(scratch)/'Corpus';corpus.mkdir()
  tafsir={f'IbnKathirFR/{c:03}.json' for c in range(1,115)} | {'IbnKathirFR/SOURCE.txt'}
  for folder,destination in [('Library',resources),('Corpus',corpus)]:
   for entry in archive.namelist():
    marker=prefix+folder+'/'
    if not entry.startswith(marker) or entry.endswith('/'):continue
    name=entry[len(marker):]
    if folder=='Library' and name in tafsir:
     expected=Path(__file__).resolve().parents[1]/'Moushaf'/'Resources'/'Library'/name
     assert archive.read(entry)==expected.read_bytes(),f'Unexpected tafsir content: {name}'
     tafsir.remove(name)
     continue
    assert '/' not in name and '\\' not in name and name not in ['.','..'],'Unexpected nested resource path'
    (destination/name).write_bytes(archive.read(entry))
  assert not tafsir, f'Missing tafsir resources: {tafsir}'
  subprocess.run([sys.executable,str(Path(__file__).with_name('verify_offline_library.py')),'--resources',str(resources),'--require-complete'],check=True)
  subprocess.run([sys.executable,str(Path(__file__).with_name('verify_corpus.py')),'--corpus-dir',str(corpus),'--library-dir',str(resources)],check=True)
 signed=any(name.startswith(prefix+'_CodeSignature/') for name in archive.namelist())
 print(f"IPA {info['CFBundleShortVersionString']} ({info['CFBundleVersion']}), iOS {info['MinimumOSVersion']}+, signature present: {signed}")
print('SHA256',hashlib.sha256(args.ipa.read_bytes()).hexdigest())
