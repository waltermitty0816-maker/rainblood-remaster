#!/usr/bin/env python3
"""Read Rainblood's RMXP data as plain values and rebuild the event indexes.
No Ruby interpreter, game or user-defined data loaders are invoked.
"""
from pathlib import Path
from collections import Counter, defaultdict
import re
import csv
import json

ROOT = Path(__file__).resolve().parents[2]
DATA = ROOT / "Game" / "Data"
OUT = ROOT / "docs" / "data"

class Reader:
    """Read only the Marshal 4.8 types used here. Binary user payloads are opaque."""
    def __init__(self, path):
        self.data = path.read_bytes()
        self.i = 0
        self.syms, self.objs = [], []

    def take(self, n):
        if n < 0 or self.i + n > len(self.data):
            raise ValueError(f"Invalid chunk at {self.i}")
        self.i += n
        return self.data[self.i-n:self.i]

    def num(self):
        n = int.from_bytes(self.take(1), "little", signed=True)
        if n == 0: return 0
        if n > 4: return n - 5
        if n < -4: return n + 5
        return int.from_bytes(self.take(abs(n)), "little") - ((1 << (-8*n)) if n < 0 else 0)

    def register(self, obj):
        self.objs.append(obj)
        return obj

    def val(self):
        k = self.take(1)
        if k == b"0": return None
        if k == b"T": return True
        if k == b"F": return False
        if k == b"i": return self.num()
        if k == b":":
            self.syms.append(self.take(self.num()).decode("utf-8"))
            return self.syms[-1]
        if k == b";": return self.syms[self.num()]
        if k == b"@": return self.objs[self.num()]
        if k == b'"': return self.register(self.take(self.num()).decode("utf-8"))
        if k == b"f": return self.register(float(self.take(self.num()).split(b"\0")[0]))
        if k == b"[":
            obj = self.register([])
            for _ in range(self.num()): obj.append(self.val())
            return obj
        if k in (b"{", b"o"):
            obj = self.register({})
            if k == b"o": obj["_type"] = self.val()
            for _ in range(self.num()):
                key = self.val()
                if k == b"o": key = key.removeprefix("@")
                if key in obj: raise ValueError(f"Repeated key {key!r}")
                obj[key] = self.val()
            return obj
        if k == b"u":
            return self.register({"_type":self.val(), "_bytes":self.take(self.num())})
        raise ValueError(f"Unsupported Marshal tag {k!r} at byte {self.i-1}")

    def load(self):
        if self.take(2) != b"\x04\x08": raise ValueError("Expected Ruby Marshal 4.8")
        obj = self.val()
        if self.i != len(self.data): raise ValueError("Trailing bytes")
        return obj

def read(stem):
    return Reader(DATA / (stem + ".rxdata")).load()

def load_data():
    info = read("MapInfos")
    maps = {int(p.stem[3:]):Reader(p).load() for p in sorted(DATA.glob("Map[0-9][0-9][0-9].rxdata"))}
    common = {i:c for i,c in enumerate(read("CommonEvents")) if c is not None}
    system = read("System")
    if info.keys() != maps.keys(): raise ValueError("MapInfos mismatch")
    for i,m in maps.items():
        if m["_type"]!="RPG::Map": raise ValueError(f"Map {i}")
        for j,e in m["events"].items():
            if e["id"]!=j: raise ValueError(f"Event {i}:{j}")
    for j,c in common.items():
        if j!=c["id"]: raise ValueError(f"Common {j}")
    return info,maps,common,system

MAP_TRIGGER = ("按键", "玩家接触", "事件接触", "自动执行", "并行处理")
COMMON_TRIGGER = ("被调用", "自动执行", "并行处理")
OPS = ("=", "+=", "-=", "*=", "/=", "%=")
REL = ("==", ">=", "<=", ">", "<", "!=")
DIRECTION = {0:"保持", 2:"下",4:"左",6:"右",8:"上"}
def records(maps,common):
    for i,m in maps.items():
        for j,e in sorted(m["events"].items()):
            for k,p in enumerate(e["pages"], 1):
                yield f"M{i:03}E{j:03}P{k:02}",i,j,k,e,p
    for i,e in common.items(): yield f"C{i:03}",0,i,0,e,e

def keyset(prefix, ids):
    return "、".join(f"{prefix}{i:03}" for i in sorted(set(ids)))

def valid_conds(page):
    a = page["condition"]
    conds = []
    for k in ("switch1","switch2"):
        if a[k+"_valid"]: conds.append((f"S{a[k+'_id']:03}","开"))
    if a["variable_valid"]: conds.append((f"V{a['variable_id']:03}",">="+str(a["variable_value"])))
    if a["self_switch_valid"]: conds.append(("独立"+a["self_switch_ch"],"开"))
    return conds

def formula(p):
    kind = p[3]
    if kind == 0: return str(p[4])
    if kind == 1: return f"V{p[4]:03}"
    if kind == 2: return f"随机({p[4]}…{p[5]})"
    if kind == 3: return f"物品{p[4]}数量"
    if kind == 4: return f"角色{p[4]}属性{p[5]}"
    return repr(p[3:])

def states(c,p):
    if c == 111 and p[0] == 0: yield f"S{p[1]:03}","分支读取",("开","关")[p[2]]
    if c == 111 and p[0] == 1:
        rhs = str(p[3]) if p[2]==0 else f"V{p[3]:03}"
        yield f"V{p[1]:03}","分支读取",REL[p[4]]+rhs
        if p[2]: yield rhs,"比较右值",""
    if c == 121:
        for i in range(p[0],p[1]+1): yield f"S{i:03}","写入",("开","关")[p[2]]
    if c == 122:
        for i in range(p[0],p[1]+1):
            yield f"V{i:03}","读改写" if p[2] else "写入", OPS[p[2]]+formula(p)
        if p[3]==1: yield f"V{p[4]:03}","读取","赋值来源"
    if c == 123: yield "独立"+p[0],"写入",("开","关")[p[1]]
    if c == 338 and p[2] == 1: yield f"V{p[3]:03}","读取","伤害量"

def write_csv(stem, header, rows):
    dest = OUT / ("02-" + stem + ".csv")
    # Prevent spreadsheet formula inference for names and expressions.
    def safe(v):
        if isinstance(v,str) and v.lstrip().startswith(("=", "+", "-", "@")): return "'"+v
        return v
    with dest.open("w",newline="",encoding="utf-8-sig") as f:
        w = csv.writer(f)
        w.writerow(header.split())
        for row in rows:
            if len(row)!=len(header.split()): raise ValueError((stem,row))
            w.writerow([safe(i) for i in row])
    print(dest.name,len(rows))

def build():
    info,maps,common,system = load_data()
    tiles = read("Tilesets")
    troops = read("Troops")
    OUT.mkdir(parents=True,exist_ok=True)
    locations, pages, crows, transfers, trace = [], [], [], [], []
    counters, tcounts = defaultdict(Counter),defaultdict(Counter)
    exits, entrances, calls = defaultdict(set),defaultdict(set),defaultdict(list)
    state_names = {}
    for stem,field in (("S","switches"),("V","variables")):
        for i,s in enumerate(system[field]):
            if i: state_names[f"{stem}{i:03}"] = s
    for typ,db in (("道具","Items"),("技能","Skills")):
        for i,x in enumerate(read(db)):
            if x and x["common_event_id"]: calls[x["common_event_id"]].append(typ+str(i))

    for file in sorted((ROOT/"work"/"scripts").glob("[0-9][0-9][0-9].rb")):
        for n,line in enumerate(file.read_text(encoding="utf-8-sig").splitlines(),1):
            if line.lstrip().startswith("#"): continue
            for ident in re.findall(r"\$data_common_events\[(\d+)\]",line):
                calls[int(ident)].append(file.name+"#"+str(n))
    def reference(key,n,c,st,mode,operand):
        if st.startswith("独立"): st = key.split("P")[0] + "." + st
        trace.append((st, state_names.get(st,""), key, n, c, mode, st+operand))
    for key,i,j,k,e,p in records(maps,common):
        cs = Counter(x["code"] for x in p["list"])
        if p["list"][-1]["code"] != 0: raise ValueError("Missing terminator "+key)
        counters[i].update(cs)
        tcounts[i].update([p["trigger"]])
        flags, actions = valid_conds(p) if i else [], []
        for st,cond in flags: reference(key,"","页",st,"页条件",cond)
        cond_text = " 且 ".join(st+v for st,v in flags) or "无条件"
        for n,x in enumerate(p["list"],1):
            c, pars = x["code"], x["parameters"]
            loc = key + "#" + str(n)
            for st,role,op in states(c,pars):
                reference(key,n,c,st,role,op)
                actions.append(f"#{n} {st}{op}")
            if c == 117:
                if pars[0] not in common: raise ValueError(loc)
                calls[pars[0]].append(loc)
                actions.append(f"#{n} C{pars[0]:03}")
            if c == 201:
                mode,d,d_x,d_y,face,trans = pars
                if mode != 0 or d not in maps: raise ValueError(loc)
                if not (0<=d_x<maps[d]["width"] and 0<=d_y<maps[d]["height"]): raise ValueError(loc)
                exits[i].add(d)
                entrances[d].add(i)
                transfers.append((loc,i,info[i]["name"],e["name"],e["x"],e["y"],cond_text,x["indent"],d,info[d]["name"],d_x,d_y,DIRECTION[face],("默认","无")[trans],"原图" if d==i else "跨图"))
                actions.append(f"#{n} M{d:03}({d_x},{d_y})")
            if c == 301:
                if not troops[pars[0]]: raise ValueError(loc)
                actions.append(f"#{n} 敌群{pars[0]}")
            if c in (102,352,354): actions.append(f"#{n} "+{102:"选择",352:"存档",354:"标题"}[c])
        summary = (len(p["list"]),sum(cs.values())-cs[0],cs[101],cs[401],cs[102],cs[111],cs[355]," | ".join(actions))
        if i:
            m = maps[i]
            if not (0<=e["x"]<m["width"] and 0<=e["y"]<m["height"]): raise ValueError(key)
            pages.append((key,i,info[i]["name"],j,e["name"],e["x"],e["y"],k,MAP_TRIGGER[p["trigger"]],cond_text,p["graphic"]["character_name"],int(p["through"]),*summary))
        else:
            crows.append((key,e["name"],COMMON_TRIGGER[p["trigger"]],len(calls[j])," | ".join(calls[j]),*summary))
    for t in troops:
        if not t: continue
        for k,page in enumerate(t["pages"],1):
            key = f"T{t['id']:03}P{k:02}"
            if page["condition"]["switch_valid"]:
                reference(key,"","页",f"S{page['condition']['switch_id']:03}","页条件","开")
            for n,x in enumerate(page["list"],1):
                for st,mode,op in states(x["code"], x["parameters"]):
                    reference(key,n,x["code"],st,mode,op)
    for e in read("Enemies"):
        if not e: continue
        for a_index,a in enumerate(e["actions"],1):
            if a["condition_switch_id"]:
                reference("敌人"+str(e["id"]),a_index,"行动",f"S{a['condition_switch_id']:03}","条件读取","开")
    for i,m in maps.items():
        tile = tiles[m["tileset_id"]]
        d = info[i]
        counts = counters[i]
        locations.append((i,d["name"],d["parent_id"],d["order"],m["width"],m["height"],m["tileset_id"],tile["panorama_name"],m["bgm"]["name"] if m["autoplay_bgm"] else "",m["bgs"]["name"] if m["autoplay_bgs"] else "",len(m["events"]),sum(tcounts[i].values()),tcounts[i][3],tcounts[i][4],sum(counts.values()),counts[101],counts[102],counts[301],keyset("T",m["encounter_list"]),m["encounter_step"],counts[201],keyset("M",exits[i]),keyset("M",entrances[i])))
    if set(calls)-set(common): raise ValueError("Dangling common event")
    summary_header = "记录数 非零记录 对话101 续行401 选择102 条件111 脚本355 关键指令按原序不展开分支"
    write_csv("地图", "地图ID 名称 编辑器父图 排序 宽格 高格 图块集ID 远景 自动音乐 自动环境音 事件数 页数 自动页 并行页 记录数 对话101 选择102 战斗301 随机敌群集合 遇敌步参数 转移数 转移目标 来源地图",locations)
    write_csv("事件页", "定位 地图ID 地图名 事件ID 事件名 初始X 初始Y 页码 触发方式 页条件 行走图 穿透 "+summary_header,pages)
    write_csv("公共事件", "定位 名称 触发方式 静态引用数 来源 "+summary_header,crows)
    write_csv("地图转移", "定位 源地图ID 源地图名 事件名 事件初始X 事件初始Y 页条件 指令缩进 目标地图ID 目标名 落点X 落点Y 朝向 过渡 范围",transfers)
    write_csv("状态引用", "状态ID 数据库名称 来源 指令序号 指令码 访问 表达式",sorted(trace,key=lambda row:(row[0],row[2],int(row[3] or 0))))
    write_csv("状态字典", "状态ID 数据库名称 直接引用数",[(s,v,sum(1 for r in trace if r[0]==s)) for s,v in state_names.items()])
    print("unique directed pairs",sum(len(ds) for ds in exits.values()))
    print("map record counts",sum(len(m["events"]) for m in maps.values()),len(pages),sum(sum(c.values()) for i,c in counters.items() if i))
    print("common records",sum(counters[0].values()))

def query(code):
    info,maps,common,system=load_data()
    for key,i,j,k,e,p in records(maps,common):
        if key != code: continue
        print(key,e["name"],valid_conds(p) if i else "")
        for n,c in enumerate(p["list"],1):
            print(f"{n:04}  "+("  "*c["indent"])+str(c["code"]),json.dumps(c["parameters"],ensure_ascii=False,default=lambda x:x.hex()))
        return
    raise SystemExit("Key not found, use e.g. M004E001P01 or C094")

if __name__=="__main__":
    import argparse
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--show", help="Read a single page or common event in the terminal, including spoilers.")
    args = ap.parse_args()
    if args.show: query(args.show)
    else: build()

