"""Read the Rainblood workspace. Does not load any executable or execute game scripts."""
from pathlib import Path
from collections import Counter
from hashlib import sha256
import csv, re, struct, json
from PIL import Image

work = Path(__file__).resolve().parents[1]
base = work.parent
game = base / 'Game'
with (base / 'baseline-sha256.csv').open(encoding='utf-8-sig') as stream:
    expected = {r['Path'].replace('\\','/'):r['SHA256'].lower() for r in csv.DictReader(stream)}
for name in ('Game.exe','RGSS102J.dll','screenshot.dll','Game.ini','Data/Scripts.rxdata'):
    data = (game/name).read_bytes()
    if sha256(data).hexdigest() != expected[name]:
        raise ValueError(f'baseline mismatch: {name}')
    if name.endswith(('.exe','.dll')):
        head = struct.unpack_from('<I', data, 0x3c)[0]
        if data[head:head+4] != b'PE\x00\x00':
            raise ValueError(f'not PE: {name}')
        print(name, 'Machine', hex(struct.unpack_from('<H', data, head+4)[0]),
              'OptionalHeader.Magic', hex(struct.unpack_from('<H', data, head+24)[0]))
print('Game.ini (cp936)',(game/'Game.ini').read_text(encoding='cp936'))
for name in ('Yuxue1.ini','Yuxue2.exe'):
    print(name, 'exists in Game', (game/name).exists())
for d in ('Titles','Battlebacks','Pictures','Panoramas','Gameovers','Fogs','Transitions'):
    dims = {}
    for p in (game/'Graphics'/d).iterdir():
        if p.is_file():
            with Image.open(p) as im:
                dims[p.stem] = im.size
    print(d, len(dims), '640x480', sum(k==(640,480) for k in dims.values()))
    if d=='Panoramas':
        triples = {k for k in dims if k+'_2' in dims and k+'_3' in dims}
        members = {k+s for k in triples for s in ('','_2','_3')}
        print('triples', len(triples), 'other', sorted(dims.keys()-members))
        print('80x80',Counter(k[-2:] for k in dims if dims[k]==(80,80)))
        print('samples', {k:[dims[k+s] for s in ('','_2','_3')] for k in ('map1','templeout','puzzle','long')})
sections = json.loads((work/'scripts/index.json').read_text(encoding='utf-8'))
print('script sections',len(sections), 'lines',sum(s['lines'] for s in sections))
for pattern in (r'\bWin32API\b',r'\b(?:640|480)\b',r'@panarama\w*',r'Graphics\.frame_rate\s*[+*/-]?=(?!=)'):
    refs = {}
    for s in sections:
        lines = (work/'scripts'/s['file']).read_text(encoding='utf-8').splitlines()
        ids = [i for i,l in enumerate(lines,1) if not l.lstrip().startswith('#') and re.search(pattern,l)]
        if ids: refs[s['file']] = ids
    print(pattern,len(refs),'scripts',sum(map(len,refs.values())),'lines')
    if len(refs)<10: print(refs)
for p in (game/'Data').glob('*.rxdata'):
    if p.name != 'Scripts.rxdata':
        hits = [(m.group().decode(),m.start()) for m in re.finditer(rb'Win32API|Yuxue2\.exe|panorama_(?:name|hue)\s*=',p.read_bytes())]
        if hits:print(p.name,hits)


# Reuse the workspace's read-only event reader for geometry and script commands.
import sys
sys.dont_write_bytecode = True
sys.path.insert(0,str(base))
from tools.events.index_events import read
maps = {int(p.stem[3:]):read(p.stem) for p in sorted((game/'Data').glob('Map[0-9][0-9][0-9].rxdata'))}
tiles = read('Tilesets')
system = read('System')
common = [c for c in read('CommonEvents') if c]
troops = [t for t in read('Troops') if t]
print('system', {k:system[k] for k in ['start_map_id','start_x','start_y','title_name','battle_transition']})
print('maps',len(maps),'20 wide',sum(m['width']==20 for m in maps.values()),
      '20 x 15',sum((m['width'],m['height'])==(20,15) for m in maps.values()))
panorama = [tiles[m['tileset_id']]['panorama_name'] for m in maps.values()]
print('nonempty panorama',sum(bool(s) for s in panorama),'distinct',len(set(panorama)-{''}))
print('max troop size',max(len(t['members']) for t in troops))
for i in [1,4,31,33,37,63]:
    m = maps[i]
    print('map',i,m['width'],m['height'],tiles[m['tileset_id']]['panorama_name'])
sources = {
    'maps':[p for m in maps.values() for e in m['events'].values() for p in e['pages']],
    'common':common,
    'troops':[p for t in troops for p in t['pages']]}
for source, entries in sources.items():
    print('code 204', source, Counter(c['parameters'][0] for p in entries for c in p['list'] if c['code']==204))
