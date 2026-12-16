"""Verify read-only UI claims against the working copy. No engine execution."""
from pathlib import Path
from collections import Counter
import sys
sys.dont_write_bytecode = True
root = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(root / 'tools' / 'events'))
from index_events import read, load_data, records
_, maps, common, system = load_data()
pages = {k: p['list'] for k, *_, p in records(maps, common)}
for troop in read('Troops'):
    if troop:
        for page_no, page in enumerate(troop['pages'], 1):
            pages[f"T{troop['id']:03}P{page_no:02}"] = page["list"]
counts = {k: Counter() for k in "MCT"}
cancels, switch50, speed = Counter(), [], []
choices = Counter()
for key,commands in pages.items():
    for i,c in enumerate(commands, 1):
        code, params = c['code'], c['parameters']
        counts[key[0]][code] += 1
        if code == 102:
            cancels[params[1]] += 1
            choices[len(params[0])] += 1
        if code == 121 and params[0] <= 50 <= params[1]:
            switch50.append((key,i,params[2]))
        if code in [355,655] and '$mes_speed' in params[0]:
            speed.append((key,i,params[0]))
        if code in [355,655] and 'chat(' in params[0]:
            counts[key[0]]['chat'] += 1
for k,values in {'M':[1286,601,17,0,1278],'C':[89,107,14,0,69],'T':[22,30,0,0,0]}.items():
    got = [counts[k][code] for code in [101,401,102,103,'chat']]
    assert got == values,(k,got)
    print(k,'101/401/102/103/chat',got)
assert cancels == {2:16,0:11,3:2,4:1,5:1}
assert choices == {2:22,3:3,4:6}
assert switch50 == [('C002',2,0),('C012',2,0),('C012',183,1)]
assert sorted(speed) == [('C094',1,'$mes_speed=1'),('C094',16,'$mes_speed=0'),('M004E001P08',1,'$mes_speed=2')]
print('cancel codes',cancels,'options',choices,'S050',switch50,'speed',speed)
def command(key, i, code):
    c=pages[key][i-1]
    assert c['code']==code
    return c['parameters']
assert command('M004E001P01',1,117)==[94]
for i in (7,8,9,11):
    print('C094',i, command('C094',i,401 if i in (8,9) else 101)[0])
assert command('M033E010P02',4,102)[1]==2
assert command('M033E010P02',23,111)==[8,40]
assert command('M033E010P02',29,122)==[4,4,1,0,1]
assert command('M033E010P02',30,126)==[40,1,0,1]
assert [read('Items')[i]['common_event_id'] for i in (51,52)] == [2,12]
for n in (36,52,122,141):
    assert [command('C002',n+i,c) for i,c in enumerate([101,401,401,401,101])]
assert (root / "Game/Graphics/Pictures/pause.png").is_file()
assert system['words']['sp']=='杀气'
scripts = sorted((root / 'work' / 'scripts').glob('*.rb'))
assert len(scripts)==106
for n, line, token in [(1,89,"picture('pause')"),(25,212,'Input.dir4'),(33,131,'repeat?'),(73,40,'new(88'),(74,122,'Input::B'),(75,26,'new(160'),(84,48,'Window_Message.new'),(92,79,'18'),(92,389,'font_size+10'),(92,693,'160'),(92,979,'Window_FukiMessage.new'),(95,30,'320'),(102,358,'Screen::shot'),(105,18,'楷体')]:
    assert token in scripts[n].read_text(encoding='utf-8').splitlines()[line - 1]
print("OK")
