"""Compile map_topology.json and story_progression_rules.json into src/data/v04_data.rb."""
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
MAP_JSON = ROOT / "assets" / "original-index" / "map_topology.json"
STORY_JSON = ROOT / "assets" / "original-index" / "story_progression_rules.json"
OUT_RB = ROOT / "src" / "data" / "v04_data.rb"

# Hand-tuned topological coordinates on 640x480 Jianghu canvas (zero node overlap, true geographic flow)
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

CHAR_PORTRAITS = {
    "char_soul":     "Graphics/HD/portraits/1_4x.png",
    "char_girl":     "Graphics/Heads/2.png",
    "char_zuoshang": "Graphics/Heads/4.png",
    "char_leidan":   "Graphics/Pictures/thunder0.jpg",
    "char_yingmei":  "Graphics/Heads/8.png",
    "char_lengtu":   "Graphics/Heads/10.png",
    "char_xuanyu":   "Graphics/Characters/xuanyu.png",
    "char_baitouke": "Graphics/Heads/12.png",
    "char_shenmike": "Graphics/Heads/14.png",
}

CHAR_TITLES = {
    "char_soul":     "黑伤孤剑",
    "char_girl":     "雨夜药女",
    "char_zuoshang": "昔年故交",
    "char_leidan":   "雷霆煞神",
    "char_yingmei":  "幽影杀手",
    "char_lengtu":   "悬丝秘使",
    "char_xuanyu":   "旧梦佳人",
    "char_baitouke": "盲眼残老",
    "char_shenmike": "血刃异客",
}

# Non-spoiler relationship graph edges: each edge unlocks strictly when both endpoint characters
# reach min_tier and any required switches are ON.
RELATIONSHIPS = [
    {
        "id": "rel_soul_girl",
        "a": "char_soul", "b": "char_girl",
        "kind": "fate", "label": "雨夜萍逢",
        "unlock_switches": [1],
        "desc": "魂入庞镇之初偶遇为父求药的孤女，却因鬼差突袭卷入一连串死镇异变。",
        "upgraded_switches": [11],
        "upgraded_label": "死镇谜影",
        "upgraded_desc": "送药至女孩家中突遭剧爆，女孩身世与这场诡异瘟疫的纠葛愈发扑朔迷离。"
    },
    {
        "id": "rel_soul_zuoshang",
        "a": "char_soul", "b": "char_zuoshang",
        "kind": "rival", "label": "昔年挚友 · 反目",
        "unlock_switches": [14],
        "desc": "景炀轩重逢旧识。二人曾同出“组织”并肩而行，如今立场决裂、剑拔弩张。",
        "upgraded_switches": [29],
        "upgraded_label": "幕后谋局",
        "upgraded_desc": "林道截获的密信署名为左殇，庞镇死局背后隐约浮现其冷酷布局。"
    },
    {
        "id": "rel_soul_xuanyu",
        "a": "char_soul", "b": "char_xuanyu",
        "kind": "bond", "label": "尘封旧念",
        "unlock_switches": [21],
        "desc": "魂与左殇昔年决裂之关键故人，亦是魂孤身赴死镇的心结所在。"
    },
    {
        "id": "rel_zuoshang_xuanyu",
        "a": "char_zuoshang", "b": "char_xuanyu",
        "kind": "bond", "label": "旧日纠葛",
        "unlock_switches": [21],
        "desc": "三人旧事的核心纽带，往昔恩怨至今未曾真正了断。"
    },
    {
        "id": "rel_soul_leidan",
        "a": "char_soul", "b": "char_leidan",
        "kind": "hostile", "label": "林道死敌",
        "unlock_switches": [25],
        "desc": "奉命拦截于南郊林道的“组织”悍将，以刚猛拳劲与奇诡机关压迫魂的前路。"
    },
    {
        "id": "rel_leidan_yingmei",
        "a": "char_leidan", "b": "char_yingmei",
        "kind": "ally", "label": "同党协防",
        "unlock_switches": [29],
        "desc": "同属林道伏击阵线，一刚一诡，合围闯入南郊的叛离剑客。"
    },
    {
        "id": "rel_zuoshang_lengtu",
        "a": "char_zuoshang", "b": "char_lengtu",
        "kind": "secret", "label": "密信疑云",
        "unlock_switches": [29],
        "desc": "密信中提及“冷荼有变，见机立除之”，暗示二人间存在深层猜忌与杀机。",
        "upgraded_switches": [43],
        "upgraded_label": "悬丝反噬",
        "upgraded_desc": "断魂崖上傀儡红丝现世，冷荼与左殇之间的算计终于彻底摊牌。"
    },
    {
        "id": "rel_soul_baitouke",
        "a": "char_soul", "b": "char_baitouke",
        "kind": "mentor", "label": "隐居奇遇",
        "unlock_switches": [44],
        "desc": "隐居于庞镇僻处的盲眼残老，身怀惊世过往，与魂的黑伤武学颇有渊源。",
        "upgraded_switches": [62],
        "upgraded_label": "续功授极",
        "upgraded_desc": "白头客以残躯相助，令魂窥得“黑伤”至强绝学的真意。"
    },
    {
        "id": "rel_soul_shenmike",
        "a": "char_soul", "b": "char_shenmike",
        "kind": "rival", "label": "魔杀旧怨",
        "unlock_switches": [57],
        "desc": "因“魔杀令”现身庞镇的诡异血刃剑客，武功路数竟隐隐与魂相映成趣。"
    },
]

# Relationship graph coordinates (canvas 384x320)
REL_POS = {
    "char_soul":     (192, 160),
    "char_zuoshang": (316, 118),
    "char_xuanyu":   (292, 232),
    "char_girl":     (88,  106),
    "char_leidan":   (112, 246),
    "char_yingmei":  (54,  186),
    "char_lengtu":   (336, 46),
    "char_baitouke": (166, 48),
    "char_shenmike": (214, 276),
}

# Light non-spoiler investigation directions per milestone (never solves puzzles directly)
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
    "CLUE_01_HERBAL_MED":   "去庞镇东行至庞镇角，探访少女所提之家宅。",
    "CLUE_02_PRESCRIPTION": "留意药方中奇异药材之名，或许指向镇南某处隐秘据点。",
    "CLUE_03_BAITOU_NOTE":  "字条主人似暂离隐居屋，待行旅推进后不妨再返庞镇南探访。",
    "CLUE_04_SECRET_LETTER":"信中提及“冷荼”与接替之人，南郊青蛇屋恐已暗藏杀机。",
    "CLUE_05_SNAKE_STATUE": "迷宫各处似散落雕像缺件，悉心搜寻齐备后再察看石像。",
    "CLUE_06_MOSHA_TOKEN":  "此令曾震动武林，携带于身游历庞镇各角或可引出旧主。",
    "CLUE_07_BLOODY_BLADE": "可于行囊中查验《血刃书》以参悟其中残篇。",
    "CLUE_08_MIESHA_RITUAL":"隐居高人所授法门关乎至强杀招，可于武学卷轴中审视杀气所需。",
}


def rb_str(s: str) -> str:
    return json.dumps(s, ensure_ascii=False)


def main():
    mt = json.loads(MAP_JSON.read_text(encoding="utf-8"))
    sr = json.loads(STORY_JSON.read_text(encoding="utf-8"))

    playable = [m for m in mt["maps"] if m["category"] == "playable"]
    playable_ids = {m["map_id"] for m in playable}

    lines = [
        "# frozen_string_literal: true",
        "# AUTO-GENERATED by tools/asset_pipeline/build_v04_data.py from assets/original-index/*.json",
        "# Single source of truth for v0.4 Explorable Map, Journal, Characters, Relationships, and Clues.",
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
        # Unique outgoing playable exits with tile positions
        exits = []
        seen_exit = set()
        for tr in m.get("outgoing_transfers", []):
            tmid = tr["target_map_id"]
            if tmid not in playable_ids or tmid == mid:
                continue
            key = (tr["event_id"], tmid)
            if key in seen_exit:
                continue
            seen_exit.add(key)
            exits.append((tr["event_x"], tr["event_y"], tmid, tr["target_map_name"]))
        exits_rb = "[" + ", ".join(
            f"{{ x: {ex}, y: {ey}, to: {tmid}, name: {rb_str(tn)} }}"
            for ex, ey, tmid, tn in exits
        ) + "]"
        neigh = sorted([n for n in m.get("connected_playable_neighbors", []) if n in playable_ids])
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
    import re
    lines.append("    JOURNAL = [")
    for j in sr["journal_milestones"]:
        mid = j["milestone_id"]
        cond = j.get("unlock_condition", {})
        sw_all = cond.get("switches_all_on", [])
        def_map = cond.get("default_unlocked_on_map")
        obj_txt = JOURNAL_OBJECTIVES.get(mid, "继续在庞镇及周边查探线索。")
        summary_clean = re.sub(r"[（(](?:物品|S|V)\d+[）)]", "", j["spoiler_free_summary"])
        lines.append(
            f"      {{ id: {rb_str(mid)}, order: {j['order']}, title: {rb_str(j['title'])}, "
            f"switches_all: {sw_all!r}, default_map: {def_map if def_map else 'nil'}, "
            f"summary: {rb_str(summary_clean)}, objective: {rb_str(obj_txt)} }}.freeze,"
        )
    lines.append("    ].freeze")
    lines.append("")

    # Characters progression
    lines.append("    CHARACTERS = [")
    for c in sr["characters_progression"]:
        cid = c["character_id"]
        fa = c.get("first_appearance", {})
        fa_map = fa.get("map_id") or 1
        always = "true" if fa.get("always_known") else "false"
        rx, ry = REL_POS.get(cid, (192, 160))
        tiers_rb = []
        for t in c["tiers"]:
            uc = t.get("unlock_condition", {})
            t_always = "true" if uc.get("always") else "false"
            sw_any = list(uc.get("switches_any_on", []))
            sw_all = list(uc.get("switches_all_on", []))
            maps_any = list(uc.get("maps_visited_any", []))
            items_any = list(uc.get("items_any", []))
            # 玄鱼第2阶回忆门控（破庙夜色开关36/40），防止空条件误判
            if cid == "char_xuanyu" and t["tier"] == 2 and not (sw_any or sw_all or maps_any or items_any):
                sw_any = [36, 40]
            tiers_rb.append(
                f"{{ tier: {t['tier']}, always: {t_always}, switches_any: {sw_any!r}, "
                f"switches_all: {sw_all!r}, maps_any: {maps_any!r}, items_any: {items_any!r}, "
                f"bio: {rb_str(t['spoiler_free_bio'])} }}.freeze"
            )
        portrait = CHAR_PORTRAITS.get(cid, "")
        title = CHAR_TITLES.get(cid, "江湖中人")
        lines.append(
            f"      {{ id: {rb_str(cid)}, name: {rb_str(c['name'])}, title: {rb_str(title)}, "
            f"portrait: {rb_str(portrait)}, first_map: {fa_map}, always_known: {always}, "
            f"rel_x: {rx}, rel_y: {ry}, tiers: [{', '.join(tiers_rb)}].freeze }}.freeze,"
        )
    lines.append("    ].freeze")
    lines.append("")

    # Relationships
    lines.append("    RELATIONSHIPS = [")
    for r in RELATIONSHIPS:
        up_sw = r.get("upgraded_switches", [])
        up_lbl = rb_str(r["upgraded_label"]) if "upgraded_label" in r else "nil"
        up_desc = rb_str(r["upgraded_desc"]) if "upgraded_desc" in r else "nil"
        lines.append(
            f"      {{ id: {rb_str(r['id'])}, a: {rb_str(r['a'])}, b: {rb_str(r['b'])}, "
            f"kind: :{r['kind']}, label: {rb_str(r['label'])}, "
            f"switches: {r['unlock_switches']!r}, desc: {rb_str(r['desc'])}, "
            f"up_switches: {up_sw!r}, up_label: {up_lbl}, up_desc: {up_desc} }}.freeze,"
        )
    lines.append("    ].freeze")
    lines.append("")

    # Clues index
    lines.append("    CLUES = [")
    for cl in sr["clues_index"]:
        cid = cl["clue_id"]
        uc = cl.get("unlock_condition", {})
        sw_any = uc.get("switches_any_on", [])
        sw_all = uc.get("switches_all_on", [])
        items_any = uc.get("items_any", [])
        maps_any = uc.get("maps_visited_any", [])
        vars_min = uc.get("vars_min", {})
        vars_rb = "{" + ", ".join(f"{int(k[1:])} => {int(v)}" for k, v in vars_min.items() if k.startswith("V")) + "}"
        # Extract up to 6 concise authentic dialogue lines as source quotes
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
        note = cl["spoiler_free_note"]
        # 清洗玩家可见文本中的内部开关/变量编号（绝不向玩家暴露 S049/V004/物品34 等开发词条）
        import re
        note = re.sub(r"[（(](?:物品|S|V)\d+[）)]", "", note)
        note = re.sub(r"使\s*V\d+\s*达到\s*4\s*", "齐备四件后", note)
        note = re.sub(r"\(\d+\)", "", note)
        lines.append(
            f"      {{ id: {rb_str(cid)}, title: {rb_str(cl['title'])}, kind: {kind}, "
            f"item_id: {item_id if item_id else 'nil'}, source: {rb_str(cl.get('source_event', ''))}, "
            f"switches_any: {sw_any!r}, switches_all: {sw_all!r}, items_any: {items_any!r}, "
            f"maps_any: {maps_any!r}, vars_min: {vars_rb}, "
            f"note: {rb_str(note)}, hint: {rb_str(hint)}, quotes: {quotes_rb} }}.freeze,"
        )
    lines.append("    ].freeze")
    lines.append("  end")
    lines.append("end")

    OUT_RB.parent.mkdir(parents=True, exist_ok=True)
    OUT_RB.write_text("\n".join(lines) + "\n", encoding="utf-8")
    print(f"Generated {OUT_RB} ({len(lines)} lines, {len(playable)} maps, {len(sr['journal_milestones'])} journal, {len(sr['characters_progression'])} chars, {len(sr['clues_index'])} clues)")


if __name__ == "__main__":
    main()
