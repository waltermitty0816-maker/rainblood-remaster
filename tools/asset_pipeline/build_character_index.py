#!/usr/bin/env python3
"""Build full character asset index across Heads, Characters, Battlers, and Pictures.

Read-only with respect to Game/. Combines image geometry, mod-4 grid analysis,
alpha-channel pixel statistics, docs/data/05-资源引用.csv, and script contracts
from work/scripts/026.rb, 027.rb, 059.rb, 092.rb.
"""
from __future__ import annotations

import csv
import datetime as dt
import hashlib
import json
import sys
from collections import Counter, defaultdict
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
GAME_GRAPHICS = ROOT / "Game" / "Graphics"
REF_CSV = ROOT / "docs" / "data" / "05-资源引用.csv"
OUT_JSON = ROOT / "assets" / "original-index" / "character_asset_index.json"

sys.path.insert(0, str(ROOT / "tools" / "events"))
from index_events import load_data, read  # noqa: E402

CATEGORIES = ("Heads", "Characters", "Battlers", "Pictures")

# Character attribution table verified by direct visual inspection & event dialogue
HEAD_MAP = {
    "1": ("魂", "正常/冷静（主立绘头像）"),
    "1-2": ("魂", "怒容/咬牙喝问"),
    "1-3": ("魂", "微哂/冷笑"),
    "1-4": ("魂", "阴沉/刘海阴影遮眼"),
    "2": ("瓷儿", "正常/神秘少女（替身木偶伪装原型）"),
    "2-2": ("瓷儿", "惊愕/追问"),
    "2-3": ("瓷儿", "回忆/述说庞镇往事"),
    "2-4": ("瓷儿", "关切/端药劝饮"),
    "3": ("鬼差", "丙级鬼差通用头像（木纹面具+缝嘴+耳符）"),
    "4": ("左殇", "正常/冷静（黑短发+金纹面饰）"),
    "4-2": ("左殇", "质问/悲悯"),
    "4-3": ("左殇", "斥责/断魂崖质问冷荼"),
    "4-4": ("左殇", "冷厉/动手决战"),
    "5": ("小厮/店小二/酒客", "景炀轩伙计/制作人员鸣谢复用"),
    "5_2": ("玉儿爹（瓷儿之父）", "中毒惊骇（女孩家中剧情）"),
    "6": ("锯者", "木纹面孔+眼/下颌双木栓+露齿笑"),
    "7": ("力者", "无头断颈+三条黑色感叹血痕"),
    "8": ("影魅", "斗笠状多肋圆帽+缠布蒙眼+紫舌"),
    "9": ("隐狗", "金发蓬松+胡茬+斗笠刺客（青蛇屋）"),
    "10": ("冷荼（真身）", "兜帽/胸襟单眼徽记（无面容）"),
    "11": ("鬼差小队长/官兵", "头盔八字胡（树林南3对话）"),
    "11-2": ("鬼差小队长/官兵", "警戒/述说庞镇瘟疫"),
    "11-3": ("鬼差小队长/官兵", "重伤濒死（树林南3）"),
    "12": ("白头客（水冰淼）", "光头盲眼老者+托腮手（隐居屋）"),
    "14": ("神秘客", "黑长发+血泪红瞳+高黑领（庞镇角）"),
}

CHARACTER_SHEET_ROLES = {
    "soul4": ("魂", "主角默认行走图（黑袍+绿灰前襟腰带+背剑+白马尾）"),
    "soul42": ("魂", "主角回忆/后期变体行走图（深灰袍，用于M043-M048追凶/回忆篇）"),
    "soul5": ("魂", "主角单膝跪地/重伤姿态（16格全同静态帧）"),
    "soulbattle": ("魂", "主角剧情演出战斗动作图（挥剑红弧/横持血刃/跪地吐血）"),
    "soulbattle2": ("魂", "主角战斗动作图变体（索引P色模式，简化前襟，静态未引用）"),
    "soulbattle3": ("魂", "主角回忆/追凶篇剧情战斗动作图（灰袍配红刃，用于M048）"),
    "soulwalking": ("魂", "主角战斗前/特殊对峙行走图（73x62宽格，右偏对齐，用于M002/M025/M049）"),
    "shang": ("左殇", "左殇初期测试/备用行走图（紫袍长银发持剑，静态未引用）"),
    "shang2": ("左殇", "左殇正式行走图（紫袍白边+长银发+紫剑，用于M043-M048/M058）"),
    "shangbattler": ("左殇", "左殇剧情战斗动作图（黄剑光斩击/冲刺/跪地流血）"),
    "xuanyu": ("玄鱼", "玄鱼行走图及被裂杀死亡帧（蓝黄道袍黑长发蓝结）"),
    "realtu": ("冷荼（真身）", "冷荼真身行走图（紫灰高冠+单眼兜帽+灰紫长袍）"),
    "tu2": ("瓷儿/冷荼（替身）", "瓷儿外观16帧行走图（齐刘海+淡黄和服/蓝领带）"),
    "tukilled": ("瓷儿/冷荼（替身）", "替身被斩断/倒地死亡帧（对应M001/M010）"),
    "boss": ("首领（冥主）/忠叔", "冥主之间剧情图：绿袍白须蒙面冥主、蓝袍忠叔、黑影及血染变体"),
    "enewalk": ("神秘客", "神秘客单帧侧立行走图（黑斗篷红饰带红瞳）"),
    "findthekids": ("少年魂 & 少年左殇", "儿时悬崖并坐背影大片（1440x800；少年魂扎短马尾穿褐衣，少年左殇披长白发穿紫衣）"),
    "talk": ("魂 & 左殇", "双人对谈桌椅剧情演出版图（M045）"),
    "tielock": ("冷荼 & 魂", "冷荼红线悬丝傀儡术缚魂剧情图（4帧红丝渐染）"),
    "ghostservants": ("丙级鬼差", "丙级鬼差行走与攻击（背“丙”字木偶体+机械镰臂）"),
    "ghostservantsleader": ("丙级鬼差队长", "鬼差队长大尺寸行走图（紫黑衣+机械镰臂，350x346）"),
    "ghostservantsleaderdie": ("丙级鬼差队长", "鬼差队长战败/断臂倒地帧（350x346）"),
    "ghostservantcut1": ("丙级鬼差", "鬼差被斩裂特效切片1（768x768）"),
    "ghostservantcut2": ("丙级鬼差", "鬼差被斩裂特效切片2（768x768）"),
    "sawer": ("锯者", "锯者行走及无头喷血死亡图（背“乙”字，木偶体+大锯）"),
    "strengtherwalk": ("力者", "力者行走及腰斩倒地图（背“乙”字，无头巨汉肌肉木纹）"),
    "shadewalk": ("影魅", "影魅行走、瞬移残影及断首死亡图（圆顶肋骨帽+黑绷带+黄褐裤）"),
    "thunderock": ("雷当", "雷当常规行走图（灰袍+肌肉甲+双腕甲+长灰发）"),
    "thunderock2": ("雷当", "雷当景炀轩负伤/变体行走图"),
    "thunderock3": ("雷当", "雷当迷宫深处剧情动作图"),
    "thunderock4": ("雷当", "雷当断魂崖剧情动作图"),
    "old": ("玉儿爹（瓷儿之父）", "中毒倒地吐血帧（头戴布带，对应5_2）"),
    "old2": ("白头客（水冰淼）", "坐椅断四肢盲眼老者（隐居屋）"),
    "drunk": ("店小二/酒客", "头戴布带酒馆伙计及喷血死亡帧（景炀轩）"),
    "hiddendog": ("隐狗", "戴斗笠穿“隱”字破氅的刺客及被裂杀帧"),
    "goldenbrothers": ("金氏兄弟（双剑大汉）", "黄/红双巨剑灰袍兄弟及中剑倒地帧（树林南3）"),
    "skymtbrothers": ("天山双侠（璇英/璇月）", "天山派灰黑袍红里双人被斩倒地尸体图（M044）"),
    "corpses": ("镇民尸体", "庞镇各处倒地尸体组合图"),
    "npc": ("庞镇路人", "青灰剪影通用路人16姿态"),
    "itemx": ("机关/道具", "大型机关与场景交互物（800x700）"),
    "maptrans": ("地图传送点", "水墨风地图出入口光点（48x60）"),
    "leaf": ("环境特效", "落叶（84x80）"),
    "rain": ("环境特效", "雨滴（100x100）"),
}

BATTLER_ROLES = {
    "soulbattler": ("魂", "主角战斗图4帧横向（持红刃“黑伤”，600x200）"),
    "soul": ("魂", "主角单帧战斗静帧（150x200，与soulbattler第1帧同源，静态未引用）"),
    "魂_head": ("魂", "战斗状态栏头像（顶部13px黑边，059.rb:38动态拼接“魂_Head.png”）"),
    "enebattler": ("神秘客", "神秘客战斗图4帧（黑红斗篷+悬浮红刃魔剑）"),
    "enebattlertest": ("神秘客", "神秘客战斗测试单帧JPG（静态未引用）"),
    "tubattler": ("冷荼（真身）", "冷荼战斗图4帧（高冠单眼+双指红色长傀儡丝，928x506）"),
    "tubattler2": ("冷荼（断线）", "冷荼断线战斗图4帧（悬丝断裂卷曲，928x200）"),
    "tuavatarbattler": ("冷荼（替身）", "替身瓷儿战斗图4帧（悬丝牵引，840x400）"),
    "faketu": ("冷荼（替身/假身）", "假冷荼战斗图（Enemies[19]，840x400）"),
    "fakepuppet": ("尸操偶", "假尸操偶战斗图（Enemies[15]/[16]，800x452）"),
    "corppuppet1": ("尸操偶（左）", "冷荼合体尸操偶左半（影魅+傀儡聚合红丝，800x452）"),
    "corppuppet2": ("尸操偶（右）", "冷荼合体尸操偶右半（800x452）"),
    "thunerockbattler": ("雷当", "雷当战斗图4帧（灰袍重腕甲，920x280）"),
    "shadebattler": ("影魅", "影魅战斗图4帧（肋骨圆帽+双刀，920x153）"),
    "shadebattler2": ("影魅（隐身）", "影魅隐身态战斗图4帧（920x153）"),
    "sawerbattler2": ("锯者", "锯者战斗图4帧（扛巨锯木偶，1040x189）"),
    "strengtherbattler": ("力者", "力者战斗图4帧（无头木纹巨汉，1072x334）"),
    "strengtherbattler2": ("力者（苏醒）", "力者苏醒态战斗图4帧（1072x334）"),
    "ghostservantbattler1": ("丙级鬼差", "丙级鬼差1阶战斗图4帧（892x220）"),
    "ghostservantbattler2": ("强力丙级鬼差", "丙级鬼差2阶战斗图4帧（892x220）"),
    "ghostservantbattler3": ("丙级鬼差队长", "鬼差队长战斗图4帧（1096x270）"),
    "guichairef": ("系统测试战斗图", "System.battler_name默认引用（81x80）"),
    "test": ("开发测试图", "测试小图（26x58，静态未引用）"),
    "test2": ("开发测试图", "测试小图（35x66，静态未引用）"),
}


def compute_alpha_stats(img: Image.Image) -> dict:
    has_alpha_band = "A" in img.getbands()
    has_transparency_info = "transparency" in img.info
    rgba = img.convert("RGBA")
    alpha = np.array(rgba.getchannel("A"), dtype=np.uint8)
    total = int(alpha.size)
    zero = int((alpha == 0).sum())
    opaque = int((alpha == 255).sum())
    semi = total - zero - opaque
    return {
        "has_alpha_band": has_alpha_band,
        "has_transparency_info": has_transparency_info,
        "total_pixels": total,
        "transparent_pixels": zero,
        "semi_transparent_pixels": semi,
        "opaque_pixels": opaque,
        "transparent_ratio": round(zero / total, 6) if total else 0.0,
        "semi_transparent_ratio": round(semi / total, 6) if total else 0.0,
        "min_alpha": int(alpha.min()),
        "max_alpha": int(alpha.max()),
    }


def compute_grid_slice(cat: str, img: Image.Image) -> dict:
    w, h = img.size
    if cat == "Characters":
        cw, ch = w // 4, h // 4
        rgba = np.array(img.convert("RGBA"))
        nz_right = int((rgba[:, cw * 4 :, 3] > 0).sum()) if w % 4 else 0
        nz_bottom = int((rgba[ch * 4 :, :, 3] > 0).sum()) if h % 4 else 0
        return {
            "rule_source": "026.rb:47-60",
            "cols": 4,
            "rows": 4,
            "cell_w": cw,
            "cell_h": ch,
            "ox": cw // 2,
            "oy": ch,
            "unused_right_px": w % 4,
            "unused_bottom_px": h % 4,
            "nonzero_alpha_in_unused_right": nz_right,
            "nonzero_alpha_in_unused_bottom": nz_bottom,
        }
    if cat == "Battlers":
        fw = w // 4
        is_4frame = w >= 600
        return {
            "rule_source": "027.rb:54-75 / 059.rb:38-42",
            "cols": 4 if is_4frame else 1,
            "rows": 1,
            "frame_w": fw if is_4frame else w,
            "frame_h": h,
            "ox": w // 2,
            "oy": h,
            "unused_right_px": (w % 4) if is_4frame else 0,
        }
    return {
        "rule_source": "092.rb:600-632" if cat == "Heads" else "070.rb:292",
        "display_w": w,
        "display_h": h,
    }


def load_references():
    info, maps, common, system = load_data()
    actors = read("Actors")
    enemies = read("Enemies")

    refs_by_key: dict[tuple[str, str], dict] = defaultdict(
        lambda: {"scripts": [], "database": [], "events": [], "case_mismatches": [], "raw_locations": []}
    )

    with REF_CSV.open("r", encoding="utf-8-sig", newline="") as f:
        for row in csv.DictReader(f):
            cat = row["类别"]
            if cat not in CATEGORIES:
                continue
            rel = row["相对Game路径"]
            stem = Path(rel).stem if rel else row["引用名"]
            key = (cat, stem.casefold())
            bucket = refs_by_key[key]
            loc = row["定位"]
            rule = row["规则"]
            bucket["raw_locations"].append({"location": loc, "rule": rule, "ref_name": row["引用名"], "status": row["匹配结果"]})
            if row["匹配结果"] == "大小写差异":
                bucket["case_mismatches"].append({"ref_name": row["引用名"], "disk_path": rel, "location": loc})
            if ".rb:" in loc:
                bucket["scripts"].append(f"{loc} ({rule})")
            elif loc.startswith(("Actors[", "Enemies[", "System.")):
                label = loc
                if loc.startswith("Actors["):
                    idx = int(loc.split("[")[1].split("]")[0])
                    if actors[idx]:
                        label = f"{loc} (角色:{actors[idx]['name']})"
                elif loc.startswith("Enemies["):
                    idx = int(loc.split("[")[1].split("]")[0])
                    if enemies[idx]:
                        label = f"{loc} (敌人:{enemies[idx]['name']})"
                bucket["database"].append(label)
            else:
                # Map or CommonEvent or Troop
                if loc.startswith("M") and len(loc) >= 4 and loc[1:4].isdigit():
                    mid = int(loc[1:4])
                    mname = info[mid]["name"] if mid in info else ""
                    bucket["events"].append(f"{loc} [{mname}]")
                else:
                    bucket["events"].append(loc)

    # Also capture unmatched candidate names in Heads/Characters/Battlers/Pictures
    unmatched = []
    with REF_CSV.open("r", encoding="utf-8-sig", newline="") as f:
        for row in csv.DictReader(f):
            if row["类别"] in CATEGORIES and row["匹配结果"] == "未匹配":
                unmatched.append({"category": row["类别"], "ref_name": row["引用名"], "location": row["定位"]})

    return refs_by_key, unmatched, info, actors, enemies


def infer_role(cat: str, stem: str, refs: dict) -> tuple[str, str]:
    if cat == "Heads":
        if stem in HEAD_MAP:
            return HEAD_MAP[stem]
        return ("未知", "Heads头像")
    if cat == "Characters":
        if stem in CHARACTER_SHEET_ROLES:
            return CHARACTER_SHEET_ROLES[stem]
        return ("未分类", "Characters图")
    if cat == "Battlers":
        if stem in BATTLER_ROLES:
            return BATTLER_ROLES[stem]
        return ("未分类", "Battlers图")
    if cat == "Pictures":
        if stem.startswith("begin"):
            return ("片头旁白/魂视角独白", f"开场渐显字幕图（{stem}，C050-C058）")
        if stem.startswith("ghostservant"):
            return ("丙级鬼差队长", f"支线结算插画（{stem}）")
        if stem.startswith("strengther"):
            return ("力者 & 锯者", f"支线结算插画（{stem}）")
        if stem.startswith("thunder"):
            return ("雷当", f"支线结算插画（{stem}）")
        if stem.startswith("tu"):
            return ("冷荼 & 瓷儿替身", f"支线结算插画（{stem}）")
        if stem.startswith("palehead"):
            return ("白头客（水冰淼）", f"支线结算插画（{stem}）")
        if stem.startswith("mythguest"):
            return ("神秘客", f"支线结算插画（{stem}，含远景墓碑前跪拜少女）")
        if stem == "kids":
            return ("少年魂 & 少年左殇", "儿时悬崖并坐背影插画（255x200）")
        if stem == "find":
            return ("首领（冥主）", "洞窟/崖壁立绘插画（360x200）")
        if stem == "intro":
            return ("制作者题名", "An RPG by SoulframE 开场黑底红字标题")
        if stem == "pause":
            return ("系统UI", "001.rb 暂停遮罩图")
    return ("未分类", "")


def main() -> None:
    refs_by_key, unmatched, info, actors, enemies = load_references()
    entries = []
    cat_summary = {}

    for cat in CATEGORIES:
        cat_dir = GAME_GRAPHICS / cat
        files = sorted(p for p in cat_dir.iterdir() if p.is_file())
        non_div4_w = 0
        non_div4_h = 0
        non_div4_any = 0
        has_alpha_cnt = 0
        referenced_cnt = 0

        for p in files:
            data = p.read_bytes()
            sha = hashlib.sha256(data).hexdigest()
            with Image.open(p) as img:
                w, h = img.size
                fmt = img.format
                mode = img.mode
                alpha_stats = compute_alpha_stats(img)
                grid_slice = compute_grid_slice(cat, img)

            div_w = (w % 4 == 0)
            div_h = (h % 4 == 0)
            div_both = div_w and div_h
            if not div_w:
                non_div4_w += 1
            if not div_h:
                non_div4_h += 1
            if not div_both:
                non_div4_any += 1
            if alpha_stats["transparent_pixels"] > 0 or alpha_stats["semi_transparent_pixels"] > 0:
                has_alpha_cnt += 1

            key = (cat, p.stem.casefold())
            rb = refs_by_key.get(key, {"scripts": [], "database": [], "events": [], "case_mismatches": [], "raw_locations": []})
            total_refs = len(rb["raw_locations"])
            if total_refs > 0:
                referenced_cnt += 1

            char_name, role_desc = infer_role(cat, p.stem, rb)
            # Summarize event maps cleanly
            map_counts = Counter()
            for ev in rb["events"]:
                prefix = ev.split("E")[0].split("#")[0]
                map_counts[prefix] += 1

            entry = {
                "category": cat,
                "filename": p.name,
                "stem": p.stem,
                "relative_path": f"Graphics/{cat}/{p.name}",
                "format": fmt,
                "mode": mode,
                "bytes": len(data),
                "sha256": sha,
                "width": w,
                "height": h,
                "divisible_by_4": {"width": div_w, "height": div_h, "both": div_both},
                "mod_4_remainder": {"width_rem": w % 4, "height_rem": h % 4},
                "grid_slice": grid_slice,
                "alpha_stats": alpha_stats,
                "character_name": char_name,
                "role_description": role_desc,
                "references": {
                    "total_static_refs": total_refs,
                    "scripts": sorted(set(rb["scripts"])),
                    "database": sorted(set(rb["database"])),
                    "event_count": len(rb["events"]),
                    "event_map_distribution": dict(sorted(map_counts.items())),
                    "sample_events": rb["events"][:20],
                    "case_mismatches": rb["case_mismatches"],
                },
            }
            entries.append(entry)

        cat_summary[cat] = {
            "total_files": len(files),
            "referenced_files": referenced_cnt,
            "unreferenced_files": len(files) - referenced_cnt,
            "non_div4_width_count": non_div4_w,
            "non_div4_height_count": non_div4_h,
            "non_div4_any_count": non_div4_any,
            "files_with_transparency": has_alpha_cnt,
        }

    # Build Soul audit section
    soul_entries = [
        e for e in entries
        if (
            (e["category"] == "Heads" and e["stem"] in ("1", "1-2", "1-3", "1-4"))
            or (e["category"] == "Characters" and (e["stem"].startswith("soul") or e["stem"] in ("findthekids", "talk", "tielock")))
            or (e["category"] == "Battlers" and e["stem"] in ("soul", "soulbattler", "魂_head"))
            or (e["category"] == "Pictures" and e["stem"] in ("kids", "begin1a", "begin9g"))
        )
    ]

    payload = {
        "schema_version": "1.0",
        "generated_at_utc": dt.datetime.now(dt.timezone.utc).isoformat(),
        "source_root": "Game/Graphics",
        "categories": list(CATEGORIES),
        "total_files": len(entries),
        "category_summary": cat_summary,
        "script_contracts": {
            "026.rb": {
                "class": "Sprite_Character",
                "slice_rule": "@cw = bitmap.width / 4; @ch = bitmap.height / 4; sx = pattern * @cw; sy = (direction - 2) / 2 * @ch",
                "anchor": "ox = @cw / 2; oy = @ch (bottom-center of frame)",
                "integer_division_impact": "Non-div4 width/height discards right (w % 4) px and bottom (h % 4) px; naive upscaling alters integer quotient boundaries across rows/cols.",
            },
            "027.rb": {
                "class": "Sprite_Battler",
                "slice_rule": "4 horizontal frames: @xbit = (@nx / 7) * (bitmap.width / 4) for Game_Actor (28-tick cycle), (@nx / 8) * (bitmap.width / 4) for Game_Enemy (32-tick cycle)",
                "anchor": "ox = @width / 2; oy = @height (full-sheet half width, full height)",
                "integer_division_impact": "Non-div4 width shifts frame stride; oy = height anchors feet at bottom edge.",
            },
            "059.rb": {
                "class": "Window_BattleStatus",
                "rule": "Lines 37-43: loads Graphics/Battlers/#{actors[0].name}_Head.png and blt(0, -13, bitmap, src_rect)",
                "note": "Actors[1].name == '魂' -> looks up '魂_Head.png' while disk file is '魂_head.png' (case mismatch); top 13px of 80x101 image is black margin clipped off by y=-13.",
            },
            "092.rb": {
                "class": "Window_FukiMessage",
                "rule": "Lines 600-632: loads Graphics/Heads/#{mes_name}.png (80x101), falls back to text window if file missing.",
            },
        },
        "unmatched_character_refs": unmatched,
        "soul_audit": {
            "asset_count": len(soul_entries),
            "assets": [
                {
                    "relative_path": e["relative_path"],
                    "size": f"{e['width']}x{e['height']}",
                    "mod_4": e["mod_4_remainder"],
                    "grid_slice": e["grid_slice"],
                    "total_static_refs": e["references"]["total_static_refs"],
                    "role": e["role_description"],
                    "sample_events": e["references"]["sample_events"][:8],
                }
                for e in soul_entries
            ],
        },
        "entries": entries,
    }

    OUT_JSON.parent.mkdir(parents=True, exist_ok=True)
    OUT_JSON.write_text(json.dumps(payload, ensure_ascii=False, indent=2), encoding="utf-8")
    print(f"Wrote {OUT_JSON} ({len(entries)} entries)")
    print("Category summary:", json.dumps(cat_summary, ensure_ascii=False, indent=2))


if __name__ == "__main__":
    main()
