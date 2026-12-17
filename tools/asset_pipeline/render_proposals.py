"""Render 3 distinct composition proposals (A/B/C) for Title and Battle using real game art & assets/ui/."""
from pathlib import Path
import os
import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageChops

ROOT = Path(__file__).resolve().parents[2]
UI_DIR = ROOT / "assets" / "ui"
OUT_DIR = ROOT / "assets" / "previews" / "proposals"
GAME = ROOT / "Game" / "Graphics"
FONTS_DIR = Path(os.environ["WINDIR"]) / "Fonts"


def font(name: str, size: int):
    mapping = {
        "xingkai": FONTS_DIR / "STXINGKA.TTF",
        "kaiti": FONTS_DIR / "simkai.ttf",
        "song": FONTS_DIR / "STSONG.TTF",
        "fangsong": FONTS_DIR / "STFANGSO.TTF",
        "hei": FONTS_DIR / "simhei.ttf",
    }
    return ImageFont.truetype(str(mapping[name]), size)


def draw_shadow_text(canvas: Image.Image, xy, text, fnt, fill, shadow=(10, 12, 15, 220)):
    d = ImageDraw.Draw(canvas)
    x, y = xy
    d.text((x + 1, y + 1), text, font=fnt, fill=shadow)
    d.text((x, y), text, font=fnt, fill=fill)


def apply_mask_portrait(head_path: Path, size=(80, 101)) -> Image.Image:
    im = Image.open(head_path).convert("RGBA").resize(size, Image.Resampling.LANCZOS)
    mask = Image.open(UI_DIR / "frames" / "portrait_ink_mask.png").convert("RGBA").resize(size, Image.Resampling.LANCZOS)
    # Use mask alpha channel multiplied with portrait alpha
    a_im = np.array(im, dtype=np.float32)
    a_m = np.array(mask, dtype=np.float32)[..., 3:4] / 255.0
    a_im[..., 3:4] *= a_m
    return Image.fromarray(np.clip(a_im, 0, 255).astype(np.uint8), "RGBA")


def build_battle_stage() -> Image.Image:
    # Real battleback + Soul + 2 enemies from Game/Graphics so proposals match real gameplay framing
    bg = Image.open(GAME / "Battlebacks" / "battle1.png").convert("RGBA").resize((640, 480))
    # Subtle rain atmosphere
    d = ImageDraw.Draw(bg)
    for i in range(28):
        rx = (i * 53 + 19) % 640
        ry = (i * 71 + 13) % 440
        d.line([(rx, ry), (rx - 4, ry + 22)], fill=(196, 208, 210, 52), width=1)
    # Enemies (strengtherbattler first frame, 4-frame sheet)
    ene = Image.open(GAME / "Battlers" / "strengtherbattler.png").convert("RGBA")
    ew = ene.width // 4
    e_frame = ene.crop((0, 0, ew, ene.height))
    bg.alpha_composite(e_frame, (125 - ew // 2, 315 - ene.height))
    bg.alpha_composite(e_frame, (210 - ew // 2, 360 - ene.height))
    # Soul (soulbattler first frame)
    soul = Image.open(GAME / "Battlers" / "soulbattler.png").convert("RGBA")
    sw = soul.width // 4
    s_frame = soul.crop((0, 0, sw, soul.height))
    bg.alpha_composite(s_frame, (490 - sw // 2, 315 - soul.height + 50))
    return bg


def make_title_proposals():
    base = Image.open(GAME / "Titles" / "1title.jpg").convert("RGBA").resize((640, 480))
    scar = Image.open(UI_DIR / "brushes" / "sword_scar_red.png").convert("RGBA")
    sweep = Image.open(UI_DIR / "brushes" / "focus_ink_sweep.png").convert("RGBA")
    divider = Image.open(UI_DIR / "brushes" / "ink_divider.png").convert("RGBA")
    seal = Image.open(UI_DIR / "symbols" / "seal_tiny.png").convert("RGBA")
    vignette = Image.open(UI_DIR / "textures" / "ink_vignette_side.png").convert("RGBA")
    paper = Image.open(UI_DIR / "textures" / "ink_paper_tile.png").convert("RGBA")
    torn = Image.open(UI_DIR / "textures" / "scroll_torn_mask.png").convert("RGBA")

    items = ["拔剑", "旅程", "设置", "葬剑"]
    sel_idx = 1  # "旅程" active

    # --- Scheme A: Minimalist Eastern Wuxia (Sekiro / GoT inspired) ---
    im_a = base.copy()
    # Very gentle open shadow only on far right without box
    vig_soft = vignette.copy()
    va = np.array(vig_soft)
    va[..., 3] = (va[..., 3].astype(np.float32) * 0.45).astype(np.uint8)
    im_a.alpha_composite(Image.fromarray(va, "RGBA"), (340, 0))
    # Thin crimson silk thread from right of title calligraphy toward active item
    thread = scar.resize((104, 4), Image.Resampling.LANCZOS)
    ry_sel = 166 + sel_idx * 46
    im_a.alpha_composite(thread, (306, ry_sel + 17))
    im_a.alpha_composite(seal.resize((14, 14), Image.Resampling.LANCZOS), (416, ry_sel + 9))
    for i, lbl in enumerate(items):
        ry = 166 + i * 46
        sel = (i == sel_idx)
        x = 438 + (6 if sel else 0)
        col = (240, 241, 236, 255) if sel else (167, 176, 174, 215)
        draw_shadow_text(im_a, (x, ry), lbl, font("xingkai", 30 if sel else 26), col)
    # Minimalist F8 auto-continue marginalia
    im_a.alpha_composite(divider.resize((140, 4), Image.Resampling.LANCZOS), (438, 366))
    draw_shadow_text(im_a, (438, 376), "续行 · 自动存档", font("song", 14), (185, 190, 186, 225))
    draw_shadow_text(im_a, (544, 376), "[F8]", font("hei", 13), (169, 150, 107, 235))
    draw_shadow_text(im_a, (546, 454), "v0.3.1", font("hei", 11), (116, 125, 123, 180))
    im_a.save(OUT_DIR / "title_scheme_A.png")

    # --- Scheme B: Hand-Painted Ink Scroll (Darkest Dungeon / Black Myth inspired) ---
    im_b = base.copy()
    # Torn-edge vertical dark rice-paper scroll strip on right (no straight box!)
    scroll_w, scroll_h = 228, 310
    p_crop = paper.resize((scroll_w, scroll_h), Image.Resampling.LANCZOS)
    t_mask = torn.resize((scroll_w, scroll_h), Image.Resampling.LANCZOS)
    pa = np.array(p_crop, dtype=np.float32)
    tm = np.array(t_mask, dtype=np.float32)[..., 3:4] / 255.0
    pa[..., 3:4] = np.clip(pa[..., 3:4] * tm * 0.86, 0, 255)
    im_b.alpha_composite(Image.fromarray(pa.astype(np.uint8), "RGBA"), (380, 96))
    # Dry-brush sweep behind selected item + seal stamp
    ry_sel = 136 + sel_idx * 44
    im_b.alpha_composite(sweep.resize((184, 34), Image.Resampling.LANCZOS), (398, ry_sel - 2))
    im_b.alpha_composite(seal.resize((16, 16), Image.Resampling.LANCZOS), (402, ry_sel + 7))
    for i, lbl in enumerate(items):
        ry = 136 + i * 44
        sel = (i == sel_idx)
        col = (240, 241, 236, 255) if sel else (196, 200, 194, 225)
        draw_shadow_text(im_b, (430 + (4 if sel else 0), ry), lbl, font("xingkai", 28 if sel else 25), col)
    im_b.alpha_composite(divider.resize((168, 6), Image.Resampling.LANCZOS), (406, 322))
    draw_shadow_text(im_b, (414, 336), "续行·最近自动档", font("fangsong", 14), (210, 212, 206, 230))
    draw_shadow_text(im_b, (542, 337), "F8", font("hei", 13), (169, 150, 107, 240))
    draw_shadow_text(im_b, (530, 454), "v0.3.1 水墨卷", font("song", 11), (116, 125, 123, 185))
    im_b.save(OUT_DIR / "title_scheme_B.png")

    # --- Scheme C: Dark Cinematic Wuxia (Phantom Blade Zero / Disco Elysium inspired) ---
    im_c = base.copy()
    im_c.alpha_composite(vignette, (336, 0))
    # Asymmetric high-contrast vertical layout: strong focus on active item with sharp crimson sword-scar underline
    y_positions = [148, 198, 252, 302]
    for i, lbl in enumerate(items):
        ry = y_positions[i]
        sel = (i == sel_idx)
        if sel:
            im_c.alpha_composite(sweep.resize((220, 34), Image.Resampling.LANCZOS), (376, ry))
            im_c.alpha_composite(scar.resize((188, 6), Image.Resampling.LANCZOS), (376, ry + 31))
            draw_shadow_text(im_c, (396, ry - 2), lbl, font("xingkai", 31), (244, 244, 239, 255))
            draw_shadow_text(im_c, (478, ry + 9), "承前再战", font("fangsong", 13), (169, 150, 107, 225))
        else:
            col = (145, 154, 154, 195) if i < 3 else (158, 112, 104, 195)
            draw_shadow_text(im_c, (392, ry + 2), lbl, font("xingkai", 24), col)
    # Subtle F8 line at bottom right above colophon
    draw_shadow_text(im_c, (392, 396), "F8", font("hei", 13), (169, 150, 107, 230))
    draw_shadow_text(im_c, (416, 395), "直入自动存档", font("song", 14), (167, 176, 174, 220))
    draw_shadow_text(im_c, (542, 454), "v0.3.1", font("hei", 11), (116, 125, 123, 170))
    im_c.save(OUT_DIR / "title_scheme_C.png")

    # Compose comparison grid (2x2 with Original v0.2.1 / alpha1 reference note)
    alpha1_ref = Image.open(ROOT / "docs" / "design" / "screenshots" / "alpha1" / "alpha1_title.png").convert("RGBA").resize((640, 480))
    board = Image.new("RGBA", (1316, 1030), (14, 17, 20, 255))
    bd = ImageDraw.Draw(board)
    bd.text((20, 12), "《雨血：死镇》v0.3.1 标题界面三套构图方案对比（左：alpha1 基线对照 | 右/下：方案 A / B / C）", font=font("song", 18), fill=(226, 228, 223, 255))
    panels = [
        (alpha1_ref, "当前基线 v0.3.0-alpha1（存在矩形菜单带与F8卡片）", 16, 48),
        (im_a, "方案 A：极简东方武侠（无边框+红丝牵引+朱砂微印）", 664, 48),
        (im_b, "方案 B：手绘水墨残卷（手撕残卷底+枯笔飞白扫痕）", 16, 548),
        (im_c, "方案 C：暗黑电影化武侠（非对称墨云+锐利血痕焦点）", 664, 548),
    ]
    for img, cap, px, py in panels:
        bd.text((px, py - 20), cap, font=font("song", 14), fill=(169, 150, 107, 255))
        board.alpha_composite(img, (px, py))
    board.save(OUT_DIR / "title_schemes_compare.png")


def make_battle_proposals():
    stage = build_battle_stage()
    scar = Image.open(UI_DIR / "brushes" / "sword_scar_red.png").convert("RGBA")
    sweep = Image.open(UI_DIR / "brushes" / "focus_ink_sweep.png").convert("RGBA")
    divider = Image.open(UI_DIR / "brushes" / "ink_divider.png").convert("RGBA")
    seal = Image.open(UI_DIR / "symbols" / "seal_tiny.png").convert("RGBA")
    hp_trough = Image.open(UI_DIR / "brushes" / "hp_trough_ink.png").convert("RGBA")
    hp_fill = Image.open(UI_DIR / "brushes" / "hp_fill_blood.png").convert("RGBA")
    sp_frame = Image.open(UI_DIR / "brushes" / "sp_blade_frame.png").convert("RGBA")
    sp_fill = Image.open(UI_DIR / "brushes" / "sp_blade_fill.png").convert("RGBA")
    target_mark = Image.open(UI_DIR / "symbols" / "target_brush_mark.png").convert("RGBA")
    auto_gl = Image.open(UI_DIR / "symbols" / "battle_auto_glyph.png").convert("RGBA")
    spd_gl = Image.open(UI_DIR / "symbols" / "battle_speed_glyph.png").convert("RGBA")
    paper = Image.open(UI_DIR / "textures" / "ink_paper_tile.png").convert("RGBA")
    torn = Image.open(UI_DIR / "textures" / "scroll_torn_mask.png").convert("RGBA")
    soul_head = apply_mask_portrait(GAME / "Heads" / "1.png", size=(64, 80))

    # Bottom mist helper (soft organic dark wash along bottom edge for crisp readability, NO hard border!)
    mist = Image.new("RGBA", (640, 128), (0, 0, 0, 0))
    ma = np.zeros((128, 640, 4), dtype=np.uint8)
    ma[..., 0], ma[..., 1], ma[..., 2] = 12, 15, 18
    ys = np.linspace(0.0, 1.0, 128, dtype=np.float32)[:, None]
    ma[..., 3] = (np.power(ys, 1.1) * 232).astype(np.uint8)
    mist = Image.fromarray(ma, "RGBA")

    # Soft radial ink cloud behind top-right glyphs (zero hard box)
    tr_cloud = Image.new("RGBA", (170, 52), (0, 0, 0, 0))
    tca = np.zeros((52, 170, 4), dtype=np.uint8)
    tca[..., 0], tca[..., 1], tca[..., 2] = 12, 15, 18
    tyy, txx = np.mgrid[0:52, 0:170].astype(np.float32)
    tx_n = np.clip(1.0 - np.abs(txx - 115) / 115.0, 0.0, 1.0)
    ty_n = np.clip(1.0 - np.abs(tyy - 20) / 32.0, 0.0, 1.0)
    tca[..., 3] = (tx_n * ty_n * 195).astype(np.uint8)
    tr_cloud = Image.fromarray(tca, "RGBA")

    cmds = ["攻击", "技能", "防御", "物品", "撤退"]

    def draw_enemy_hud(im, show_unselected_nums=False):
        # Enemy 1 (unselected): whisper-thin blood line (light visual weight)
        d = ImageDraw.Draw(im)
        d.rectangle([76, 116, 138, 119], fill=(12, 15, 18, 200))
        d.rectangle([77, 117, 137, 118], fill=(174, 41, 13, 215))
        if show_unselected_nums:
            draw_shadow_text(im, (76, 102), "15000", font("hei", 11), (167, 176, 174, 180))
        # Enemy 2 (targeted!): crisp brush reticle + full ink HP + name
        im.alpha_composite(target_mark.resize((42, 42), Image.Resampling.LANCZOS), (174, 210))
        d.rectangle([144, 164, 244, 169], fill=(12, 15, 18, 225))
        d.rectangle([145, 165, 243, 168], fill=(174, 41, 13, 245))
        draw_shadow_text(im, (144, 148), "尸偶 · 15000/15000", font("hei", 11), (240, 241, 236, 240))

    # --- Scheme A: Minimalist Eastern Wuxia (>= 88% open battlefield) ---
    im_a = stage.copy()
    im_a.alpha_composite(mist, (0, 352))
    im_a.alpha_composite(tr_cloud, (470, 0))
    draw_enemy_hud(im_a)
    # Top-right bare glyphs (no box, no red!)
    im_a.alpha_composite(auto_gl, (518, 14))
    draw_shadow_text(im_a, (540, 16), "自动", font("song", 13), (167, 176, 174, 220))
    im_a.alpha_composite(spd_gl, (578, 14))
    draw_shadow_text(im_a, (600, 16), "1×", font("hei", 13), (240, 241, 236, 240))
    # Bottom-left naked Soul portrait + ink HP & broken-blade SP
    im_a.alpha_composite(soul_head, (16, 392))
    draw_shadow_text(im_a, (88, 394), "魂", font("xingkai", 22), (240, 241, 236, 255))
    draw_shadow_text(im_a, (118, 400), "Lv.88", font("hei", 12), (169, 150, 107, 230))
    im_a.alpha_composite(hp_trough.resize((168, 14), Image.Resampling.LANCZOS), (86, 422))
    im_a.alpha_composite(hp_fill.resize((160, 8), Image.Resampling.LANCZOS), (90, 425))
    draw_shadow_text(im_a, (260, 421), "5235", font("hei", 12), (226, 228, 223, 245))
    im_a.alpha_composite(sp_frame.resize((168, 16), Image.Resampling.LANCZOS), (86, 444))
    im_a.alpha_composite(sp_fill.resize((152, 8), Image.Resampling.LANCZOS), (94, 448))
    draw_shadow_text(im_a, (260, 445), "4972", font("hei", 12), (167, 176, 174, 235))
    # Bottom-right open calligraphic row (no boxes!)
    for i, c in enumerate(cmds):
        cx = 362 + i * 54
        sel = (i == 0)
        if sel:
            im_a.alpha_composite(scar.resize((46, 5), Image.Resampling.LANCZOS), (cx - 2, 437))
            draw_shadow_text(im_a, (cx, 406), c, font("xingkai", 24), (240, 241, 236, 255))
        else:
            draw_shadow_text(im_a, (cx, 411), c, font("kaiti", 18), (167, 176, 174, 210))
    draw_shadow_text(im_a, (362, 448), "挥剑斩击单个敌人", font("song", 13), (167, 176, 174, 215))
    im_a.save(OUT_DIR / "battle_scheme_A.png")

    # --- Scheme B: Hand-Painted Ink Scroll ---
    im_b = stage.copy()
    draw_enemy_hud(im_b)
    # Torn scroll fragment bottom-left
    sw_b, sh_b = 292, 86
    pa = np.array(paper.resize((sw_b, sh_b), Image.Resampling.LANCZOS), dtype=np.float32)
    tm = np.array(torn.resize((sw_b, sh_b), Image.Resampling.LANCZOS), dtype=np.float32)[..., 3:4] / 255.0
    pa[..., 3:4] = np.clip(pa[..., 3:4] * tm * 0.88, 0, 255)
    im_b.alpha_composite(Image.fromarray(pa.astype(np.uint8), "RGBA"), (10, 388))
    im_b.alpha_composite(soul_head, (22, 391))
    draw_shadow_text(im_b, (92, 396), "魂", font("xingkai", 21), (240, 241, 236, 255))
    draw_shadow_text(im_b, (122, 401), "Lv.88", font("hei", 12), (169, 150, 107, 230))
    im_b.alpha_composite(hp_trough.resize((152, 13), Image.Resampling.LANCZOS), (90, 422))
    im_b.alpha_composite(hp_fill.resize((144, 8), Image.Resampling.LANCZOS), (94, 425))
    draw_shadow_text(im_b, (246, 421), "5235", font("hei", 11), (226, 228, 223, 240))
    im_b.alpha_composite(sp_frame.resize((152, 15), Image.Resampling.LANCZOS), (90, 442))
    im_b.alpha_composite(sp_fill.resize((138, 8), Image.Resampling.LANCZOS), (97, 446))
    draw_shadow_text(im_b, (246, 443), "4972", font("hei", 11), (167, 176, 174, 230))
    # Torn scroll fragment bottom-right with staggered 2-row commands
    sw_r, sh_r = 256, 84
    pr = np.array(paper.resize((sw_r, sh_r), Image.Resampling.LANCZOS), dtype=np.float32)
    tr = np.array(torn.resize((sw_r, sh_r), Image.Resampling.LANCZOS), dtype=np.float32)[..., 3:4] / 255.0
    pr[..., 3:4] = np.clip(pr[..., 3:4] * tr * 0.88, 0, 255)
    im_b.alpha_composite(Image.fromarray(pr.astype(np.uint8), "RGBA"), (374, 390))
    im_b.alpha_composite(sweep.resize((88, 28), Image.Resampling.LANCZOS), (390, 397))
    im_b.alpha_composite(seal.resize((13, 13), Image.Resampling.LANCZOS), (392, 405))
    pos_b = [(410, 400), (478, 400), (546, 400), (438, 434), (512, 434)]
    for i, c in enumerate(cmds):
        sel = (i == 0)
        draw_shadow_text(im_b, pos_b[i], c, font("xingkai" if sel else "kaiti", 22 if sel else 18), (240, 241, 236, 255) if sel else (167, 176, 174, 220))
    # Top-right small brush tab
    im_b.alpha_composite(sweep.resize((126, 24), Image.Resampling.LANCZOS), (504, 10))
    im_b.alpha_composite(auto_gl.resize((16, 16), Image.Resampling.LANCZOS), (514, 14))
    draw_shadow_text(im_b, (534, 14), "自动", font("song", 12), (167, 176, 174, 220))
    draw_shadow_text(im_b, (582, 14), "1×", font("hei", 12), (240, 241, 236, 240))
    im_b.save(OUT_DIR / "battle_scheme_B.png")

    # --- Scheme C: Dark Cinematic Wuxia (Hybrid Best-of-Breed) ---
    im_c = stage.copy()
    im_c.alpha_composite(mist, (0, 352))
    im_c.alpha_composite(tr_cloud, (470, 0))
    draw_enemy_hud(im_c)
    # Top-right minimal whisper bar (only ink sweep + clean glyphs, zero red)
    im_c.alpha_composite(auto_gl.resize((18, 18), Image.Resampling.LANCZOS), (506, 13))
    draw_shadow_text(im_c, (528, 14), "F6", font("hei", 12), (169, 150, 107, 230))
    im_c.alpha_composite(spd_gl.resize((18, 18), Image.Resampling.LANCZOS), (566, 13))
    draw_shadow_text(im_c, (588, 14), "1×", font("hei", 13), (240, 241, 236, 245))
    # Bottom-left: ink-feathered larger Soul portrait + sharp blade-slash divider + organic blood/blade gauges
    soul_big = apply_mask_portrait(GAME / "Heads" / "1.png", size=(72, 90))
    im_c.alpha_composite(soul_big, (12, 386))
    draw_shadow_text(im_c, (92, 390), "魂", font("xingkai", 24), (240, 241, 236, 255))
    draw_shadow_text(im_c, (124, 397), "Lv.88", font("hei", 12), (169, 150, 107, 235))
    im_c.alpha_composite(divider.resize((186, 5), Image.Resampling.LANCZOS), (88, 417))
    im_c.alpha_composite(hp_trough.resize((162, 13), Image.Resampling.LANCZOS), (90, 424))
    im_c.alpha_composite(hp_fill.resize((154, 8), Image.Resampling.LANCZOS), (94, 427))
    draw_shadow_text(im_c, (256, 423), "5235/5235", font("hei", 11), (240, 241, 236, 240))
    im_c.alpha_composite(sp_frame.resize((162, 15), Image.Resampling.LANCZOS), (90, 444))
    im_c.alpha_composite(sp_fill.resize((146, 8), Image.Resampling.LANCZOS), (98, 448))
    draw_shadow_text(im_c, (256, 445), "4972/4972", font("hei", 11), (167, 176, 174, 230))
    # Bottom-right: floating asymmetric action rail with brush sweep + red scar focus + crisp real description
    im_c.alpha_composite(sweep.resize((72, 30), Image.Resampling.LANCZOS), (350, 404))
    im_c.alpha_composite(scar.resize((60, 5), Image.Resampling.LANCZOS), (352, 434))
    im_c.alpha_composite(seal.resize((12, 12), Image.Resampling.LANCZOS), (344, 413))
    for i, c in enumerate(cmds):
        cx = 360 + i * 53
        sel = (i == 0)
        draw_shadow_text(im_c, (cx, 404 if sel else 409), c, font("xingkai" if sel else "kaiti", 24 if sel else 18), (240, 241, 236, 255) if sel else (167, 176, 174, 215))
    im_c.alpha_composite(divider.resize((220, 4), Image.Resampling.LANCZOS), (358, 443))
    draw_shadow_text(im_c, (360, 449), "挥剑斩击单个敌人（几率会心）", font("song", 13), (169, 150, 107, 230))
    im_c.save(OUT_DIR / "battle_scheme_C.png")

    alpha1_ref = Image.open(ROOT / "docs" / "design" / "screenshots" / "alpha1" / "alpha1_battle_main.png").convert("RGBA").resize((640, 480))
    board = Image.new("RGBA", (1316, 1030), (14, 17, 20, 255))
    bd = ImageDraw.Draw(board)
    bd.text((20, 12), "《雨血：死镇》v0.3.1 战斗 HUD 三套构图方案对比（左：alpha1 基线对照 | 右/下：方案 A / B / C）", font=font("song", 18), fill=(226, 228, 223, 255))
    panels = [
        (alpha1_ref, "当前基线 v0.3.0-alpha1（底部双积木卡 + 5格TabBar + 1×涂红 + 误写机制）", 16, 48),
        (im_a, "方案 A：极简东方武侠（去边框纯悬浮 + 剑痕焦点 + 最广战场视野）", 664, 48),
        (im_b, "方案 B：手绘水墨残卷（手撕宣纸残卷 + 错落两层笔刷指令）", 16, 548),
        (im_c, "方案 C：暗黑电影化武侠（融合头像 + 墨云底幕 + 枯笔血痕 + 真实机制提示）", 664, 548),
    ]
    for img, cap, px, py in panels:
        bd.text((px, py - 20), cap, font=font("song", 14), fill=(169, 150, 107, 255))
        board.alpha_composite(img, (px, py))
    board.save(OUT_DIR / "battle_schemes_compare.png")


if __name__ == "__main__":
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    make_title_proposals()
    make_battle_proposals()
    print("Generated all proposal previews in", OUT_DIR)
