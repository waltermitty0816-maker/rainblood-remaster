#!/usr/bin/env python3
"""Extract Rainblood: Town of Death structured indexes from RMXP Marshal 4.8 data.

Read-only against Game/Data/*.rxdata, docs/data/*.csv, and work/scripts/*.rb.
Outputs four JSON catalogs to assets/original-index/:
  - skills_catalog.json
  - items_equip_catalog.json
  - map_topology.json
  - story_progression_rules.json
"""

from __future__ import annotations

import csv
import json
import re
import struct
from collections import Counter, defaultdict
from pathlib import Path
from typing import Any

ROOT = Path(__file__).resolve().parents[2]
DATA_DIR = ROOT / "Game" / "Data"
DOCS_DATA_DIR = ROOT / "docs" / "data"
SCRIPTS_DIR = ROOT / "work" / "scripts"
OUT_DIR = ROOT / "assets" / "original-index"


class MarshalReader:
    """Safe Python-only Ruby Marshal 4.8 reader for RMXP .rxdata files."""

    def __init__(self, path: Path) -> None:
        self.data = path.read_bytes()
        self.i = 0
        self.syms: list[str] = []
        self.objs: list[Any] = []

    def take(self, n: int) -> bytes:
        if n < 0 or self.i + n > len(self.data):
            raise ValueError(f"Invalid read chunk {n} at offset {self.i}")
        chunk = self.data[self.i : self.i + n]
        self.i += n
        return chunk

    def num(self) -> int:
        n = int.from_bytes(self.take(1), "little", signed=True)
        if n == 0:
            return 0
        if n > 4:
            return n - 5
        if n < -4:
            return n + 5
        raw = int.from_bytes(self.take(abs(n)), "little")
        return raw - (1 << (-8 * n)) if n < 0 else raw

    def register(self, obj: Any) -> Any:
        self.objs.append(obj)
        return obj

    def val(self) -> Any:
        tag = self.take(1)
        if tag == b"0":
            return None
        if tag == b"T":
            return True
        if tag == b"F":
            return False
        if tag == b"i":
            return self.num()
        if tag == b":":
            sym = self.take(self.num()).decode("utf-8")
            self.syms.append(sym)
            return sym
        if tag == b";":
            return self.syms[self.num()]
        if tag == b"@":
            return self.objs[self.num()]
        if tag == b'"':
            return self.register(self.take(self.num()).decode("utf-8"))
        if tag == b"f":
            return self.register(float(self.take(self.num()).split(b"\0")[0]))
        if tag == b"[":
            arr: list[Any] = self.register([])
            for _ in range(self.num()):
                arr.append(self.val())
            return arr
        if tag in (b"{", b"o"):
            obj: dict[str, Any] = self.register({})
            if tag == b"o":
                obj["_type"] = self.val()
            for _ in range(self.num()):
                key = self.val()
                if tag == b"o" and isinstance(key, str):
                    key = key.removeprefix("@")
                if key in obj:
                    raise ValueError(f"Duplicate key {key!r}")
                obj[key] = self.val()
            return obj
        if tag == b"u":
            name = self.val()
            blob = self.take(self.num())
            rec: dict[str, Any] = self.register({"_type": name})
            if name == "Table":
                _, x, y, z, count = struct.unpack("<5I", blob[:20])
                if count != x * y * z or len(blob) != 20 + 2 * count:
                    raise ValueError("Invalid RMXP Table geometry")
                rec.update(
                    x=x,
                    y=y,
                    z=z,
                    values=list(struct.unpack(f"<{count}h", blob[20:])),
                )
            elif name == "Tone":
                r, g, b, gray = struct.unpack("<4d", blob)
                rec.update(red=r, green=g, blue=b, gray=gray)
            elif name == "Color":
                r, g, b, a = struct.unpack("<4d", blob)
                rec.update(red=r, green=g, blue=b, alpha=a)
            else:
                rec["_bytes_hex"] = blob.hex()
            return rec
        raise ValueError(f"Unsupported Marshal tag {tag!r} at {self.i - 1}")

    def load(self) -> Any:
        if self.take(2) != b"\x04\x08":
            raise ValueError("Expected Ruby Marshal 4.8 header")
        obj = self.val()
        if self.i != len(self.data):
            raise ValueError(f"Trailing bytes: {len(self.data) - self.i}")
        return obj


def read_rxdata(stem: str) -> Any:
    return MarshalReader(DATA_DIR / f"{stem}.rxdata").load()


def is_named(rec: dict[str, Any] | None) -> bool:
    return bool(rec and str(rec.get("name", "")).strip(" -"))


SCOPE_LABELS = {
    0: "无目标(依赖公共事件)",
    1: "敌单体",
    2: "敌全体",
    3: "己方单体",
    4: "己方全体",
    5: "己方单体(HP 0)",
    6: "己方全体(HP 0)",
    7: "使用者自身",
}

OCCASION_LABELS = {
    0: "通用(平时与战斗)",
    1: "仅战斗",
    2: "仅菜单",
    3: "不可直接使用(事件物品)",
}

PARAM_LABELS = {
    0: "无",
    1: "MaxHP",
    2: "MaxSP(最大杀气)",
    3: "力量(STR)",
    4: "灵巧(DEX)",
    5: "速度(AGI)",
    6: "内力(INT)",
}

DIRECTION_LABELS = {0: "保持原向", 2: "下", 4: "左", 6: "右", 8: "上"}
TRANSITION_LABELS = {0: "默认渐变", 1: "无过渡"}
ARMOR_KIND_LABELS = {0: "盾", 1: "头盔", 2: "身体防具", 3: "饰品"}


def summarize_ce_commands(ce: dict[str, Any]) -> list[str]:
    """Summarize real mechanical commands in a CommonEvent without guessing."""
    notes: list[str] = []
    for idx, cmd in enumerate(ce["list"], 1):
        code = cmd["code"]
        p = cmd["parameters"]
        if code == 313:
            op = "解除" if p[1] == 1 else "附加"
            notes.append(f"#{idx}: {op}状态 S{p[2]}")
        elif code == 318:
            op = "遗忘" if p[1] == 1 else "习得"
            notes.append(f"#{idx}: 角色{p[0]} {op}技能 {p[2]}")
        elif code == 337:
            notes.append(f"#{idx}: 播放战斗动画 {p[2]}")
        elif code == 338:
            src = f"V{p[3]:03}" if p[2] == 1 else str(p[3])
            notes.append(f"#{idx}: 伤害处理(目标索引{p[1]}, 伤害={src})")
        elif code == 121:
            val = "关" if p[2] else "开"
            notes.append(f"#{idx}: 开关S{p[0]:03}={val}")
        elif code == 122:
            if p[3] == 2:
                notes.append(f"#{idx}: V{p[0]:03}=随机({p[4]}..{p[5]})")
            elif p[3] == 3:
                notes.append(f"#{idx}: V{p[0]:03}=物品{p[4]}数量")
        elif code == 126:
            op = "失去" if p[1] else "获得"
            notes.append(f"#{idx}: {op}物品{p[0]}×{p[3]}")
        elif code == 106:
            notes.append(f"#{idx}: 等待{p[0]}帧(解释器实停{p[0]*2}帧)")
        elif code == 136:
            notes.append(f"#{idx}: 禁止遇敌开关={p[0]}")
    return notes


def build_skills_catalog(
    skills: list[Any],
    states: list[Any],
    common_events: list[Any],
    classes: list[Any],
    actors: list[Any],
    system: dict[str, Any],
    maps: dict[int, dict[str, Any]],
) -> dict[str, Any]:
    """Build skills_catalog.json strictly from Skills, States, CE, Classes, and scripts."""
    state_map: dict[int, dict[str, Any]] = {}
    for st in states[1:]:
        if is_named(st):
            state_map[st["id"]] = {
                "id": st["id"],
                "name": st["name"],
                "restriction": st["restriction"],
                "nonresistance": st["nonresistance"],
                "atk_rate": st["atk_rate"],
                "pdef_rate": st["pdef_rate"],
                "mdef_rate": st["mdef_rate"],
                "str_rate": st["str_rate"],
                "dex_rate": st["dex_rate"],
                "agi_rate": st["agi_rate"],
                "int_rate": st["int_rate"],
                "eva": st["eva"],
                "hit_rate": st["hit_rate"],
                "hold_turn": st["hold_turn"],
                "auto_release_prob": st["auto_release_prob"],
                "shock_release_prob": st["shock_release_prob"],
                "slip_damage": st["slip_damage"],
                "plus_state_set": st["plus_state_set"],
                "minus_state_set": st["minus_state_set"],
            }

    class1_learnings: dict[int, int] = {}
    for lr in classes[1]["learnings"]:
        class1_learnings[lr["skill_id"]] = lr["level"]

    # Scan scripts for skill-relevant behaviors (012.rb, 087.rb)
    s012 = (SCRIPTS_DIR / "012.rb").read_text(encoding="utf-8-sig")
    s087 = (SCRIPTS_DIR / "087.rb").read_text(encoding="utf-8-sig")
    attack_body = s012.split("def attack_effect")[1].split("def skill_effect")[0]
    basic_action_body = s087.split("def make_basic_action_result")[1].split("def set_target_battlers")[0]
    assert ".sp" not in attack_body and ".sp" not in basic_action_body

    # Collect map/CE learn/forget references for skills
    skill_script_refs: dict[int, list[str]] = defaultdict(list)
    for cid, ce in enumerate(common_events):
        if not ce:
            continue
        for idx, cmd in enumerate(ce["list"], 1):
            if cmd["code"] == 318:
                skill_script_refs[cmd["parameters"][2]].append(
                    f"C{cid:03}#{idx}: {'忘却' if cmd['parameters'][1] else '习得'}(角色{cmd['parameters'][0]})"
                )
    for mid, m in sorted(maps.items()):
        for eid, ev in sorted(m["events"].items()):
            for pid, pg in enumerate(ev["pages"], 1):
                for idx, cmd in enumerate(pg["list"], 1):
                    if cmd["code"] == 318:
                        skill_script_refs[cmd["parameters"][2]].append(
                            f"M{mid:03}E{eid:03}P{pid:02}#{idx}: {'忘却' if cmd['parameters'][1] else '习得'}(角色{cmd['parameters'][0]})"
                        )

    # Verify M020E003P02 MaxSP unlock event
    m020_p02 = maps[20]["events"][3]["pages"][1]["list"]
    m020_has_maxsp = any(c["code"] == 317 and c["parameters"] == [1, 1, 0, 0, 3000] for c in m020_p02)
    assert m020_has_maxsp, "M020E003P02 MaxSP +3000 command mismatch"

    # Actor 1 base MaxSP at level 90 from Actors[1].parameters (Table: [stat_id, level])
    actor1_params = actors[1]["parameters"]
    # RMXP Table shape is x=6 (0:MaxHP, 1:MaxSP, 2:STR, 3:DEX, 4:AGI, 5:INT), y=100 (level 0..99)
    maxsp_lv88 = actor1_params["values"][1 + 88 * actor1_params["x"]]
    maxsp_lv90 = actor1_params["values"][1 + 90 * actor1_params["x"]]

    elements = system["elements"]
    catalog_skills: list[dict[str, Any]] = []

    special_unlock_notes = {
        1: "职业1(黑伤) 40级习得；角色1初始88级已自带。",
        2: "职业1(黑伤) 50级习得；角色1初始88级已自带。",
        3: "职业1(黑伤) 50级习得；角色1初始88级已自带。",
        4: "职业1(黑伤) 80级习得；角色1初始88级已自带。",
        6: "职业1(黑伤) 50级习得；角色1初始88级已自带。",
        7: (
            f"三重真实门槛：(1) 职业1(黑伤) 90级习得技能本身（90级基础杀气上限仅 {maxsp_lv90}，无法满足 8000 消耗）；"
            "(2) 触发隐居屋白头客支线（M001E030→M028E004P03→M001E030P03答对身份），于 M020E003P02 交付 66 个物品54（幽冥鬼药）与 4 个物品56（黑石），"
            f"执行指令 317 使角色1 MaxSP +3000（90级上限升至 {maxsp_lv90 + 3000}）；"
            "(3) 战斗中当前杀气(SP) >= 8000 方可施放。"
        ),
        8: "获得物品50（血刃书，M003E002P01#62 神秘客支线奖励）后在菜单使用，触发 CE63 检查未习得后于 #16 通过指令 318 习得。",
        35: "持有物品52（黑伤武学，M004E001P03#10 获得）在菜单使用触发 CE12，消耗 20 个物品55（悲鸣药）于 #61 习得；原版未遗忘基础版“绝杀”(ID 2)。",
        36: "持有物品52（黑伤武学）触发 CE12，消耗 25 个物品55（悲鸣药）于 #94 习得；原版未遗忘基础版“瞬杀”(ID 3)。",
        37: "持有物品52（黑伤武学）触发 CE12，消耗 20 个物品55（悲鸣药）于 #127 习得；原版未遗忘基础版“鬼步”(ID 4)。",
        38: "持有物品52（黑伤武学）触发 CE12，消耗 25 个物品55（悲鸣药）于 #160 习得；原版未遗忘基础版“幻杀”(ID 6)。",
    }

    special_mechanics = {
        1: "scope=7(自身)，power=-500，int_f=50，平时与战斗均可用，按内力加成治疗自身 HP。",
        2: "scope=2(敌全体)，power=200、atk_f=20、int_f=100，命中尝试附加状态22(弱化：攻60%/防50%/技防50%/力50%/灵80%/速80%/命中90%，持续2回合)。",
        3: "scope=1(敌单体)，power=350、atk_f=200、int_f=100，含属性17(变暗)触发战斗背景渐暗(098.rb)，命中后第6步触发 CE4 台词。",
        4: "scope=0(无目标，仍扣800杀气并执行CE5)，CE5 播放动画128并附加状态18(鬼步：回避+100，灵巧与速度倍率200%，持续3回合)。",
        6: "scope=0(无目标，扣800杀气并执行CE6)，CE6 播放动画137并附加状态20(幻杀：回避-50，灵巧80%，持续2回合)。012.rb#84-87 拦截普通攻击并将攻击者自身伤害设为 target.damage*12，第7步扣攻击者HP（技能攻击不触发反击）。",
        7: "scope=0(无目标，扣8000杀气并执行CE44)。CE44#34-41 检测角色1是否持有状态25(血刃)：持有则 V020=随机(150000..2000000)，否则 V020=随机(50000..150000)，仅抽一次并用指令 338 对全体有效敌人直接扣减相同 V020 伤害，不走 skill_effect 防御公式。",
        8: "scope=0(无目标，扣1000杀气并执行CE60)，CE60 播放动画200并附加状态25(血刃：攻击与力量倍率200%，物理与魔法防御倍率20%，持续3回合)。",
        35: "绝杀增强版：SP消耗升至800，威力升至400（基础版200），其余系数与弱化状态22相同。",
        36: "瞬杀增强版：SP消耗升至1200，威力升至550（基础版350），同样触发变暗属性17与 CE4。",
        37: "鬼步增强版：SP消耗升至1000，CE14 附加状态24(鬼步增强：回避+100，灵巧/速度200%，持续回合由3增至5)。",
        38: "幻杀增强版：SP消耗升至1200，CE64 附加状态26(幻杀增强：攻击/力量升至120%，回避-50，灵巧80%，持续回合由2增至4)；012.rb#89-92 对普通攻击反击倍率为 target.damage*15（注：20与26互斥表为空，同在时先判20并将目标伤害设为空串）。",
    }

    for sk in skills[1:]:
        if not is_named(sk):
            continue
        sid = sk["id"]
        ce_id = sk["common_event_id"]
        ce_obj = common_events[ce_id] if ce_id and ce_id < len(common_events) else None

        if sid in (1, 2, 3, 4, 6, 7):
            cat = "actor_base"
        elif sid == 8:
            cat = "actor_secret"
        elif sid in (35, 36, 37, 38):
            cat = "actor_enhanced"
        elif sid <= 42:
            cat = "enemy_or_boss"
        else:
            cat = "rmxp_template"

        elem_names = [elements[eid] for eid in sk["element_set"] if eid < len(elements) and elements[eid]]
        plus_states = [
            {"id": stid, "name": state_map[stid]["name"]} if stid in state_map else {"id": stid, "name": f"未知状态{stid}"}
            for stid in sk["plus_state_set"]
        ]
        minus_states = [
            {"id": stid, "name": state_map[stid]["name"]} if stid in state_map else {"id": stid, "name": f"未知状态{stid}"}
            for stid in sk["minus_state_set"]
        ]

        catalog_skills.append(
            {
                "id": sid,
                "name": sk["name"],
                "description": sk["description"],
                "icon_name": sk["icon_name"],
                "category": cat,
                "sp_cost": sk["sp_cost"],
                "power": sk["power"],
                "hit": sk["hit"],
                "variance": sk["variance"],
                "coefficients": {
                    "atk_f": sk["atk_f"],
                    "pdef_f": sk["pdef_f"],
                    "mdef_f": sk["mdef_f"],
                    "str_f": sk["str_f"],
                    "dex_f": sk["dex_f"],
                    "agi_f": sk["agi_f"],
                    "int_f": sk["int_f"],
                    "eva_f": sk["eva_f"],
                },
                "scope": sk["scope"],
                "scope_label": SCOPE_LABELS.get(sk["scope"], f"未知({sk['scope']})"),
                "occasion": sk["occasion"],
                "occasion_label": OCCASION_LABELS.get(sk["occasion"], f"未知({sk['occasion']})"),
                "element_ids": sk["element_set"],
                "element_names": elem_names,
                "plus_states": plus_states,
                "minus_states": minus_states,
                "common_event_id": ce_id,
                "common_event_name": ce_obj["name"] if ce_obj else None,
                "common_event_effects": summarize_ce_commands(ce_obj) if ce_obj else [],
                "actor1_class_learn_level": class1_learnings.get(sid),
                "script_or_event_learn_refs": skill_script_refs.get(sid, []),
                "unlock_mechanism": special_unlock_notes.get(
                    sid,
                    "敌方/剧情专用技能或未使用的 RMXP 默认模板技能，角色1无法习得。"
                    if cat in ("enemy_or_boss", "rmxp_template")
                    else "",
                ),
                "mechanics_summary": special_mechanics.get(sid, ""),
            }
        )

    return {
        "schema_version": "1.0.0",
        "source": ["Game/Data/Skills.rxdata", "Game/Data/States.rxdata", "Game/Data/CommonEvents.rxdata", "Game/Data/Classes.rxdata", "Game/Data/Actors.rxdata", "work/scripts/012.rb", "work/scripts/087.rb"],
        "counts": {
            "total_slots": len(skills) - 1,
            "named_skills": len(catalog_skills),
            "actor_usable_skills": sum(1 for s in catalog_skills if s["category"].startswith("actor_")),
            "enemy_or_boss_skills": sum(1 for s in catalog_skills if s["category"] == "enemy_or_boss"),
            "rmxp_template_skills": sum(1 for s in catalog_skills if s["category"] == "rmxp_template"),
        },
        "combat_sp_rules": {
            "normal_attack_gains_sp": False,
            "normal_attack_sp_cost": 0,
            "verified_evidence": [
                "work/scripts/087.rb#183-218 (make_basic_action_result 仅调用 attack_effect，无任何 sp 增加逻辑)",
                "work/scripts/012.rb#42-109 (attack_effect 仅结算伤害与武器附加/解除状态，不修改 attacker.sp)",
                "work/scripts/087.rb#343 (@active_battler.sp -= @skill.sp_cost 仅在技能执行时扣除杀气)",
            ],
            "actor1_base_maxsp_lv88": maxsp_lv88,
            "actor1_base_maxsp_lv90": maxsp_lv90,
            "actor1_maxsp_cap_in_engine": 9999,
            "skill_hit_truncation_quirk": "work/scripts/012.rb#130-133 中 atk_f > 0 时执行 hit *= user.hit / 100（Ruby 整数除法，user.hit < 100 时为 0）。",
        },
        "skills": catalog_skills,
        "states_reference": state_map,
    }


def build_items_equip_catalog(
    items: list[Any],
    weapons: list[Any],
    armors: list[Any],
    common_events: list[Any],
    classes: list[Any],
    actors: list[Any],
    enemies: list[Any],
    maps: dict[int, dict[str, Any]],
) -> dict[str, Any]:
    """Build items_equip_catalog.json with all 53 named items, weapons, armors, and Actor 1 bounds."""
    item_event_refs: dict[int, list[str]] = defaultdict(list)

    def scan_cmds(loc: str, cmds: list[dict[str, Any]]) -> None:
        for idx, cmd in enumerate(cmds, 1):
            c, p = cmd["code"], cmd["parameters"]
            if c == 126:
                op = "+" if p[1] == 0 else "-"
                amt = p[3] if p[2] == 0 else f"V{p[3]:03}"
                item_event_refs[p[0]].append(f"{loc}#{idx}: {op}{amt}")
            elif c == 111 and p[0] == 8:
                item_event_refs[p[1]].append(f"{loc}#{idx}: 条件持有检查")
            elif c == 122 and p[3] == 3:
                item_event_refs[p[4]].append(f"{loc}#{idx}: 计数写入V{p[0]:03}")

    for cid, ce in enumerate(common_events):
        if ce:
            scan_cmds(f"C{cid:03}", ce["list"])
    for mid, m in sorted(maps.items()):
        for eid, ev in sorted(m["events"].items()):
            for pid, pg in enumerate(ev["pages"], 1):
                scan_cmds(f"M{mid:03}E{eid:03}P{pid:02}", pg["list"])

    enemy_drops: dict[int, list[str]] = defaultdict(list)
    for en in enemies[1:]:
        if en and en["item_id"]:
            enemy_drops[en["item_id"]].append(
                f"敌人{en['id']}({en['name']}) 掉落率 {en['treasure_prob']}%"
            )

    ce_summaries = {
        2: "CE2(组织行册): 打开 S050 阅读模式，展示“组织”简介、主要人物(卷一)、人员分级、各地分部(五座蛇屋方位)。",
        3: "CE3(不遇敌): 设置禁止遇敌标志(指令136)，关联 debug item。",
        12: "CE12(Blade Art): 打开 S050 阅读“黑伤独门武学”说明，并提供“武技增强”分支，消耗20/25/20/25个悲鸣药习得技能35/36/37/38。",
        40: "CE40(黑石): 战斗演出提示“力道上涨！”。",
        41: "CE41(魔天之御): 战斗演出提示“防御上涨！”。",
        62: "CE62(Combiner): 炼药合成菜单——3个悲鸣药(55)合1个幽冥鬼药(54)；3个幽冥鬼药(54)合1个神药(59)。",
        63: "CE63(bloodybladebook): 检查是否已学技能8(血刃)，未学时可选择习得技能8。",
    }

    catalog_items: list[dict[str, Any]] = []
    for it in items[1:]:
        if not is_named(it):
            continue
        iid = it["id"]
        ce_id = it["common_event_id"]
        ce_obj = common_events[ce_id] if ce_id and ce_id < len(common_events) else None

        # Determine truthful classification tags
        secondary_tags: list[str] = []
        if iid in (50, 52):
            cat_tag = "武学秘籍"
            origin = "rainblood_active"
        elif iid in (34, 35, 37, 38, 39, 40, 41, 42, 43, 44, 45, 49, 51):
            cat_tag = "关键物品"
            origin = "rainblood_active"
        elif iid == 36:
            cat_tag = "关键物品"
            origin = "debug"
        elif iid in (54, 55):
            cat_tag = "消耗品"
            secondary_tags = ["合成材料"]
            origin = "rainblood_active"
        elif iid in (56, 57):
            cat_tag = "消耗品"
            secondary_tags = ["关键物品"]
            origin = "rainblood_active"
        elif iid == 59:
            cat_tag = "消耗品"
            origin = "rainblood_active"
        elif 1 <= iid <= 22:
            cat_tag = "消耗品"
            origin = "rmxp_template_unused"
        else:
            cat_tag = "关键物品"
            origin = "rmxp_template_unused"

        catalog_items.append(
            {
                "id": iid,
                "name": it["name"],
                "description": it["description"],
                "icon_name": it["icon_name"],
                "price": it["price"],
                "occasion": it["occasion"],
                "occasion_label": OCCASION_LABELS.get(it["occasion"], f"未知({it['occasion']})"),
                "consumable": bool(it["consumable"]),
                "scope": it["scope"],
                "scope_label": SCOPE_LABELS.get(it["scope"], f"未知({it['scope']})"),
                "hit": it["hit"],
                "variance": it["variance"],
                "recover": {
                    "hp_rate": it["recover_hp_rate"],
                    "hp_fixed": it["recover_hp"],
                    "sp_rate": it["recover_sp_rate"],
                    "sp_fixed": it["recover_sp"],
                },
                "parameter_boost": {
                    "type": it["parameter_type"],
                    "type_label": PARAM_LABELS.get(it["parameter_type"], "未知"),
                    "points": it["parameter_points"],
                },
                "plus_state_ids": it["plus_state_set"],
                "minus_state_ids": it["minus_state_set"],
                "common_event_id": ce_id,
                "common_event_name": ce_obj["name"] if ce_obj else None,
                "common_event_summary": ce_summaries.get(ce_id),
                "category_tag": cat_tag,
                "secondary_tags": secondary_tags,
                "origin_status": origin,
                "event_refs": item_event_refs.get(iid, []),
                "enemy_drops": enemy_drops.get(iid, []),
            }
        )

    named_weapons: list[dict[str, Any]] = []
    for w in weapons[1:]:
        if not is_named(w):
            continue
        named_weapons.append(
            {
                "id": w["id"],
                "name": w["name"],
                "description": w["description"],
                "icon_name": w["icon_name"],
                "price": w["price"],
                "atk": w["atk"],
                "pdef": w["pdef"],
                "mdef": w["mdef"],
                "str_plus": w["str_plus"],
                "dex_plus": w["dex_plus"],
                "agi_plus": w["agi_plus"],
                "int_plus": w["int_plus"],
                "element_set": w["element_set"],
                "plus_state_set": w["plus_state_set"],
                "minus_state_set": w["minus_state_set"],
            }
        )

    named_armors: list[dict[str, Any]] = []
    for a in armors[1:]:
        if not is_named(a):
            continue
        named_armors.append(
            {
                "id": a["id"],
                "name": a["name"],
                "description": a["description"],
                "icon_name": a["icon_name"],
                "kind": a["kind"],
                "kind_label": ARMOR_KIND_LABELS.get(a["kind"], f"未知({a['kind']})"),
                "price": a["price"],
                "pdef": a["pdef"],
                "mdef": a["mdef"],
                "eva": a["eva"],
                "str_plus": a["str_plus"],
                "dex_plus": a["dex_plus"],
                "agi_plus": a["agi_plus"],
                "int_plus": a["int_plus"],
                "auto_state_id": a["auto_state_id"],
                "guard_element_set": a["guard_element_set"],
                "guard_state_set": a["guard_state_set"],
            }
        )

    a1 = actors[1]
    c1 = classes[1]
    return {
        "schema_version": "1.0.0",
        "source": ["Game/Data/Items.rxdata", "Game/Data/Weapons.rxdata", "Game/Data/Armors.rxdata", "Game/Data/Actors.rxdata", "Game/Data/Classes.rxdata", "Game/Data/Enemies.rxdata", "Game/Data/CommonEvents.rxdata"],
        "counts": {
            "item_total_slots": len(items) - 1,
            "named_items": len(catalog_items),
            "rainblood_active_items": sum(1 for x in catalog_items if x["origin_status"] == "rainblood_active"),
            "weapon_total_slots": len(weapons) - 1,
            "named_weapons": len(named_weapons),
            "armor_total_slots": len(armors) - 1,
            "named_armors": len(named_armors),
        },
        "inventory_rules": {
            "max_stack_per_item": 99,
            "max_gold": 9999999,
            "shops_in_game": 0,
            "hp_sp_formula": "recover = max_stat * rate / 100 + fixed (work/scripts/012.rb#269-270)",
        },
        "items": catalog_items,
        "weapons": named_weapons,
        "armors": named_armors,
        "actor1_equippable": {
            "actor_id": a1["id"],
            "actor_name": a1["name"],
            "class_id": c1["id"],
            "class_name": c1["name"],
            "equippable_weapon_ids": c1["weapon_set"],
            "equippable_armor_ids": c1["armor_set"],
            "initial_equipment": {
                "weapon_id": a1["weapon_id"],
                "armor1_shield_id": a1["armor1_id"],
                "armor2_helmet_id": a1["armor2_id"],
                "armor3_body_id": a1["armor3_id"],
                "armor4_accessory_id": a1["armor4_id"],
            },
            "fixed_slots": {
                "weapon_fix": a1["weapon_fix"],
                "armor1_fix": a1["armor1_fix"],
                "armor2_fix": a1["armor2_fix"],
                "armor3_fix": a1["armor3_fix"],
                "armor4_fix": a1["armor4_fix"],
            },
            "notes": "职业1(黑伤) 仅允许装备武器 33(黑伤) 与防具 1(黑之心，kind=3 饰品)；M006E003P07#39 在交易中出现“拿回了黑之心”台词。",
        },
    }


def classify_map(mid: int, name: str, m: dict[str, Any], info_entry: dict[str, Any]) -> tuple[str, str, str]:
    """Return (category, region_group, classification_reason) for each of the 62 maps."""
    parent_id = info_entry["parent_id"]
    if mid == 63:
        return ("system_test", "系统与测试", "游戏启动菜单/片头入口图(begin)，严禁在玩家世界地图展示")
    if mid in (11, 12, 13, 14, 23, 24, 30) or parent_id == 14:
        return ("system_test", "系统与测试", "编辑器测试图或空白测试占位图(parent=14 test)")
    if mid in (15, 41, 50):
        return ("system_test", "系统与测试", "无事件空地图，仅作 RMXP 编辑器树状目录分组头节点")

    if mid == 4:
        return ("cutscene", "黑幕过场枢纽", "仅含1个8页自动执行黑幕独白/转场/制作人员表事件(back)")
    if mid == 25:
        return ("cutscene", "主线过场与剧情战", "酒馆雨夜剧情战过场(战斗)，全自动执行无自由探索")
    if mid in (60, 62):
        return ("cutscene", "开场过场", "新游戏开场自动运镜过场")
    if mid in (40, 42, 43, 44, 45, 46, 47, 48, 49):
        return ("cutscene", "回忆过场", "儿时与组织昔日回忆自动演出序列")
    if mid in (51, 52, 53, 54, 55, 56, 57, 58, 59):
        return ("cutscene", "终局复述", "终局真相揭晓自动复述演出序列")

    # Remaining 29 maps are playable exploration maps
    if mid in (1, 2, 3):
        region = "庞镇室外"
    elif mid in (5, 6, 7, 8, 9, 10, 16, 17, 18, 19, 20, 21, 22):
        region = "庞镇室内"
    elif mid in (26, 27, 28, 29, 33, 34):
        region = "南郊树林与蛇屋"
    elif mid in (31, 32, 35, 36, 37, 38, 39):
        region = "山道与断魂崖"
    else:
        raise ValueError(f"Unclassified map {mid}")
    return ("playable", region, "可自由移动并交互/触发转移的玩家探索场景")


def build_map_topology(
    map_infos: dict[int, dict[str, Any]],
    maps: dict[int, dict[str, Any]],
    tilesets: list[Any],
) -> dict[str, Any]:
    """Build map_topology.json integrating all 62 maps and 163 transfer records."""
    transfers: list[dict[str, Any]] = []
    outgoing_by_map: dict[int, list[dict[str, Any]]] = defaultdict(list)
    incoming_by_map: dict[int, list[dict[str, Any]]] = defaultdict(list)

    for mid in sorted(maps.keys()):
        m = maps[mid]
        m_name = map_infos[mid]["name"].strip()
        for eid, ev in sorted(m["events"].items()):
            for pid, pg in enumerate(ev["pages"], 1):
                cond = pg["condition"]
                conds: list[str] = []
                if cond["switch1_valid"]:
                    conds.append(f"S{cond['switch1_id']:03}=开")
                if cond["switch2_valid"]:
                    conds.append(f"S{cond['switch2_id']:03}=开")
                if cond["variable_valid"]:
                    conds.append(f"V{cond['variable_id']:03}>={cond['variable_value']}")
                if cond["self_switch_valid"]:
                    conds.append(f"独立{cond['self_switch_ch']}=开")
                cond_str = " 且 ".join(conds) if conds else "无条件"

                for n, cmd in enumerate(pg["list"], 1):
                    if cmd["code"] != 201:
                        continue
                    mode, dest_id, dx, dy, face, trans = cmd["parameters"]
                    assert mode == 0 and dest_id in maps
                    rec = {
                        "source_loc": f"M{mid:03}E{eid:03}P{pid:02}#{n}",
                        "source_map_id": mid,
                        "source_map_name": m_name,
                        "event_id": eid,
                        "event_name": ev["name"],
                        "event_x": ev["x"],
                        "event_y": ev["y"],
                        "page_index": pid,
                        "trigger": pg["trigger"],
                        "in_conditional": (cmd["indent"] > 0),
                        "page_condition": cond_str,
                        "indent": cmd["indent"],
                        "target_map_id": dest_id,
                        "target_map_name": map_infos[dest_id]["name"].strip(),
                        "target_x": dx,
                        "target_y": dy,
                        "direction": DIRECTION_LABELS.get(face, str(face)),
                        "transition": TRANSITION_LABELS.get(trans, str(trans)),
                        "is_same_map": (mid == dest_id),
                    }
                    transfers.append(rec)
                    outgoing_by_map[mid].append(rec)
                    incoming_by_map[dest_id].append(rec)

    map_entries: list[dict[str, Any]] = []
    cat_by_id: dict[int, str] = {}
    region_groups: dict[str, list[int]] = defaultdict(list)

    for mid in sorted(maps.keys()):
        m = maps[mid]
        d = map_infos[mid]
        cat, region, reason = classify_map(mid, d["name"], m, d)
        cat_by_id[mid] = cat
        region_groups[region].append(mid)

    for mid in sorted(maps.keys()):
        m = maps[mid]
        d = map_infos[mid]
        cat, region, reason = classify_map(mid, d["name"], m, d)
        tile = tilesets[m["tileset_id"]]
        trig_counts = Counter()
        page_count = 0
        dlg_count = 0
        battle_count = 0
        for ev in m["events"].values():
            for pg in ev["pages"]:
                page_count += 1
                trig_counts[pg["trigger"]] += 1
                for cmd in pg["list"]:
                    if cmd["code"] == 101:
                        dlg_count += 1
                    elif cmd["code"] == 301:
                        battle_count += 1

        out_list = outgoing_by_map[mid]
        in_list = incoming_by_map[mid]
        adj_playable = sorted(
            {
                r["target_map_id"]
                for r in out_list
                if r["target_map_id"] != mid and cat_by_id[r["target_map_id"]] == "playable"
            }
            | {
                r["source_map_id"]
                for r in in_list
                if r["source_map_id"] != mid and cat_by_id[r["source_map_id"]] == "playable"
            }
        )

        map_entries.append(
            {
                "map_id": mid,
                "name": d["name"].strip(),
                "raw_name": d["name"],
                "category": cat,
                "visible_to_player": (cat == "playable"),
                "region_group": region,
                "classification_reason": reason,
                "editor_parent_id": d["parent_id"],
                "editor_order": d["order"],
                "width": m["width"],
                "height": m["height"],
                "tileset_id": m["tileset_id"],
                "panorama_name": tile["panorama_name"],
                "autoplay_bgm": m["bgm"]["name"] if m["autoplay_bgm"] else "",
                "autoplay_bgs": m["bgs"]["name"] if m["autoplay_bgs"] else "",
                "event_count": len(m["events"]),
                "page_count": page_count,
                "trigger_counts": {
                    "action": trig_counts[0],
                    "player_touch": trig_counts[1],
                    "event_touch": trig_counts[2],
                    "autorun": trig_counts[3],
                    "parallel": trig_counts[4],
                },
                "dialogue_count": dlg_count,
                "fixed_battle_count": battle_count,
                "encounter_troop_ids": m["encounter_list"],
                "encounter_step": m["encounter_step"],
                "outgoing_transfers": out_list,
                "incoming_source_map_ids": sorted({r["source_map_id"] for r in in_list if r["source_map_id"] != mid}),
                "outgoing_target_map_ids": sorted({r["target_map_id"] for r in out_list if r["target_map_id"] != mid}),
                "connected_playable_neighbors": adj_playable,
            }
        )

    directed_pairs = {(t["source_map_id"], t["target_map_id"]) for t in transfers if not t["is_same_map"]}
    return {
        "schema_version": "1.0.0",
        "source": ["Game/Data/MapInfos.rxdata", "Game/Data/Map*.rxdata", "Game/Data/Tilesets.rxdata", "docs/data/02-地图.csv", "docs/data/02-地图转移.csv"],
        "counts": {
            "total_maps": len(map_entries),
            "missing_map_ids": [61],
            "playable": sum(1 for x in map_entries if x["category"] == "playable"),
            "cutscene": sum(1 for x in map_entries if x["category"] == "cutscene"),
            "system_test": sum(1 for x in map_entries if x["category"] == "system_test"),
            "total_transfers": len(transfers),
            "cross_map_transfers": sum(1 for t in transfers if not t["is_same_map"]),
            "same_map_transfers": sum(1 for t in transfers if t["is_same_map"]),
            "unique_directed_cross_map_edges": len(directed_pairs),
        },
        "regions": dict(region_groups),
        "maps": map_entries,
        "transfers": transfers,
    }


def extract_dialogue_snippet(pg: dict[str, Any], start_cmd: int, end_cmd: int) -> list[dict[str, Any]]:
    """Extract verified original dialogue command indices and text lines from an event page."""
    lines: list[dict[str, Any]] = []
    for n in range(start_cmd, min(end_cmd, len(pg["list"])) + 1):
        cmd = pg["list"][n - 1]
        if cmd["code"] in (101, 401):
            lines.append({"cmd_index": n, "code": cmd["code"], "text": cmd["parameters"][0]})
    return lines


def build_story_progression_rules(
    system: dict[str, Any],
    maps: dict[int, dict[str, Any]],
) -> dict[str, Any]:
    """Build spoiler-free story_progression_rules.json anchored in real switches/variables/events."""
    # Parse docs/data/02-状态字典.csv & 02-状态引用.csv for exact state audit
    state_refs: dict[str, list[dict[str, str]]] = defaultdict(list)
    with (DOCS_DATA_DIR / "02-状态引用.csv").open(encoding="utf-8-sig") as f:
        for row in csv.DictReader(f):
            sid = row["状态ID"]
            if sid.startswith(("S", "V")):
                state_refs[sid].append(
                    {
                        "source": row["来源"],
                        "cmd": row["指令序号"],
                        "access": row["访问"],
                        "expr": row["表达式"],
                    }
                )

    switches_index: list[dict[str, Any]] = []
    for i, name in enumerate(system["switches"]):
        if i == 0:
            continue
        sid = f"S{i:03}"
        refs = state_refs.get(sid, [])
        if name or refs:
            switches_index.append(
                {
                    "id": i,
                    "key": sid,
                    "db_name": name,
                    "ref_count": len(refs),
                    "writers": [f"{r['source']}#{r['cmd']}({r['expr']})" for r in refs if "写入" in r["access"]],
                    "readers_sample": [f"{r['source']}#{r['cmd']}({r['access']})" for r in refs if "写入" not in r["access"]][:8],
                }
            )

    variables_index: list[dict[str, Any]] = []
    for i, name in enumerate(system["variables"]):
        if i == 0:
            continue
        vid = f"V{i:03}"
        refs = state_refs.get(vid, [])
        if name or refs:
            variables_index.append(
                {
                    "id": i,
                    "key": vid,
                    "db_name": name,
                    "ref_count": len(refs),
                    "writers": [f"{r['source']}#{r['cmd']}({r['expr']})" for r in refs if "写入" in r["access"] or "读改写" in r["access"]],
                    "readers_sample": [f"{r['source']}#{r['cmd']}({r['access']})" for r in refs if r["access"] in ("页条件", "分支读取", "读取")][:8],
                }
            )

    # Spoiler-free Journal Milestones (江湖手记)
    journal_milestones = [
        {
            "milestone_id": "J01",
            "order": 1,
            "title": "雨夜入庞镇",
            "unlock_condition": {"switches_all_on": [], "default_unlocked_on_map": 1},
            "trigger_source": "M004E001P02#6 -> M001(9,44)",
            "spoiler_free_summary": "在连绵大雨中踏入死寂的庞镇南街，四周行人稀少，镇上似乎正经历一场诡异疫病。",
            "anti_spoiler_rule": "绝不提前提及瘟疫真相、女孩死因或幕后主使。",
        },
        {
            "milestone_id": "J02",
            "order": 2,
            "title": "古怪药女与鬼差伏击",
            "unlock_condition": {"switches_all_on": [4]},
            "trigger_source": "M001E003P01#131(S001开)->#142(S002开); M001E008P01#9(S003开)->S004开",
            "spoiler_free_summary": "遇见声称要为父求药的少女，随即遭遇“组织”鬼差现身拦路。脱离初战后，雨夜的庞镇愈发反常。",
            "anti_spoiler_rule": "仅记录鬼差出现与初遇少女表象，不可剧透后续少女死亡或替身身份。",
        },
        {
            "milestone_id": "J03",
            "order": 3,
            "title": "血战雨街与“药方”线索",
            "unlock_condition": {"switches_all_on": [6]},
            "trigger_source": "M001E009P01#156(S007开)->#183(S005开); M004E001P03#13(S006开)",
            "spoiler_free_summary": "激战后从少女遗留的“给父亲的药”(物品34)与镇东药房异变中察觉端倪，还取得了“组织行册”(物品51)与“黑伤武学”(物品52)。",
            "anti_spoiler_rule": "仅显示已发生的惨剧与去往少女家中送药/调查药房的目标，不提前揭示“黑羚飞萤”与蛇屋阴谋。",
        },
        {
            "milestone_id": "J04",
            "order": 4,
            "title": "药房惊爆与蛇屋之名",
            "unlock_condition": {"switches_all_on": [11, 12]},
            "trigger_source": "M010E003P02#77(S011开); M009E004P01#12(物品35药方)->#36(S012开)",
            "spoiler_free_summary": "在女孩家中经历突发爆炸后，进入药房楼上找到关键“药方”(物品35)，其中一味“黑羚飞萤”将线索指向“组织”设在庞镇以南的“青蛇屋”。",
            "anti_spoiler_rule": "不可剧透景炀轩内等候的故人姓名或雷当身份。",
        },
        {
            "milestone_id": "J05",
            "order": 5,
            "title": "景炀轩重逢故人",
            "unlock_condition": {"switches_all_on": [14, 21, 23]},
            "trigger_source": "M001E006P01#32(S014开); M005E004P04#56(S021开); M005E001P04#32(S023开)",
            "spoiler_free_summary": "赴景炀轩酒馆避雨并追忆昔年决裂往事，随后客栈突生变故，需尽快前往镇南林道。",
            "anti_spoiler_rule": "在 S021 未开启前，不可提前展示“毒心之术六十四天死期”或“小二遇害”内容。",
        },
        {
            "milestone_id": "J06",
            "order": 6,
            "title": "林道伏击与密信拦截",
            "unlock_condition": {"switches_all_on": [25, 29]},
            "trigger_source": "M026E003P01#246(S025开); M028E004P01#707(S029开); M028E019P02#7(物品37密信)",
            "spoiler_free_summary": "突破南郊树林围堵后，在树林南3截获一封与“组织”内部异动有关的“密信”(物品37)及神秘铜筒，多股势力正汇聚青蛇屋。",
            "anti_spoiler_rule": "未取得物品37(密信)前，绝不提前展示“冷荼”“影”或“操偶术”推论。",
        },
        {
            "milestone_id": "J07",
            "order": 7,
            "title": "青蛇屋异变与迷宫机关",
            "unlock_condition": {"switches_all_on": [30, 31]},
            "trigger_source": "M029E003P01#94(S030开); M031E002P02#29(S031开)",
            "spoiler_free_summary": "青蛇屋并非寻常医馆，在“假隐狗”与山道异变显现后，必须重新折返青蛇屋破解机关、深入蛇屋迷宫。",
            "anti_spoiler_rule": "未开启 S032/S033 前不剧透蛇雕像四部件位置与迷宫暗门。",
        },
        {
            "milestone_id": "J08",
            "order": 8,
            "title": "迷宫深处决战",
            "unlock_condition": {"switches_all_on": [32, 33, 35]},
            "trigger_source": "M033E006P01#21(S032开); M033E030P01#11(S033开); M034E002P01#133(S035开)",
            "spoiler_free_summary": "集齐蛇心、蛇信、蛇胆、蛇牙解开巨蛇机关并穿过密门，在迷宫深处击败强敌，雨夜近乎尾声，当速往山顶破庙。",
            "anti_spoiler_rule": "未开启 S035 前不剧透迷宫深处对手及毒心之术后续。",
        },
        {
            "milestone_id": "J09",
            "order": 9,
            "title": "破庙夜色与昔年追凶",
            "unlock_condition": {"switches_all_on": [36, 40]},
            "trigger_source": "M036E003P01#39(S036开); M036E003P02#55(S040开)",
            "spoiler_free_summary": "于山顶破庙暂歇，毒伤发作中回溯童年拜师、冥主之间与叛离组织的过往，动身前往长山道与断魂崖作最后了断。",
            "anti_spoiler_rule": "未触发 S040 前不提前展示断魂崖终局对峙。",
        },
        {
            "milestone_id": "J10",
            "order": 10,
            "title": "断魂崖终局与真相",
            "unlock_condition": {"switches_all_on": [43, 46, 47, 59]},
            "trigger_source": "M039E004P02#21(S043开)->#228(S045开); P03#18(S046开); P05#42(S047开); P06#64(S059开)",
            "spoiler_free_summary": "登上断魂崖揭开“七巧星”与“七巧玲珑”、庞镇屠镇与多方算计的全部内幕，雨势终歇。",
            "anti_spoiler_rule": "仅当对应 S043/S046/S047/S059 写入后分步解锁真相细节。",
        },
    ]

    # Characters Biography (人物志) with strict progressive tiers
    characters_progression = [
        {
            "character_id": "char_soul",
            "name": "魂",
            "first_appearance": {"map_id": 4, "event": "M004E001P02", "always_known": True},
            "tiers": [
                {
                    "tier": 1,
                    "unlock_condition": {"always": True},
                    "spoiler_free_bio": "黑衣剑客，武器为血色兵刃“黑伤”。只身来到大雨滂沱的庞镇，似有未竟之约或必杀之人。",
                },
                {
                    "tier": 2,
                    "unlock_condition": {"switches_any_on": [14, 19]},
                    "spoiler_free_bio": "曾是“组织”最顶尖的杀手之一，叛离组织后遭“毒心之术”所制，余生不过六十四日。",
                },
                {
                    "tier": 3,
                    "unlock_condition": {"switches_any_on": [63]},
                    "spoiler_free_bio": "暗魔天堡遗秘“血刃”的契合者，其佩剑“黑伤”与自创剑法竟与二十余年前覆灭的暗魔天堡颇有渊源。",
                },
            ],
        },
        {
            "character_id": "char_girl",
            "name": "小女孩（玉儿）",
            "first_appearance": {"map_id": 1, "event": "M001E003P01"},
            "tiers": [
                {
                    "tier": 1,
                    "unlock_condition": {"switches_any_on": [1, 4]},
                    "spoiler_free_bio": "庞镇街头的幼女，自称正奔走为重病的父亲取药。",
                },
                {
                    "tier": 2,
                    "unlock_condition": {"switches_any_on": [7]},
                    "spoiler_free_bio": "在雨夜混乱中惨遭鬼差杀害，临终仍紧攥着“给父亲的药”。",
                },
                {
                    "tier": 3,
                    "unlock_condition": {"switches_any_on": [11, 29]},
                    "spoiler_free_bio": "原名玉儿；其尸身其后竟现身他处，疑遭“影”中精擅操偶术者利用作为替身。",
                },
            ],
        },
        {
            "character_id": "char_zuoshang",
            "name": "左殇",
            "first_appearance": {"map_id": 5, "event": "M005E004P01 / M025E002P01"},
            "tiers": [
                {
                    "tier": 1,
                    "unlock_condition": {"switches_any_on": [14, 15]},
                    "spoiler_free_bio": "在景炀轩幻象/回忆中出现的紫衣故人，与魂相识于微末，如今已成“组织”新任冥主。",
                },
                {
                    "tier": 2,
                    "unlock_condition": {"switches_any_on": [29], "items_any": [37]},
                    "spoiler_free_bio": "虽重伤在身仍暗中布局庞镇，亲笔密信命雷当监视并除掉异心属下“冷荼”。",
                },
                {
                    "tier": 3,
                    "unlock_condition": {"switches_any_on": [36, 47], "vars_min": {"V011": 1}},
                    "spoiler_free_bio": "与魂一同成长、拜入“组织”义父门下；对玄鱼、对“组织”与对魂之间有着难以化解的宿命纠葛。",
                },
            ],
        },
        {
            "character_id": "char_leidan",
            "name": "雷当",
            "first_appearance": {"map_id": 26, "event": "M026E003P01"},
            "tiers": [
                {
                    "tier": 1,
                    "unlock_condition": {"switches_any_on": [25]},
                    "spoiler_free_bio": "庞镇南郊现身的“组织”人物，奉命前来处置或接应，与魂有一战。",
                },
                {
                    "tier": 2,
                    "unlock_condition": {"switches_any_on": [35]},
                    "spoiler_free_bio": "在蛇屋迷宫深处再次挡路，实则奉左殇密令监视冷荼，亦对昔日同门留有复杂情义。",
                },
            ],
        },
        {
            "character_id": "char_yingmei",
            "name": "影魅 / 隐狗",
            "first_appearance": {"map_id": 28, "event": "M028E004P01"},
            "tiers": [
                {
                    "tier": 1,
                    "unlock_condition": {"switches_any_on": [26, 29]},
                    "spoiler_free_bio": "树林南3出现的蒙面刺客，截杀传递密信的鬼差，属神秘势力“影”。",
                },
                {
                    "tier": 2,
                    "unlock_condition": {"switches_any_on": [30, 31]},
                    "spoiler_free_bio": "青蛇屋中出现的“隐狗”实为影魅伪装，用以诱导魂误入迷宫深处。",
                },
            ],
        },
        {
            "character_id": "char_lengtu",
            "name": "冷荼",
            "first_appearance": {"map_id": 28, "event": "M028E019P02 (名号初见) / M039E004 (真身)"},
            "tiers": [
                {
                    "tier": 1,
                    "unlock_condition": {"switches_any_on": [29], "items_any": [37]},
                    "spoiler_free_bio": "密信中提及的“组织”新晋人使，被左殇怀疑怀有二心并暗中与“影”勾结。",
                },
                {
                    "tier": 2,
                    "unlock_condition": {"switches_any_on": [43, 46]},
                    "spoiler_free_bio": "精擅操偶术的“影”中核心人物，利用女孩替身与假蛇屋局中局图谋吞并“组织”，最终在断魂崖现出真身。",
                },
            ],
        },
        {
            "character_id": "char_xuanyu",
            "name": "玄鱼",
            "first_appearance": {"map_id": 5, "event": "M005E004P03 (提及) / M046E003 (回忆)"},
            "tiers": [
                {
                    "tier": 1,
                    "unlock_condition": {"switches_any_on": [19]},
                    "spoiler_free_bio": "左殇口中提及、令魂难以忘怀的女子，也是二人昔日关系破裂的关键之一。",
                },
                {
                    "tier": 2,
                    "unlock_condition": {"vars_min": {"V011": 8}},
                    "spoiler_free_bio": "曾隶属“组织”，双眸神秘；在回忆中曾与魂、左殇及义父有过深刻牵绊。",
                },
            ],
        },
        {
            "character_id": "char_baitouke",
            "name": "白头客（隐居高人）",
            "first_appearance": {"map_id": 1, "event": "M001E030P01"},
            "tiers": [
                {
                    "tier": 1,
                    "unlock_condition": {"switches_any_on": [48]},
                    "spoiler_free_bio": "庞镇南屋门上留有“乱世浮生，壮志空余，眼蒙齿落，白头无踪”字条的神秘隐士。",
                },
                {
                    "tier": 2,
                    "unlock_condition": {"switches_any_on": [44, 62]},
                    "spoiler_free_bio": "昔年纵横江湖的结义豪杰之一，因爱人/四弟遭组织冥使“暗禅”所害而心灰意冷。若集齐66颗幽冥鬼药与4块黑石相助，会耗尽元气替魂打通“灭杀”所需杀气上限。",
                },
            ],
        },
        {
            "character_id": "char_shenmike",
            "name": "神秘客（魔杀令旧主）",
            "first_appearance": {"map_id": 6, "event": "M006E003P02 (提及) / M003E002P01 (现身)"},
            "tiers": [
                {
                    "tier": 1,
                    "unlock_condition": {"switches_any_on": [57]},
                    "spoiler_free_bio": "托古董店老板高价寄售“魔杀令”的神秘人物，似在刻意引出“组织”中人。",
                },
                {
                    "tier": 2,
                    "unlock_condition": {"switches_any_on": [63]},
                    "spoiler_free_bio": "与覆灭的“暗魔天堡”渊源极深的高手，看出魂的武功与兵器暗合天堡一脉，赠予秘籍“血刃书”作为验证。",
                },
            ],
        },
    ]

    # Key Clues Index (关键线索与原始对白编号)
    m001_e30_p1 = maps[1]["events"][30]["pages"][0]
    m009_e04_p1 = maps[9]["events"][4]["pages"][0]
    m028_e19_p2 = maps[28]["events"][19]["pages"][1]
    m006_e03_p2 = maps[6]["events"][3]["pages"][1]
    m003_e02_p1 = maps[3]["events"][2]["pages"][0]
    m020_e03_p2 = maps[20]["events"][3]["pages"][1]
    m033_e10_p2 = maps[33]["events"][10]["pages"][1]

    clues_index = [
        {
            "clue_id": "CLUE_01_HERBAL_MED",
            "title": "给父亲的药",
            "item_id": 34,
            "unlock_condition": {"switches_any_on": [7], "items_any": [34]},
            "source_event": "M001E010P03#4",
            "dialogue_refs": extract_dialogue_snippet(maps[1]["events"][10]["pages"][2], 1, 10),
            "spoiler_free_note": "女孩临终前仍紧握的药包，需送往庞镇角女孩家中。",
        },
        {
            "clue_id": "CLUE_02_PRESCRIPTION",
            "title": "药方与“黑羚飞萤”",
            "item_id": 35,
            "unlock_condition": {"switches_any_on": [12], "items_any": [35]},
            "source_event": "M009E004P01#12-#36",
            "dialogue_refs": extract_dialogue_snippet(m009_e04_p1, 4, 34),
            "spoiler_free_note": "药房楼上发现的瘟疫药方含“黑羚飞萤”，证实此药出自“组织”手笔，指引前往“青蛇屋”。",
        },
        {
            "clue_id": "CLUE_03_BAITOU_NOTE",
            "title": "隐居屋门上字条",
            "item_id": None,
            "unlock_condition": {"switches_any_on": [48, 49, 44]},
            "source_event": "M001E030P01#4-#12",
            "dialogue_refs": extract_dialogue_snippet(m001_e30_p1, 4, 10),
            "spoiler_free_note": "庞镇南屋门字条：“乱世浮生，壮志空余，眼蒙齿落，白头无踪。”随后可在树林南3获得“白头客”身份线索(S049)。",
        },
        {
            "clue_id": "CLUE_04_SECRET_LETTER",
            "title": "左殇密信与小铜筒",
            "item_id": 37,
            "unlock_condition": {"switches_any_on": [29], "items_any": [37]},
            "source_event": "M028E019P02#4-#56",
            "dialogue_refs": extract_dialogue_snippet(m028_e19_p2, 4, 56),
            "spoiler_free_note": "从被截杀的鬼差处取得左殇给雷当的密信：“冷荼有变，将遣他人接替，见机立除之。”并附有一枚小铜筒。",
        },
        {
            "clue_id": "CLUE_05_SNAKE_STATUE",
            "title": "巨蛇雕像四部件（心/信/胆/牙）",
            "item_id": 38,
            "unlock_condition": {"maps_visited_any": [33], "items_any": [38, 39, 40, 41], "vars_min": {"V004": 1}},
            "source_event": "M033E010P02#1-#70",
            "dialogue_refs": extract_dialogue_snippet(m033_e10_p2, 1, 70),
            "spoiler_free_note": "蛇屋迷宫深处机关需依次安放蛇心(38)、蛇胆(40)、蛇牙(41)、蛇信(39)使 V004 达到 4 方可开启通路(S032)。",
        },
        {
            "clue_id": "CLUE_06_MOSHA_TOKEN",
            "title": "古董店“魔杀令”",
            "item_id": 45,
            "unlock_condition": {"switches_any_on": [25, 57, 58], "items_any": [45]},
            "source_event": "M006E003P02#12-#40 / M006E003P07#21",
            "dialogue_refs": extract_dialogue_snippet(m006_e03_p2, 12, 38),
            "spoiler_free_note": "绝迹二十余年的暗魔天堡铁牌重现庞镇古董屋，需二十万两银票买下以探明寄售者来历。",
        },
        {
            "clue_id": "CLUE_07_BLOODY_BLADE",
            "title": "暗魔天堡与“血刃书”",
            "item_id": 50,
            "unlock_condition": {"switches_any_on": [63], "items_any": [50]},
            "source_event": "M003E002P01#3-#97",
            "dialogue_refs": extract_dialogue_snippet(m003_e02_p1, 3, 76),
            "spoiler_free_note": "神秘客证实以高价悬卖魔杀令意在引出“组织”之人，并授以“血刃书”验证魂之剑法根源。",
        },
        {
            "clue_id": "CLUE_08_MIESHA_RITUAL",
            "title": "白头客续功与“灭杀”",
            "item_id": None,
            "unlock_condition": {"switches_any_on": [62]},
            "source_event": "M020E003P02#8-#66",
            "dialogue_refs": extract_dialogue_snippet(m020_e03_p2, 8, 62),
            "spoiler_free_note": "集齐66颗幽冥鬼药与4块黑石交予白头客，其将毕生元气注入魂体内使最大杀气提升3000，托付日后若遇暗禅替四弟报仇。",
        },
    ]

    return {
        "schema_version": "1.0.0",
        "source": [
            "docs/data/02-状态字典.csv",
            "docs/data/02-状态引用.csv",
            "docs/data/02-公共事件.csv",
            "Game/Data/System.rxdata",
            "Game/Data/Map*.rxdata",
        ],
        "anti_spoiler_policy": {
            "principle": "一切手记、人物志分级、线索条目必须严格判定当前存档的开关(Game_Switches)、变量(Game_Variables)、背包(Game_Party)与当前地图，严禁在读旧档或前期进度时展示未来阶段的描述或真相。",
            "never_expose_system_test_maps": [11, 12, 13, 14, 15, 23, 24, 30, 41, 50, 63],
        },
        "journal_milestones": journal_milestones,
        "characters_progression": characters_progression,
        "clues_index": clues_index,
        "switch_variable_index": {
            "switches": switches_index,
            "variables": variables_index,
        },
    }


def main() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)

    system = read_rxdata("System")
    actors = read_rxdata("Actors")
    classes = read_rxdata("Classes")
    skills = read_rxdata("Skills")
    states = read_rxdata("States")
    items = read_rxdata("Items")
    weapons = read_rxdata("Weapons")
    armors = read_rxdata("Armors")
    enemies = read_rxdata("Enemies")
    common_events = read_rxdata("CommonEvents")
    tilesets = read_rxdata("Tilesets")
    map_infos = read_rxdata("MapInfos")
    maps = {
        int(p.stem[3:]): MarshalReader(p).load()
        for p in sorted(DATA_DIR.glob("Map[0-9][0-9][0-9].rxdata"))
    }
    if set(map_infos.keys()) != set(maps.keys()):
        raise ValueError("MapInfos keys do not match MapXXX.rxdata files")

    skills_catalog = build_skills_catalog(
        skills, states, common_events, classes, actors, system, maps
    )
    items_equip_catalog = build_items_equip_catalog(
        items, weapons, armors, common_events, classes, actors, enemies, maps
    )
    map_topology = build_map_topology(map_infos, maps, tilesets)
    story_rules = build_story_progression_rules(system, maps)

    outputs = {
        "skills_catalog.json": skills_catalog,
        "items_equip_catalog.json": items_equip_catalog,
        "map_topology.json": map_topology,
        "story_progression_rules.json": story_rules,
    }

    for fname, payload in outputs.items():
        dest = OUT_DIR / fname
        dest.write_text(json.dumps(payload, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
        print(f"Wrote {dest.relative_to(ROOT)} ({dest.stat().st_size} bytes)")


if __name__ == "__main__":
    main()
