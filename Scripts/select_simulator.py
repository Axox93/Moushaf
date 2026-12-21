"""Select an installed iOS runtime and create a compatible, isolated iPhone."""
import json,os,subprocess
from pathlib import Path

def run(*args,env=None):
    return subprocess.check_output(args,text=True,env=env)

def choose():
    candidates=[os.environ.get('DEVELOPER_DIR','')]+[str(p/'Contents/Developer') for p in sorted(Path('/Applications').glob('Xcode*.app'),reverse=True)]
    failures=[]
    for developer in dict.fromkeys(candidates):
        env=dict(os.environ)
        if developer:env['DEVELOPER_DIR']=developer
        try:
            data=json.loads(run('xcrun','simctl','list','--json',env=env))
            sdk=tuple(map(int,run('xcrun','--sdk','iphonesimulator','--show-sdk-version',env=env).strip().split('.')[:2]))
            runtimes=[r for r in data['runtimes'] if r.get('isAvailable') and r.get('platform')=='iOS' or r.get('isAvailable') and '.iOS-' in r.get('identifier','')]
            runtimes.sort(key=lambda r:tuple(map(int,r['version'].split('.'))),reverse=True)
            requested=os.environ.get('TILAWA_IOS_RUNTIME','').strip()
            if requested:runtimes=[r for r in runtimes if r['version']==requested]
            types=[t for t in data['devicetypes'] if t['name'].startswith('iPhone')]
            types.sort(key=lambda t:("16 Pro" not in t['name'],"17 Pro" not in t['name'],t['name']))
            for runtime in runtimes:
                version=tuple(map(int,runtime['version'].split('.')))
                if version<(17,) or version[:2]>sdk:continue
                for device in types:
                    try:
                        identifier=run('xcrun','simctl','create','Tilawa CI',device['identifier'],runtime['identifier'],env=env).strip()
                        # Xcode must expose this actual device as a build destination.
                        destinations=run('xcodebuild','-project','Moushaf.xcodeproj','-scheme','Moushaf','-showdestinations',env=env)
                        Path('build/destinations.log').write_text(destinations)
                        if identifier in destinations.split('Ineligible destinations')[0]:
                            Path('build/developer-dir.txt').write_text(developer or run('xcode-select','-p').strip())
                            print(identifier);return
                        subprocess.run(['xcrun','simctl','delete',identifier],env=env,check=False)
                    except subprocess.CalledProcessError as error:failures.append(str(error))
        except (subprocess.CalledProcessError,KeyError,ValueError) as error:failures.append(str(error))
    Path('build/simulator-selection.log').write_text('\n'.join(failures))
    raise SystemExit('Aucun runtime iOS compatible installé. Voir simulator-selection.log et destinations.log.')

if __name__=='__main__':choose()
