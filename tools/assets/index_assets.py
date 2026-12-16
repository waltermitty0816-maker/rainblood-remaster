"""Read metadata only, without playing the game or altering any source assets.
Requires Pillow and tools/events/index_events.py.
"""
from collections import Counter, defaultdict
from pathlib import Path
from hashlib import sha256
import csv
import io
import re
import struct
import sys

from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'tools/events'))
from index_events import load_data, read, records

BASE = ROOT / 'Game'
OUT = ROOT / 'docs/data'


def write(name, headers, rows):
    dest = OUT / ('05-' + name + '.csv')
    def safe(v):
        if isinstance(v, str) and v.lstrip().startswith(('=', '+', '-', '@')):
            return "'" + v
        return v
    with dest.open('w', encoding='utf-8-sig', newline='') as stream:
        writer = csv.writer(stream)
        writer.writerow(headers.split())
        for row in rows:
            assert len(row) == len(headers.split()), (headers, row)
            writer.writerow([safe(v) for v in row])
    print(dest.name, len(rows))


def audio_meta(data):
    if data.startswith(b'OggS'):
        # A single Vorbis logical stream per asset in this game.
        i = 0
        pages = []
        serials = set()
        while i < len(data):
            assert data[i:i+4] == b'OggS' and data[i+4] == 0
            n = data[i+26]
            start = i+27+n
            end = start + sum(data[i+27:start])
            serials.add(data[i+14:i+18])
            pages.append((data[i+5], int.from_bytes(data[i+6:i+14], 'little'), start))
            i = end
        p = pages[0][2]
        assert len(serials)==1 and i==len(data)
        assert data[p:p+7] == b'\x01vorbis' and pages[-1][1] < (1<<63)
        channels, rate = struct.unpack_from('<BI',data,p+11)
        return 'Ogg Vorbis', channels, rate, '', pages[-1][1], ('末页采样位置' if pages[-1][0]&4 else '末页无EOS标记，仅作估算')
    assert data[:4] == b'RIFF' and data[8:12] == b'WAVE'
    i = 12
    chunks = {}
    while i < len(data)-7:
        key, n = struct.unpack_from('<4sI',data,i)
        chunks[key]=data[i+8:i+8+n]
        assert len(chunks[key])==n
        i+=8+n+(n%2)
    tag, channels, rate, _, align, bits = struct.unpack_from('<HHIIHH',chunks[b'fmt '])
    size = len(chunks[b'data'])
    assert size % align == 0
    if tag == 2:
        spb = struct.unpack_from('<H',chunks[b'fmt '],18)[0]
        assert spb == (align - channels*7)*2//channels+2
        samples = (size//align)*spb
        how = '完整块数×每块采样数'
    else:
        samples = size//align
        how = '数据长度÷帧长'
    if b'fact' in chunks:
        samples = struct.unpack_from('<I',chunks[b'fact'])[0]
        how = 'fact采样数'
    return {1:'WAV PCM',2:'WAV MS ADPCM',6:'WAV A-law'}[tag], channels, rate, bits, samples, how


def collect():
    info,maps,common,system = load_data()
    locations = defaultdict(list)
    files = {}
    names = {}
    for category in ('Graphics','Audio'):
        for p in sorted((BASE/category).glob('*/*')):
            if not p.is_file(): continue
            key = (p.parent.name, p.stem.casefold())
            assert key not in files
            files[key] = p
    def add(cat,name,where,rule='字段',volume='',pitch=''):
        if not name: return
        if isinstance(name,dict):
            volume,pitch,name = name['volume'],name['pitch'],name['name']
            if not name: return
        key = (cat,name.casefold())
        names[key] = name
        if cat=='Heads' and key not in files: return  # non-file labels use the text fallback
        locations[key].append((where,rule,name,volume,pitch))
    cols = {'title_name':'Titles', 'gameover_name':'Gameovers', 'windowskin_name':'Windowskins',
            'battleback_name':'Battlebacks', 'battle_transition':'Transitions', 'battler_name':'Battlers',
            'character_name':'Characters', 'icon_name':'Icons', 'animation_name':'Animations',
            'tileset_name':'Tilesets', 'panorama_name':'Panoramas','fog_name':'Fogs'}
    def fields(obj,loc,rule='字段'):
        for field, value in obj.items():
            pos = f'{loc}.{field}'
            if field in cols:
                add(cols[field],value,pos,rule)
                if value and field=='panorama_name':
                    for suf in ('_2','_3'):
                        add('Panoramas',value+suf,pos,rule+'＋094:114–115')
            if field.endswith(('_se','_me','_bgm')): add(field.split('_')[-1].upper(),value,pos,rule)
            if field=='autotile_names':
                for n,f in enumerate(value,1): add('Autotiles',f,pos+f'[{n}]',rule)
            if field=='timings':
                for n,t in enumerate(value,1): add('SE',t['se'],pos+f'[{n}].se')
    fields(system,'System')
    used_tiles = {m['tileset_id'] for m in maps.values()}
    for table in ['Actors','Armors','Weapons','Items','Skills','Enemies','Animations','Tilesets']:
        for i,obj in enumerate(read(table)):
            if obj is not None: fields(obj,f'{table}[{i}]','未绑定地图的图块集' if table=='Tilesets' and i not in used_tiles else '字段')
    for i,m in maps.items():
        for ch in ('bgm','bgs'):
            add(ch.upper(),m[ch],f'M{i:03}.{ch}','自动播放' if m['autoplay_'+ch] else '未启用自动播放')
    def route(obj,base):
        for j,c in enumerate(obj['list'],1):
            if c['code'] in (41,44):
                add({41:'Characters',44:'SE'}[c['code']],c['parameters'][0],base+f'.move[{j}]')
    pages = [(key,p) for key,i,j,k,e,p in records(maps,common)]
    for i,t in enumerate(read('Troops')):
        if t: pages.extend((f'T{i:03}P{j:02}',p) for j,p in enumerate(t['pages'],1))
    for key,page in pages:
        if 'graphic' in page:
            fields(page['graphic'],key+'.graphic')
            route(page['move_route'],key)
        for n,c in enumerate(page['list'],1):
            op,p = c['code'],c['parameters']
            where = f'{key}#{n}({op})'
            cats = {131:'Windowskins',132:'BGM',133:'ME',222:'Transitions',241:'BGM',245:'BGS',249:'ME',250:'SE'}
            if op in cats: add(cats[op],p[0],where)
            if op==204: add(['Panoramas','Fogs','Battlebacks'][p[0]],p[1],where)
            if op==231: add('Pictures',p[1],where)
            if op==322:
                add('Characters',p[1],where)
                add('Battlers',p[3],where)
            if op==209: route(p[1],where)
            if op in (355,655):
                match = re.search(r'\bchat\s*\([^,]*,\s*"([^"]*)"',p[0])
                if match: add('Heads',match.group(1),where,'头像候选＋092:599–610')
    sources = {p.stem:p.read_text(encoding='utf-8').splitlines() for p in (ROOT/'work/scripts').glob('*.rb')}
    assert len(sources)==106
    for key,lines in sources.items():
        for n,line in enumerate(lines,1):
            if line.lstrip().startswith('#'): continue
            for cat,sym in [('Pictures','picture'),('Icons','icon'),('Windowskins','windowskin'),('Battlers','battler')]:
                for f in re.findall(r'''RPG::Cache\.'''+sym+r'''\(\s*['"]([^'"]+)['"]''',line):
                    add(cat,f,f'{key}.rb:{n}','脚本常量')
    skin = re.search(r'FUKI_SKIN_NAME\s*=\s*"([^"]+)"', sources['092'][74]).group(1)
    for n,suffix in ((75,''),(454,'_top'),(463,'_under')):
        add('Windowskins',skin+suffix,f'092.rb:{n}','气泡皮肤')
    assert '_Head.png' in sources['059'][37]
    for actor_id in system['party_members']:
        add('Battlers',read('Actors')[actor_id]['name']+'_Head',f'059.rb:38 + Actors[{actor_id}]','按初始队伍推导')
    return files,locations,names


def main():
    OUT.mkdir(exist_ok=True,parents=True)
    files,refs,names = collect()
    images,audio,edges,missing = [],[],[],[]
    duplicates = defaultdict(list)
    pathstr = lambda p:p.relative_to(BASE).as_posix()
    for (cat,k),path in files.items():
        data = path.read_bytes()
        digest = sha256(data).hexdigest()
        duplicates[digest].append(pathstr(path))
        head = [pathstr(path),cat,len(data),len(refs.get((cat,k),[]))]
        if path.parts[-3]=='Graphics':
            with Image.open(io.BytesIO(data)) as img:
                alpha='A' in img.getbands()
                trans='transparency' in img.info
                lo,hi=img.convert('RGBA').getchannel('A').getextrema() if alpha or trans else (255,255)
                images.append(head+[img.format,img.width,img.height,img.mode,int(alpha),int(trans),lo,hi,digest])
        else:
            codec,channels,rate,bits,samples,how=audio_meta(data)
            audio.append(head+[codec,channels,rate,bits,samples,round(samples/rate,6),how,digest])
    for key,items in sorted(refs.items()):
        cat,k=key
        path=files.get(key)
        for where,rule,name,vol,pitch in items:
            status=('精确匹配' if name==path.stem else '大小写差异') if path else '未匹配'
            edges.append([cat,name,where,rule,vol,pitch,status,pathstr(path) if path else ''])
        if not path:
            missing.append([cat,names[key],len(items),items[0][0],'、'.join(sorted(set(i[1] for i in items)))])
    common='相对Game路径 类别 字节数 静态引用位置数 '
    write('图像',common+'格式 宽 高 像素模式 独立Alpha 透明标记 Alpha最小 Alpha最大 SHA256',images)
    write('音频',common+'编码 声道数 采样率Hz 编码位深 采样帧 估计秒数 采样依据 SHA256',audio)
    write('资源引用','类别 引用名 定位 规则 音量 音高 匹配结果 相对Game路径',edges)
    write('未匹配引用','类别 候选名 位置数 首个定位 规则',missing)
    print('duplicate groups',sum(len(s)>1 for s in duplicates.values()),'same extras',len(files)-len(duplicates))
    print('matched images/audio',sum(r[3]>0 for r in images),sum(r[3]>0 for r in audio))
    print('image mode/alpha',Counter((r[7],r[8],r[9],r[10]<255) for r in images))
    print('audio codecs',Counter(r[4] for r in audio), 'seconds',sum(r[9] for r in audio))
    print('matches',Counter(r[6] for r in edges),'missing categories',Counter(r[0] for r in missing))
    for cat in sorted(set(r[1] for r in images)):
        rows=[r for r in images if r[1]==cat]
        print(cat,len(rows),sum(r[3]>0 for r in rows),sum(r[10]<255 for r in rows),Counter((r[5],r[6]) for r in rows).most_common(3))
    for cat in sorted(set(r[1] for r in audio)):
        rows=[r for r in audio if r[1]==cat]
        print(cat,len(rows),sum(r[3]>0 for r in rows),sum(r[9] for r in rows),Counter(r[4] for r in rows))
    for item in missing[:12]:print(item)

if __name__=='__main__':
    main()
