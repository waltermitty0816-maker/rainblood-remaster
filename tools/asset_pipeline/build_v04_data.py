"""Compile map_topology.json and story_progression_rules.json into src/data/v04_data.rb.

v0.4.3 single source of truth:
- FB-04: Filters autorun/parallel (trigger >= 3) cutscene transfers out of :exits and
  recomputes :neighbors strictly from interactive exits; preserves event_id and page-level gates.
- CR-04: Splits S029 vs Item 37 (密信) strictly with items_all so no letter/冷荼/操偶 leaks occur.
- CR-05: Adds per-tier progressive name/title/portrait overrides for all characters, separates
  影魅 and 隐狗, corrects 白头客 & 雷当 lore, and prevents premature 玉儿 / 血刃 / 残老 / 耗尽元气 leaks.
"""
import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
MAP_JSON = ROOT / "assets" / "original-index" / "map_topology.json"
STORY_JSON = ROOT / "assets" / "original-index" / "story_progression_rules.json"
OUT_RB = ROOT / "src" / "data" / "v04_data.rb"

# Hand-tuned topological coordinates on 640x480 Jianghu canvas
NODE_POS = {
    1:  (220, 180),  # 庞镇南
    2:  (380, 180),  # 庞镇东
    3:  (520, 175),  # 庞镇角
    5:  (118, 185),  # 景炀轩
    6:  (292, 124),  # 古董屋
    7:  (365, 108),  # 天湘楼
    8:  (446, 122),  # 药房
    9:  (514, 84),   # 药房楼上
    10: (586, 134),  # 女孩家中
    16: (56,  144),  # 景炀轩楼上
    17: (365, 56),   # 天湘楼楼上
    18: (446, 232),  # 大酒楼
    19: (522, 232),  # 大酒楼楼上
    20: (205, 96),   # 隐居屋
    21: (126, 96),   # 废屋
    22: (146, 240),  # 商店
    26: (220, 262),  # 树林南1
    27: (220, 322),  # 树林南2
    28: (156, 376),  # 树林南3
    29: (76,  390),  # 青蛇屋
    33: (106, 444),  # 蛇屋迷宫
    34: (198, 444),  # 迷宫深处
    31: (322, 322),  # 山道1
    35: (398, 286),  # 庙
    36: (408, 348),  # 庙夜色
    32: (338, 392),  # 山道1夜色
    38: (426, 418),  # 转角
    37: (510, 418),  # 长山道
    39: (584, 372),  # 断魂崖
}

# Page-internal code==111 gated transfers verified against raw MapXXX.rxdata
EXIT_GATES = {
    (28, 1): ":m028_e001",
    (28, 2): ":m028_e002",
    (1, 30): ":m001_e030",
}

JOURNAL_OBJECTIVES = {
    "J01": "沿庞镇南街探访镇民与商铺，留意雨夜中的异常动静。",
    "J02": "留意少女去向与镇东街坊，防范“组织”鬼差再度现身。",
    "J03": "将少女遗留之药送往庞镇角女孩家中，并查探镇东药房。",
    "J04": "凭药房所得“药方”线索，打探景炀轩酒馆与庞镇以南去路。",
    "J05": "离开庞镇南下进入南郊树林，追查“青蛇屋”所在。",
    "J06": "循林道深入青蛇屋方向，留意密信所指异变。",
    "J07": "探查蛇屋迷宫中的残缺雕像线索，寻找通往深处的机关。",
    "J08": "脱离迷宫后转向山道与古庙，继续追查真相。",
    "J09": "趁夜色沿山道前行，直赴断魂崖了结此行恩怨。",
    "J10": "死镇迷局已至终章，一切悬丝尽头皆在眼前。",
}

CLUE_HINTS = {
    "CLUE_01_HERBAL_MED":    "去庞镇东行至庞镇角，探访少女所提之家宅。",
    "CLUE_02_PRESCRIPTION":  "留意药方中奇异药材之名，或许指向镇南某处隐秘据点。",
    "CLUE_03_BAITOU_NOTE":   "字条主人似暂离隐居屋，待行旅推进后不妨再返庞镇南探访。",
    "CLUE_04_SECRET_LETTER": "信中提及“冷荼”与接替之人，南郊青蛇屋恐已暗藏杀机。",
    "CLUE_05_SNAKE_STATUE":  "迷宫各处似散落雕像缺件，悉心搜寻齐备后再察看石像。",
    "CLUE_06_MOSHA_TOKEN":   "此令曾震动武林，携带于身游历庞镇各角或可引出旧主。",
    "CLUE_07_BLOODY_BLADE":  "可于行囊中查验《血刃书》以参悟其中残篇。",
    "CLUE_08_MIESHA_RITUAL": "隐居高人所授法门关乎至强杀招，可于武学卷轴中审视杀气所需。",
}

# Authoritative v0.4.3 character progression (verified against original RMXP Map/CE dialogues)
CHARACTERS_V043 = [
    {
        "id": "char_soul", "name": "魂", "title": "黑伤孤剑",
        "portrait": "Graphics/HD/portraits/1_4x.png", "first_map": 4,
        "always_known": True, "rel_x": 192, "rel_y": 160,
        "tiers": [
            {"tier": 1, "always": True, "bio": "黑衣剑客，武器为血色兵刃“黑伤”。只身来到大雨滂沱的庞镇，似有未竟之约或必杀之人。"},
            {"tier": 2, "switches_any": [21], "bio": "曾是“组织”最顶尖的杀手之一，叛离组织后遭“毒心之术”所制，余生不过六十四日。"},
            {"tier": 3, "switches_any": [63], "bio": "暗魔天堡遗秘“血刃”的契合者，其佩剑“黑伤”与自创剑法竟与二十余年前覆灭的暗魔天堡颇有渊源。"},
        ],
    },
    {
        "id": "char_girl", "name": "小女孩", "title": "雨夜药女",
        "portrait": "Graphics/Heads/2.png", "first_map": 1,
        "always_known": False, "rel_x": 88, "rel_y": 106,
        "tiers": [
            {"tier": 1, "switches_any": [1, 4], "name": "小女孩", "bio": "庞镇街头的幼女，自称正奔走为重病的父亲取药。"},
            {"tier": 2, "switches_any": [7], "name": "小女孩", "bio": "在雨夜混乱中惨遭鬼差杀害，临终仍紧攥着“给父亲的药”。"},
            {"tier": 3, "switches_any": [9, 11], "name": "小女孩（玉儿）", "bio": "原名玉儿，与老父相依为命；送药入宅后屋中骤生异变与剧爆，令人疑云重重。"},
            {"tier": 4, "items_all": [37], "name": "小女孩（玉儿）", "bio": "结合密信推测，死而复生现身镇上的女孩竟疑遭“影”中精擅操偶术者控制其尸身作为替身。"},
        ],
    },
    {
        "id": "char_zuoshang", "name": "左殇", "title": "昔年故交",
        "portrait": "Graphics/Characters/shang.png", "first_map": 5,
        "always_known": False, "rel_x": 316, "rel_y": 118,
        "tiers": [
            {"tier": 1, "switches_any": [15, 17, 19, 21], "bio": "在景炀轩回忆中出现的紫衣故人，与魂相识于微末，如今已成“组织”新任冥主。"},
            {"tier": 2, "items_all": [37], "bio": "虽重伤在身仍暗中布局庞镇，亲笔密信命雷当监视并除掉异心属下“冷荼”。"},
            {"tier": 3, "switches_any": [36, 47], "bio": "与魂一同成长、拜入“组织”义父门下；对玄鱼、对“组织”与对魂之间有着难以化解的宿命纠葛。"},
        ],
    },
    {
        "id": "char_leidan", "name": "雷当", "title": "独臂虎",
        "portrait": "Graphics/Heads/4.png", "first_map": 5,
        "always_known": False, "rel_x": 112, "rel_y": 246,
        "tiers": [
            {"tier": 1, "switches_any": [15, 18, 21], "bio": "景炀轩中现身的“组织”人使，昔日曾在“黑伤”魂手下行事，仍以兄长之礼相敬。"},
            {"tier": 2, "switches_any": [35], "bio": "在蛇屋迷宫深处再次挡路，实则奉左殇密令监视冷荼，亦对昔日同门留有复杂情义。"},
        ],
    },
    {
        "id": "char_yingmei", "name": "影魅", "title": "幽影杀手",
        "portrait": "Graphics/Heads/8.png", "first_map": 28,
        "always_known": False, "rel_x": 54, "rel_y": 186,
        "tiers": [
            {"tier": 1, "switches_any": [26, 29], "bio": "树林南3出现的蒙面刺客，截杀传递密信的鬼差，属神秘势力“影”。"},
            {"tier": 2, "switches_any": [34], "bio": "受“冷荼”驱使在南郊林道设伏尾随的影部死士，行事阴诡狠辣。"},
        ],
    },
    {
        "id": "char_yingou", "name": "隐狗", "title": "蛇屋怪客",
        "portrait": "Graphics/Heads/9.png", "first_map": 29,
        "always_known": False, "rel_x": 344, "rel_y": 286,
        "tiers": [
            {"tier": 1, "switches_any": [30], "title": "蛇屋怪客", "bio": "青蛇屋中神情古怪、行踪莫测的旧识，声称来此取药治“心病”，随后匆匆离去。"},
            {"tier": 2, "switches_any": [31], "title": "青蛇屋主", "bio": "山道密信揭明真正坐镇青蛇屋之人便是“隐狗”；此前现身引魂追逐者乃其替身。"},
            {"tier": 3, "switches_any": [35], "title": "青蛇屋主", "bio": "于蛇屋迷宫深处遭冷荼所杀，死状凄惨，令雷当亦暗生怒意。"},
        ],
    },
    {
        "id": "char_lengtu", "name": "冷荼", "title": "组织人使",
        "portrait": None, "first_map": 28,
        "always_known": False, "rel_x": 336, "rel_y": 46,
        "tiers": [
            {"tier": 1, "items_all": [37], "title": "组织人使", "portrait": None, "bio": "密信中提及的“组织”新晋人使，被左殇怀疑怀有二心并暗中与“影”勾结。"},
            {"tier": 2, "switches_any": [43, 46], "title": "悬丝傀儡师", "portrait": "Graphics/Heads/10.png", "bio": "精擅操偶术的“影”中核心人物，利用女孩替身与假蛇屋局中局图谋吞并“组织”，最终在断魂崖现出真身。"},
        ],
    },
    {
        "id": "char_xuanyu", "name": "玄鱼", "title": "旧梦佳人",
        "portrait": "Graphics/Characters/xuanyu.png", "first_map": 5,
        "always_known": False, "rel_x": 292, "rel_y": 232,
        "tiers": [
            {"tier": 1, "switches_any": [19], "bio": "左殇口中提及、令魂难以忘怀的女子，也是二人昔日关系破裂的关键之一。"},
            {"tier": 2, "switches_any": [36, 40], "bio": "曾隶属“组织”，双眸神秘；在回忆中曾与魂、左殇及义父有过深刻牵绊。"},
        ],
    },
    {
        "id": "char_baitouke", "name": "隐居高人", "title": "门扉留诗",
        "portrait": None, "first_map": 1,
        "always_known": False, "rel_x": 166, "rel_y": 48,
        "tiers": [
            {"tier": 1, "switches_any": [48], "name": "隐居高人", "title": "门扉留诗", "portrait": None, "bio": "庞镇南屋门上留有“乱世浮生，壮志空余，眼蒙齿落，白头无踪”字条的神秘隐士。"},
            {"tier": 2, "switches_any": [29, 49], "name": "白头客", "title": "隐居高人", "portrait": None, "bio": "江湖名号“白头客”，昔年与余震、王胜及四弟结义北山，后因儿女情伤退隐；其四弟惨死于“组织”冥使暗禅之手。"},
            {"tier": 3, "switches_any": [44], "name": "白头客", "title": "盲眼残老", "portrait": "Graphics/Heads/12.png", "bio": "双眼已盲且四肢尽废，二十年前因遭心爱之人欺骗而心灰意冷；感念魂之境遇，告知需集齐66颗幽冥鬼药与4块黑石方能施用秘法助其恢复杀气。"},
            {"tier": 4, "switches_any": [62], "name": "白头客", "title": "盲眼残老", "portrait": "Graphics/Heads/12.png", "bio": "收下幽冥鬼药与黑石后将毕生元气注入魂体内，助其打通“灭杀”所需杀气上限，临终托付若遇暗禅替四弟报仇。"},
        ],
    },
    {
        "id": "char_shenmike", "name": "神秘客人", "title": "魔杀令寄售者",
        "portrait": None, "first_map": 6,
        "always_known": False, "rel_x": 214, "rel_y": 276,
        "tiers": [
            {"tier": 1, "switches_any": [57], "name": "神秘客人", "title": "魔杀令寄售者", "portrait": None, "bio": "托古董店老板以二十万两高价寄售“魔杀令”的神秘人，似在刻意引出“组织”中人。"},
            {"tier": 2, "switches_any": [63], "name": "神秘客", "title": "血刃异客", "portrait": "Graphics/Heads/14.png", "bio": "与覆灭的“暗魔天堡”渊源极深的高手，看出魂的武功与兵器暗合天堡一脉，赠予秘籍“血刃书”作为验证。"},
        ],
    },
]

RELATIONSHIPS_V043 = [
    {
        "id": "rel_soul_girl", "a": "char_soul", "b": "char_girl", "kind": "fate",
        "label": "雨夜萍逢", "switches": [1],
        "desc": "魂入庞镇之初偶遇为父求药的孤女，却因鬼差突袭卷入一连串死镇异变。",
        "up_switches": [11], "up_label": "死镇谜影",
        "up_desc": "送药至女孩家中突遭剧爆，女孩身世与这场诡异瘟疫的纠葛愈发扑朔迷离。",
    },
    {
        "id": "rel_soul_zuoshang", "a": "char_soul", "b": "char_zuoshang", "kind": "rival",
        "label": "昔年挚友 · 反目", "switches": [], "switches_any": [15, 21],
        "desc": "景炀轩回忆中重现旧识。二人曾同出“组织”并肩而行，如今立场决裂、剑拔弩张。",
        "up_switches": [], "up_items": [37], "up_label": "幕后谋局",
        "up_desc": "林道截获的密信署名为左殇，庞镇死局背后隐约浮现其冷酷布局。",
    },
    {
        "id": "rel_soul_xuanyu", "a": "char_soul", "b": "char_xuanyu", "kind": "bond",
        "label": "尘封旧念", "switches": [21],
        "desc": "魂与左殇昔年决裂之关键故人，亦是魂孤身赴死镇的心结所在。",
    },
    {
        "id": "rel_zuoshang_xuanyu", "a": "char_zuoshang", "b": "char_xuanyu", "kind": "bond",
        "label": "旧日纠葛", "switches": [21],
        "desc": "三人旧事的核心纽带，往昔恩怨至今未曾真正了断。",
    },
    {
        "id": "rel_soul_leidan", "a": "char_soul", "b": "char_leidan", "kind": "bond",
        "label": "昔日旧部", "switches": [21],
        "desc": "曾在“黑伤”魂麾下听令的组织悍将，于景炀轩重逢时仍心存敬意。",
        "up_switches": [35], "up_label": "迷宫死战",
        "up_desc": "奉命驻守迷宫深处阻截魂的去路，旧日情分终究敌不过各自立场。",
    },
    {
        "id": "rel_lengtu_yingmei", "a": "char_lengtu", "b": "char_yingmei", "kind": "ally",
        "label": "影部主从", "switches": [], "items_all": [37],
        "desc": "林道截杀鬼差夺信的蒙面影魅，乃冷荼在“影”中的贴身死士。",
    },
    {
        "id": "rel_zuoshang_lengtu", "a": "char_zuoshang", "b": "char_lengtu", "kind": "secret",
        "label": "密信疑云", "switches": [], "items_all": [37],
        "desc": "密信中提及“冷荼有变，见机立除之”，暗示二人间存在深层猜忌与杀机。",
        "up_switches": [43], "up_label": "悬丝反噬",
        "up_desc": "断魂崖上傀儡红丝现世，冷荼与左殇之间的算计终于彻底摊牌。",
    },
    {
        "id": "rel_soul_yingou", "a": "char_soul", "b": "char_yingou", "kind": "secret",
        "label": "蛇屋疑云", "switches": [31],
        "desc": "青蛇屋真正之主，借替身与药局遮人耳目，亦在暗中牵动着死镇脉络。",
    },
    {
        "id": "rel_soul_baitouke", "a": "char_soul", "b": "char_baitouke", "kind": "mentor",
        "label": "隐居奇遇", "switches": [44],
        "desc": "隐居于庞镇僻处的盲眼残老，身怀惊世过往，愿以秘法助魂恢复杀气。",
        "up_switches": [62], "up_label": "续功授极",
        "up_desc": "白头客耗尽元气相助，令魂窥得“黑伤”至强绝学的真意。",
    },
    {
        "id": "rel_soul_shenmike", "a": "char_soul", "b": "char_shenmike", "kind": "rival",
        "label": "魔杀旧怨", "switches": [63],
        "desc": "因“魔杀令”现身庞镇角的暗魔天堡遗客，赠予血刃秘籍以验魂之武学渊源。",
    },
]


def rb_str(s: str) -> str:
    return json.dumps(s, ensure_ascii=False)


def main():
    mt = json.loads(MAP_JSON.read_text(encoding="utf-8"))
    sr = json.loads(STORY_JSON.read_text(encoding="utf-8"))

    playable = [m for m in mt["maps"] if m["category"] == "playable"]
    playable_ids = {m["map_id"] for m in playable}

    # Precompute interactive playable exits (exclude trigger >= 3 autorun/parallel cutscenes!)
    exits_by_map = {}
    neighbors_by_map = {mid: set() for mid in playable_ids}
    for m in playable:
        mid = m["map_id"]
        exits = []
        seen_exit = set()
        for tr in m.get("outgoing_transfers", []):
            tmid = tr["target_map_id"]
            if tmid not in playable_ids or tmid == mid:
                continue
            if tr.get("trigger", 1) >= 3:
                continue
            eid = tr["event_id"]
            key = (eid, tmid)
            if key in seen_exit:
                continue
            seen_exit.add(key)
            exits.append((tr["event_x"], tr["event_y"], tmid, tr["target_map_name"], eid))
            neighbors_by_map[mid].add(tmid)
            neighbors_by_map[tmid].add(mid)
        exits_by_map[mid] = exits

    lines = [
        "# frozen_string_literal: true",
        "# AUTO-GENERATED by tools/asset_pipeline/build_v04_data.py (v0.4.3)",
        "# Single source of truth for Explorable Map, Journal, Characters, Relationships, and Clues.",
        "",
        "module RB",
        "  module V04Data",
        f"    PLAYABLE_IDS = {sorted(playable_ids)!r}.freeze",
        "",
        "    PLAYABLE_MAPS = {",
    ]

    for m in sorted(playable, key=lambda x: x["map_id"]):
        mid = m["map_id"]
        nx, ny = NODE_POS.get(mid, (320, 240))
        exits_parts = []
        for ex, ey, tmid, tn, eid in exits_by_map[mid]:
            gate = EXIT_GATES.get((mid, eid))
            gate_str = f", gate: {gate}" if gate else ""
            exits_parts.append(f"{{ x: {ex}, y: {ey}, to: {tmid}, name: {rb_str(tn)}, event_id: {eid}{gate_str} }}")
        exits_rb = "[" + ", ".join(exits_parts) + "]"
        neigh = sorted(neighbors_by_map[mid])
        disp_name = m["name"]
        if mid == 9:
            disp_name = "药房楼上"
        elif mid == 19:
            disp_name = "大酒楼楼上"
        lines.append(
            f"      {mid} => {{ id: {mid}, name: {rb_str(disp_name)}, region: {rb_str(m['region_group'])}, "
            f"w: {m['width']}, h: {m['height']}, x: {nx}, y: {ny}, "
            f"neighbors: {neigh!r}, exits: {exits_rb} }}.freeze,"
        )
    lines.append("    }.freeze")
    lines.append("")

    # Journal milestones
    lines.append("    JOURNAL = [")
    for j in sr["journal_milestones"]:
        mid = j["milestone_id"]
        cond = j.get("unlock_condition", {})
        sw_all = list(cond.get("switches_all_on", []))
        items_all = [37] if mid == "J06" else []
        def_map = cond.get("default_unlocked_on_map")
        obj_txt = JOURNAL_OBJECTIVES.get(mid, "继续在庞镇及周边查探线索。")
        summary_clean = re.sub(r"[（(](?:物品|S|V)\d+[）)]", "", j["spoiler_free_summary"])
        inv_part = ""
        if mid == "J03":
            summary_clean = "雨街脱险后察觉镇东药房异变，并在途中取得了“组织行册”与“黑伤武学”。"
            obj_txt = "留意少女遗留之物与镇东药房动静。"
            inv_part = ", invalidate_switches: [11]"
        lines.append(
            f"      {{ id: {rb_str(mid)}, order: {j['order']}, title: {rb_str(j['title'])}, "
            f"switches_all: {sw_all!r}, items_all: {items_all!r}, default_map: {def_map if def_map else 'nil'}, "
            f"summary: {rb_str(summary_clean)}, objective: {rb_str(obj_txt)}{inv_part} }}.freeze,"
        )
    lines.append("    ].freeze")
    lines.append("")

    # Characters progression (v0.4.3 authoritative)
    lines.append("    CHARACTERS = [")
    for c in CHARACTERS_V043:
        tiers_rb = []
        for t in c["tiers"]:
            parts = [
                f"tier: {t['tier']}",
                f"always: {'true' if t.get('always') else 'false'}",
                f"switches_any: {t.get('switches_any', [])!r}",
                f"switches_all: {t.get('switches_all', [])!r}",
                f"maps_any: {t.get('maps_any', [])!r}",
                f"items_any: {t.get('items_any', [])!r}",
                f"items_all: {t.get('items_all', [])!r}",
            ]
            if "name" in t:
                parts.append(f"name: {rb_str(t['name'])}")
            if "title" in t:
                parts.append(f"title: {rb_str(t['title'])}")
            if "portrait" in t:
                pv = rb_str(t["portrait"]) if t["portrait"] is not None else "nil"
                parts.append(f"portrait: {pv}")
            parts.append(f"bio: {rb_str(t['bio'])}")
            tiers_rb.append("{ " + ", ".join(parts) + " }.freeze")
        p_val = rb_str(c["portrait"]) if c["portrait"] is not None else "nil"
        lines.append(
            f"      {{ id: {rb_str(c['id'])}, name: {rb_str(c['name'])}, title: {rb_str(c['title'])}, "
            f"portrait: {p_val}, first_map: {c['first_map']}, always_known: {'true' if c['always_known'] else 'false'}, "
            f"rel_x: {c['rel_x']}, rel_y: {c['rel_y']}, tiers: [{', '.join(tiers_rb)}].freeze }}.freeze,"
        )
    lines.append("    ].freeze")
    lines.append("")

    # Relationships (v0.4.3 authoritative)
    lines.append("    RELATIONSHIPS = [")
    for r in RELATIONSHIPS_V043:
        up_sw = r.get("up_switches", [])
        up_it = r.get("up_items", [])
        up_lbl = rb_str(r["up_label"]) if "up_label" in r else "nil"
        up_desc = rb_str(r["up_desc"]) if "up_desc" in r else "nil"
        sw_any = r.get("switches_any", [])
        it_all = r.get("items_all", [])
        lines.append(
            f"      {{ id: {rb_str(r['id'])}, a: {rb_str(r['a'])}, b: {rb_str(r['b'])}, "
            f"kind: :{r['kind']}, label: {rb_str(r['label'])}, "
            f"switches: {r['switches']!r}, switches_any: {sw_any!r}, items_all: {it_all!r}, "
            f"desc: {rb_str(r['desc'])}, up_switches: {up_sw!r}, up_items: {up_it!r}, "
            f"up_label: {up_lbl}, up_desc: {up_desc} }}.freeze,"
        )
    lines.append("    ].freeze")
    lines.append("")

    # Clues index
    lines.append("    CLUES = [")
    for cl in sr["clues_index"]:
        cid = cl["clue_id"]
        uc = cl.get("unlock_condition", {})
        sw_any = list(uc.get("switches_any_on", []))
        sw_all = list(uc.get("switches_all_on", []))
        items_any = list(uc.get("items_any", []))
        items_all = []
        maps_any = list(uc.get("maps_visited_any", []))
        vars_min = uc.get("vars_min", {})
        vars_rb = "{" + ", ".join(f"{int(k[1:])} => {int(v)}" for k, v in vars_min.items() if k.startswith("V")) + "}"
        note = cl["spoiler_free_note"]
        if cid == "CLUE_04_SECRET_LETTER":
            # CR-04: Must NOT unlock at S029 before obtaining Item 37!
            sw_any = []
            sw_all = [29]
            items_any = []
            items_all = [37]
        elif cid == "CLUE_03_BAITOU_NOTE":
            note = "庞镇南屋门字条：“乱世浮生，壮志空余，眼蒙齿落，白头无踪。”似为一位隐居高人所留。"
        elif cid == "CLUE_06_MOSHA_TOKEN":
            # Restore v0.4.2 fix: S025 (锯者力者) is unrelated to 魔杀令!
            sw_any = [57, 58]
        quotes = []
        for ref in cl.get("dialogue_refs", []):
            txt = ref.get("text", "").strip()
            if txt and txt not in quotes:
                quotes.append(txt)
            if len(quotes) >= 6:
                break
        quotes_rb = "[" + ", ".join(rb_str(q) for q in quotes) + "].freeze"
        item_id = cl.get("item_id")
        kind = ":item" if item_id else ":event"
        hint = CLUE_HINTS.get(cid, "结合江湖手记与人物志中的线索继续探访。")
        note = re.sub(r"[（(](?:物品|S|V)\d+[）)]", "", note)
        note = re.sub(r"使\s*V\d+\s*达到\s*4\s*", "齐备四件后", note)
        note = re.sub(r"\(\d+\)", "", note)
        lines.append(
            f"      {{ id: {rb_str(cid)}, title: {rb_str(cl['title'])}, kind: {kind}, "
            f"item_id: {item_id if item_id else 'nil'}, source: {rb_str(cl.get('source_event', ''))}, "
            f"switches_any: {sw_any!r}, switches_all: {sw_all!r}, items_any: {items_any!r}, items_all: {items_all!r}, "
            f"maps_any: {maps_any!r}, vars_min: {vars_rb}, "
            f"note: {rb_str(note)}, hint: {rb_str(hint)}, quotes: {quotes_rb} }}.freeze,"
        )
    lines.append("    ].freeze")
    lines.append("  end")
    lines.append("end")

    OUT_RB.parent.mkdir(parents=True, exist_ok=True)
    OUT_RB.write_text("\n".join(lines) + "\n", encoding="utf-8")
    print(f"Generated {OUT_RB} ({len(lines)} lines, {len(playable)} maps, {len(sr['journal_milestones'])} journal, {len(CHARACTERS_V043)} chars, {len(RELATIONSHIPS_V043)} rels, {len(sr['clues_index'])} clues)")


if __name__ == "__main__":
    main()
