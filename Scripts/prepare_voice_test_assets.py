"""Pinned official SDK assets for simulator tests only; never app resources."""
import argparse,hashlib,subprocess
from pathlib import Path
parser=argparse.ArgumentParser();parser.add_argument('--output',type=Path,default=Path('build/VoiceTestAssets'));args=parser.parse_args()
base='https://tilawa.dev/v3/'
assets=[
 ('models/tilawa-v3-full-c16-l256-int8/1/model.onnx','models/tilawa-v3-full-c16-l256-int8@1/model.onnx',68114094,'411d8e8b2767953c456bb0fe1daa937b7de8631f8e88e8fbed647c3b09c4f6b0'),
 ('models/tilawa-v3-lite-c16-l256-int8/1/model.onnx','models/tilawa-v3-lite-c16-l256-int8@1/model.onnx',24869045,'532f6195f75e4801ce4f99797de891debc5dc6bde27d9cfc4d9a8ab87409533a'),
 ('reference/ref-v3.json','models/reference/ref-v3.json',8517268,'9e9cdfa8e6cf394306b0980d9a0db33040aa187fbb1ad2c797271eaf555ed077'),
 ('models/tilawa-v5-word-microscope-int8/1/model.onnx','models/tilawa-v5-word-microscope-int8@1/model.onnx',2293351,'419d9d508b8898e015043e64611961d63cbcee956f963f965b62f63827058013'),
 ('https://raw.githubusercontent.com/yazinsai/tilawa/dd54b48e923428b26e937e6808cf79f616ecd205/web/frontend/e2e/fixtures/multi_036_001_005.wav','sample.wav',2522596,'016bf3b4df7fd1d85e1c143e8e36a7368f0204ec2dc0c7a12ab3e57f04070302')
]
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
