"""Fetch the pinned official Win64 runtime with authenticated gh, or use a cached zip."""
from pathlib import Path
from hashlib import sha256
import subprocess
import zipfile

WORK=Path(__file__).resolve().parents[1]/'work/phase2'
ZIP=WORK/'mkxp.zip'
DIGEST='68043fbfb5d18190ad79ad4d252164dd7833e90229f2a991ad7bbbbe3fff059b'
ARTIFACT='repos/mkxp-z/mkxp-z/actions/artifacts/14735927955/zip'
if __name__=='__main__':
    WORK.mkdir(parents=True,exist_ok=True)
    if not ZIP.exists():
        tmp=WORK/'mkxp.part'
        with tmp.open('wb') as stream:
            subprocess.run(['gh','api',ARTIFACT],stdout=stream,check=True)
        if sha256(tmp.read_bytes()).hexdigest()!=DIGEST:
            raise RuntimeError('Wrong artifact digest')
        tmp.replace(ZIP)
    if sha256(ZIP.read_bytes()).hexdigest()!=DIGEST:
        raise RuntimeError('Wrong artifact digest')
    with zipfile.ZipFile(ZIP) as archive:
        for name in ('LICENSE.txt','mkxp-z.x86_64.exe'):
            archive.extract(name,WORK/'engine')
    print('Verified',DIGEST)

