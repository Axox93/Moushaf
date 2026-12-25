"""Pinned official SDK assets for simulator tests only; never app resources."""
import argparse,hashlib,subprocess
from pathlib import Path
parser=argparse.ArgumentParser();parser.add_argument('--output',type=Path,default=Path('build/VoiceTestAssets'));args=parser.parse_args()
base='https://tilawa.dev/v6/'
assets=[('models/tilawa-v6-lite-int8/2/model.onnx', 'models/tilawa-v6-lite-int8@2/model.onnx', 25730001, 'fa3afec750979740f4477cee9837f9fbe07290eea239e11743baddb06f19d8a0'), ('models/tilawa-v6-verifier-int8/2/verifier.onnx', 'models/tilawa-v6-verifier-int8@2/verifier.onnx', 13692713, '292b3eb01361e3d6c43b4ab07f68770026708e74abd0f9b0a91fc95057299a2a'), ('reference/ref-v6-45.json', 'models/reference/ref-v6-45.json', 2274422, '09d628ac59dde4dd5f2c6cb159a3019f1ac95761c012d2eea347991aadc8ee08'), ('https://raw.githubusercontent.com/yazinsai/tilawa/dd54b48e923428b26e937e6808cf79f616ecd205/web/frontend/e2e/fixtures/multi_036_001_005.wav', 'sample.wav', 2522596, '016bf3b4df7fd1d85e1c143e8e36a7368f0204ec2dc0c7a12ab3e57f04070302')]
for source,name,size,digest in assets:
    dest=args.output/name;dest.parent.mkdir(parents=True,exist_ok=True)
    if not dest.exists():
        temporary=dest.with_suffix(dest.suffix+'.download')
        try:
            subprocess.run(['curl','--fail','--location','--silent','--show-error','--retry','2','--max-time','120',source if source.startswith('https:') else base+source,'--output',str(temporary)],check=True)
            data=temporary.read_bytes()
        finally:temporary.unlink(missing_ok=True)
    else:data=dest.read_bytes()
    assert len(data)==size and hashlib.sha256(data).hexdigest()==digest,f'Official asset integrity failed: {name}'
    if not dest.exists():dest.write_bytes(data)
    print(name,'verified')
