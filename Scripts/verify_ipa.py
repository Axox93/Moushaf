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
  resources=Path(scratch)
  for name in ['library.sqlite','manifest.json','quran-uthmani.txt','quran-data.xml','AmiriQuran.ttf','Amiri-OFL.txt','NOTICE.txt']:
   (resources/name).write_bytes(archive.read(prefix+'Library/'+name))
  subprocess.run([sys.executable,str(Path(__file__).with_name('verify_offline_library.py')),'--resources',str(resources),'--require-complete'],check=True)
 signed=any(name.startswith(prefix+'_CodeSignature/') for name in archive.namelist())
 print(f"IPA {info['CFBundleShortVersionString']} ({info['CFBundleVersion']}), iOS {info['MinimumOSVersion']}+, signature present: {signed}")
print('SHA256',hashlib.sha256(args.ipa.read_bytes()).hexdigest())
