"""Build only from the checked snapshot. Never replace a player's Save folder."""
import sys, shutil, hashlib, zlib, csv, json, argparse
from pathlib import Path
from export_scripts import ScriptArchive, decode

ROOT=Path(__file__).resolve().parents[1]
BASE=ROOT/'Game'
WORK=ROOT/'work'/'phase2'
ENGINE=WORK/'engine'
SRC=ROOT/'src'
TESTS=ROOT/'tests'

def number(n):
    if n==0:return b'\0'
    if 0<n<123:return bytes([n+5])
    if -124<n<0:return bytes([n+251])
    for size in range(1,5):
        if -(256**size)<=n<256**size:
            return bytes([size if n>=0 else 256-size])+(n%(256**size)).to_bytes(size,"little")
    raise ValueError(n)

def string(s):return b'"'+number(len(s))+s

def pack(items):
    out=bytearray(b'\x04\x08['+number(len(items)))
    for sid,name,src in items:
        out+=b'[\x08i'+number(sid)+string(name)+string(src)
    assert ScriptArchive(out).read()==items
    return out

def text(p):return p.read_text(encoding='utf-8-sig')
def plugin(i,p,label=None):return [50000000+i,(label or p.stem).encode(),zlib.compress(text(p).encode())]

def assemble(test=None,modern=False,full=False):
    items=ScriptArchive((BASE/'Data/Scripts.rxdata').read_bytes()).read()
    if modern:
        from modern import adapt
        adapt(items)
    extra=[]
    if full:
        base_mods=['controls','input','fx','save_features','data/v04_data','story_state','save_ext','reader','intro','auto','ui/battle_entities','enemy_bars','battle']
        ui_mods=[
            'ui/theme','ui/hires_layer','ui/typography','ui/animation','ui/assets','ui/audio','ui/components',
            'ui/notify','ui/story_hint','ui/settings','ui/title','ui/dialogue','ui/battle',
            'ui/menu','ui/status','ui/inventory','ui/skills','ui/equipment','ui/save_load',
            'ui/map','ui/journal','ui/characters','ui/relationships','ui/clues','ui/explore_hints'
        ]
        for f in base_mods+ui_mods:
            p=SRC/(f+'.rb')
            if p.is_file():
                extra.append(plugin(len(extra),p,f.replace('/','_')))
    if test:
        suite={'skip':['playthrough','bars_check','auto_check'],
               'combat':['playthrough','bars_check','auto_check']}.get(test,[test])
        for f in ['capture']+suite:
            extra.append(plugin(len(extra),TESTS/(f+'.rb')))
        main=decode(zlib.decompress(items[-1][2]))[0].replace('\r','')
        main=main.split('rescue Errno::ENOENT')[0] + '''
rescue SystemExit
  raise
rescue Exception => e
  File.open("Fail.txt","wb"){|f| f.puts(e.class.to_s, e.message, e.backtrace)}
end
'''
        items[-1][2]=zlib.compress(main.encode())
    items[-1:-1]=extra
    return pack(items)

def verify():
    with open(ROOT/'baseline-sha256.csv',encoding='utf-8-sig') as f:
        expected={r['Path'].replace('\\','/'):r['SHA256'].lower() for r in csv.DictReader(f)}
    assert len(expected)==843
    for name,sha in expected.items():
        if hashlib.sha256((BASE/name).read_bytes()).hexdigest()!=sha:raise ValueError(name)
    return expected

def sync_extra_assets(src_dir, dst_dir, patterns=('*.png',)):
    if not src_dir.is_dir():
        return
    for pat in patterns:
        for p in src_dir.rglob(pat):
            rel = p.relative_to(src_dir)
            t = dst_dir / rel
            if not t.exists() or hashlib.sha256(t.read_bytes()).hexdigest() != hashlib.sha256(p.read_bytes()).hexdigest():
                t.parent.mkdir(parents=True, exist_ok=True)
                shutil.copy2(p, t)

def build(dest,test=None,modern=False,full=False,fast=False,hd=False):
    data=assemble(test,modern,full)
    files=verify()
    if dest.exists():
        if not (dest/'.rainblood-build').is_file():raise ValueError('Not an existing preview directory')
        if (dest/'.rainblood-build').read_text()!=str((test,modern,full)):raise ValueError('Test/preview path collision')
    else:
        dest.mkdir(parents=True)
        (dest/'.rainblood-build').write_text(str((test,modern,full)))
    (dest/'Save').mkdir(exist_ok=True)
    for name,sha in files.items():
        if name.startswith('Save/') or name=='Data/Scripts.rxdata':continue
        if modern and name in ('Game.exe','Game.ini','RGSS102J.dll','screenshot.dll'):continue
        target=dest/name
        if not target.exists() or hashlib.sha256(target.read_bytes()).hexdigest()!=sha:
            target.parent.mkdir(exist_ok=True,parents=True)
            shutil.copy2(BASE/name,target)
    if modern and full:
        sync_extra_assets(ROOT/'assets'/'ui', dest/'Graphics'/'UI', ('*.png',))
        sync_extra_assets(ROOT/'assets'/'audio'/'ui', dest/'Audio'/'SE'/'UI', ('*.ogg',))
        if hd:
            sync_extra_assets(ROOT/'assets'/'hd', dest/'Graphics'/'HD')
        else:
            # 同步经验证的主角高清头像母版供人物状态/菜单高分辨率 slot 使用
            portraits_src = ROOT/'assets'/'hd'/'portraits'
            portraits_dst = dest/'Graphics'/'HD'/'portraits'
            if portraits_src.is_dir():
                for p in portraits_src.glob('1*.png'):
                    t = portraits_dst / p.name
                    if not t.exists() or hashlib.sha256(t.read_bytes()).hexdigest() != hashlib.sha256(p.read_bytes()).hexdigest():
                        t.parent.mkdir(parents=True, exist_ok=True)
                        shutil.copy2(p, t)
    (dest/'Data/Scripts.rxdata').write_bytes(data)
    if test=='legacy':
        for slot in (BASE/'Save').glob('Yuxue1_*'):
            shutil.copy2(slot,dest/'Save'/slot.name)
    if modern:
        from modern import install
        install(ENGINE,dest,test)
    if fast:(dest/'Fast.txt').touch()
    elif test and (dest/'Fast.txt').exists():(dest/'Fast.txt').unlink()
    print(dest)
    return dest

if __name__=='__main__':
    p=argparse.ArgumentParser()
    p.add_argument('name')
    p.add_argument('--test',choices=['playthrough','smoke','slots','legacy','review','dialogue','skip','combat','menu_ui','v04_systems','v042_polish','v043_fixes','auto_strategy'])
    p.add_argument('--modern',action='store_true')
    p.add_argument('--full',action='store_true')
    p.add_argument('--fast',action='store_true')
    p.add_argument('--hd',action='store_true')
    a=p.parse_args()
    if not a.name.replace('-','').replace('_','').replace('.','').isalnum() or a.name.startswith('.') or a.name.endswith('.'):p.error('Invalid directory')
    if not a.test and not (a.modern and a.full and not a.fast):p.error('Incomplete preview')
    build((WORK if a.test else ROOT/'builds')/a.name,a.test,a.modern,a.full,a.fast,a.hd)

