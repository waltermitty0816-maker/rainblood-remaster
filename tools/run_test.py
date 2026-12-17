"""Launch a test-only copy created by build.py; the Ruby driver never sends OS keys."""
import sys,subprocess,time,os
from pathlib import Path
root=Path(__file__).resolve().parents[1]/'work/phase2'
name=sys.argv[1]
assert name.replace('-','').replace('_','').isalnum()
folder=root/name
assert folder.resolve().parent == root.resolve() and (folder/'.rainblood-build').read_text().startswith("('")
for entry in ('Done.txt','Fail.txt','Playtest.log'):
    p=folder/entry
    if p.is_file():p.unlink()
opts=subprocess.STARTUPINFO()
opts.dwFlags |= subprocess.STARTF_USESHOWWINDOW
opts.wShowWindow=5 if "--visible" in sys.argv else subprocess.SW_HIDE
env=os.environ.copy()
env['ALSOFT_DRIVERS']='null'
with (folder/'Engine.log').open('wb') as log:
    proc=subprocess.Popen([str(folder/'Game.exe')],cwd=folder,env=env,stdout=log,stderr=log,startupinfo=opts)
    print(name,proc.pid,flush=True)
    try:
        proc.wait(timeout=int(sys.argv[2]) if len(sys.argv)>2 else 180)
    except subprocess.TimeoutExpired:
        print('Test deadline exceeded')
        proc.terminate()
        proc.wait(8)
for entry in ('Engine.log','Playtest.log','Fail.txt','Done.txt'):
    p=folder/entry
    if p.is_file():print(entry,p.read_text(encoding='utf-8',errors='replace')[-1100:])
sys.exit(0 if (folder/'Done.txt').is_file() and (folder/'Done.txt').read_bytes().startswith(b'PASS') else 1)

