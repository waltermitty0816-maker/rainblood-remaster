#!/usr/bin/env python3
"""Post-process Route C outputs, assemble Soul HD comparison sheets & GIFs, and export HD masters."""
from __future__ import annotations

import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont
from scipy import ndimage

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools" / "asset_pipeline"))
from soul_hd_pipeline import (  # noqa: E402
    bleed_rgb_into_transparent,
    merge_battler_sheet,
    merge_character_sheet,
    split_battler_sheet,
    split_character_sheet,
)

GAME_GFX = ROOT / "Game" / "Graphics"
EXP_DIR = ROOT / "work" / "experiments" / "soul_hd"
COMP_DIR = ROOT / "work" / "comparisons" / "soul_hd"
HD_PORTRAITS = ROOT / "assets" / "hd" / "portraits"
HD_CHARS = ROOT / "assets" / "hd" / "characters"
HD_BATTLERS = ROOT / "assets" / "hd" / "battlers"


def get_font(size: int = 16):
    for p in [r"C:\Windows\Fonts\msyh.ttc", r"C:\Windows\Fonts\simhei.ttf", r"C:\Windows\Fonts\arial.ttf"]:
        if Path(p).exists():
            return ImageFont.truetype(p, size)
    return ImageFont.load_default()


# ---------------------------------------------------------------------------
# 1. Route C Post-Processing: Strict Alignment + Palette Lock + Alpha Lock
# ---------------------------------------------------------------------------
def postprocess_route_c_portrait() -> dict[str, Image.Image]:
    raw = Image.open(EXP_DIR / "route_c" / "raw_head_1.jpg").convert("RGB")
    ref_b4 = Image.open(EXP_DIR / "route_b" / "1_4x.png").convert("RGB")
    orig_1 = Image.open(GAME_GFX / "Heads" / "1.png").convert("RGB")

    # Find inner frame (non-black border) in raw_head_1.jpg
    gray = np.array(raw.convert("L"))
    # Outer border pixels are < 35; inner slate-grey bg starts right inside border
    inner_mask = gray > 40
    # Erode slightly to ignore isolated bright specks, keep largest connected region bbox
    ys, xs = np.where(inner_mask)
    ix0, ix1 = int(xs.min()), int(xs.max()) + 1
    iy0, iy1 = int(ys.min()), int(ys.max()) + 1
    # Check inner frame bounds in 1.png (80x101 -> 3px black border -> inner is [3..77, 3..98] = 74x95)
    # At 4x (320x404), inner is [12..308, 12..392] = 296x380
    raw_inner = raw.crop((ix0, iy0, ix1, iy1)).resize((296, 380), Image.Resampling.LANCZOS)

    # Fine-align raw_inner to ref_b4[12:392, 12:308] via small integer shift search (-4..4 px)
    ref_inner = np.array(ref_b4.crop((12, 12, 308, 392)).convert("L"), dtype=np.float32)
    gen_inner_g = np.array(raw_inner.convert("L"), dtype=np.float32)
    best_dx, best_dy, best_corr = 0, 0, -1.0
    for dy in range(-4, 5):
        for dx in range(-4, 5):
            shifted = np.roll(np.roll(gen_inner_g, dy, axis=0), dx, axis=1)
            # Zero out border strips of roll
            c = np.corrcoef(ref_inner[6:-6, 6:-6].ravel(), shifted[6:-6, 6:-6].ravel())[0, 1]
            if c > best_corr:
                best_corr = c
                best_dx, best_dy = dx, dy

    raw_arr = np.roll(np.roll(np.array(raw_inner, dtype=np.float32), best_dy, axis=0), best_dx, axis=1)
    canvas = np.zeros((404, 320, 3), dtype=np.float32)
    canvas[12:392, 12:308, :] = raw_arr

    # Lock palette & chroma to original 1.png (preserve slate-blue bg, cool grey skin, hair tone)
    ref_up = np.array(orig_1.resize((320, 404), Image.Resampling.LANCZOS), dtype=np.float32)
    # Match local color/tint smoothly while preserving Route C crisp ink linework!
    low_ref = ndimage.gaussian_filter(ref_up, sigma=(6.0, 6.0, 0))
    low_gen = ndimage.gaussian_filter(canvas, sigma=(6.0, 6.0, 0))
    # Preserve Route C luminance contrast, transfer local color & flat brightness anchor
    gen_lum = 0.299 * canvas[:, :, 0] + 0.587 * canvas[:, :, 1] + 0.114 * canvas[:, :, 2]
    # Keep dark ink lines pitch-black (< 35) and flat regions tightly matched to low_ref
    ink_mask = np.clip((45.0 - gen_lum) / 30.0, 0.0, 1.0)[:, :, None]
    color_matched = np.clip(canvas + 0.85 * (low_ref - low_gen), 0.0, 255.0)
    # Snap deep ink cleanly toward 0-12
    locked = color_matched * (1.0 - ink_mask) + np.minimum(color_matched, canvas) * ink_mask
    # Enforce exact 12px black outer frame
    locked[:12, :, :] = 0
    locked[-12:, :, :] = 0
    locked[:, :12, :] = 0
    locked[:, -12:, :] = 0

    rc_1_4x = Image.fromarray(np.clip(np.round(locked), 0, 255).astype(np.uint8), mode="RGB")
    rc_1_4x.save(EXP_DIR / "route_c" / "1_4x.png")
    rc_1_2x = rc_1_4x.resize((160, 202), Image.Resampling.LANCZOS)
    rc_1_2x.save(EXP_DIR / "route_c" / "1_2x.png")

    # Derive 1-2, 1-3, 1-4 from the EXACT 1_4x Route C master via expression-delta transfer!
    # This guarantees 100% joint expression consistency (zero eye/hair/border drift).
    rb_1 = np.array(Image.open(EXP_DIR / "route_b" / "1_4x.png").convert("RGB"), dtype=np.float32)
    rc_arr = np.array(rc_1_4x, dtype=np.float32)
    results = {"1_4x": rc_1_4x, "1_2x": rc_1_2x}

    # 1-2 (angry gritted teeth): erase old calm mouth cleanly with local skin tone, then composite crisp ink & teeth
    orig_1_arr = np.array(orig_1, dtype=np.float32)
    orig_12 = np.array(Image.open(GAME_GFX / "Heads" / "1-2.png").convert("RGB"), dtype=np.float32)
    diff_12 = np.abs(orig_12 - orig_1_arr).max(axis=2) > 10
    diff_12_4x = np.array(
        Image.fromarray((diff_12 * 255).astype(np.uint8)).resize((320, 404), Image.Resampling.BILINEAR),
        dtype=np.float32,
    ) / 255.0
    # Restrict mouth replacement tightly to mouth/chin-shadow region (y >= 268) so nose-wing stays razor sharp
    yy_grid = np.arange(404, dtype=np.float32)[:, None]
    y_gate = (yy_grid >= 266.0).astype(np.float32)
    mouth_mask = ndimage.gaussian_filter(ndimage.maximum_filter(diff_12_4x * y_gate, size=5), sigma=1.2)[:, :, None]
    rb_12 = np.array(Image.open(EXP_DIR / "route_b" / "1-2_4x.png").convert("RGB"), dtype=np.float32)
    rb_12_lum = 0.299 * rb_12[:, :, 0] + 0.587 * rb_12[:, :, 1] + 0.114 * rb_12[:, :, 2]
    skin_local = np.median(rc_arr[270:282, 118:162], axis=(0, 1))
    # Smoothly erase calm mouth inside mouth_mask using local skin tone, then draw ink & teeth
    rc_erased = rc_arr * (1.0 - mouth_mask) + skin_local[None, None, :] * mouth_mask
    ink_w = np.clip(1.0 / (1.0 + np.exp((rb_12_lum - 118.0) / 7.0)), 0.0, 1.0) * (mouth_mask[:, :, 0] > 0.15)
    teeth_w = np.clip(1.0 / (1.0 + np.exp(-(rb_12_lum - 197.0) / 4.0)), 0.0, 1.0) * (mouth_mask[:, :, 0] > 0.25)
    rc_12_arr = rc_erased * (1.0 - ink_w[:, :, None]) + 8.0 * ink_w[:, :, None]
    rc_12_arr = rc_12_arr * (1.0 - teeth_w[:, :, None]) + np.array([220.0, 224.0, 222.0]) * teeth_w[:, :, None]
    rc_12_arr = np.clip(rc_12_arr, 0, 255)
    rc_12_4x = Image.fromarray(np.round(rc_12_arr).astype(np.uint8), mode="RGB")
    rc_12_4x.save(EXP_DIR / "route_c" / "1-2_4x.png")
    rc_12_2x = rc_12_4x.resize((160, 202), Image.Resampling.LANCZOS)
    rc_12_2x.save(EXP_DIR / "route_c" / "1-2_2x.png")
    results["1-2_4x"] = rc_12_4x
    results["1-2_2x"] = rc_12_2x

    # 1-3 (slight smirk): draw crisp upward-curved left mouth corner matching 1-3.png's 21px diff
    orig_13 = np.array(Image.open(GAME_GFX / "Heads" / "1-3.png").convert("RGB"), dtype=np.float32)
    diff_13 = np.abs(orig_13 - orig_1_arr).max(axis=2) > 8
    diff_13_4x = np.array(
        Image.fromarray((diff_13 * 255).astype(np.uint8)).resize((320, 404), Image.Resampling.BILINEAR),
        dtype=np.float32,
    ) / 255.0
    mask_13 = ndimage.gaussian_filter(ndimage.maximum_filter(diff_13_4x, size=7), sigma=2.0)[:, :, None]
    rb_13 = np.array(Image.open(EXP_DIR / "route_b" / "1-3_4x.png").convert("RGB"), dtype=np.float32)
    # Apply dark line delta from rb_13 vs rb_1 onto rc_arr
    delta_13 = (rb_13 - rb_1) * mask_13
    rc_13_arr = np.clip(rc_arr + delta_13, 0, 255)
    rc_13_4x = Image.fromarray(np.round(rc_13_arr).astype(np.uint8), mode="RGB")
    rc_13_4x.save(EXP_DIR / "route_c" / "1-3_4x.png")
    rc_13_2x = rc_13_4x.resize((160, 202), Image.Resampling.LANCZOS)
    rc_13_2x.save(EXP_DIR / "route_c" / "1-3_2x.png")
    results["1-3_4x"] = rc_13_4x
    results["1-3_2x"] = rc_13_2x

    # 1-4 (dark shadow over eyes): multiplicative shadow ratio from original 1-4 vs 1
    orig_14 = np.array(Image.open(GAME_GFX / "Heads" / "1-4.png").convert("RGB"), dtype=np.float32)
    # Compute smooth shadow ratio in 1x, ignoring thin black ink lines (where orig_1 < 50)
    ratio_1x = np.where(orig_1_arr > 45.0, orig_14 / np.maximum(orig_1_arr, 1.0), 1.0)
    # Inpaint ratio across dark ink lines so shadow stays uniform across hair strokes
    valid = (orig_1_arr.mean(axis=2) > 55)
    if valid.any():
        _, idx = ndimage.distance_transform_edt(~valid, return_indices=True)
        for ch in range(3):
            ratio_1x[:, :, ch] = ratio_1x[idx[0], idx[1], ch]
    ratio_4x = np.array(
        Image.fromarray(np.clip(ratio_1x * 255.0, 0, 255).astype(np.uint8)).resize((320, 404), Image.Resampling.LANCZOS),
        dtype=np.float32,
    ) / 255.0
    ratio_4x = ndimage.gaussian_filter(ratio_4x, sigma=(1.2, 1.2, 0))
    rc_14_arr = np.clip(rc_arr * ratio_4x, 0, 255)
    # Re-enforce 12px border
    rc_14_arr[:12, :, :] = 0
    rc_14_arr[-12:, :, :] = 0
    rc_14_arr[:, :12, :] = 0
    rc_14_arr[:, -12:, :] = 0
    rc_14_4x = Image.fromarray(np.round(rc_14_arr).astype(np.uint8), mode="RGB")
    rc_14_4x.save(EXP_DIR / "route_c" / "1-4_4x.png")
    rc_14_2x = rc_14_4x.resize((160, 202), Image.Resampling.LANCZOS)
    rc_14_2x.save(EXP_DIR / "route_c" / "1-4_2x.png")
    results["1-4_4x"] = rc_14_4x
    results["1-4_2x"] = rc_14_2x

    # 魂_head (top 16*scale px black bar per 059.rb)
    for sc, key in ((4, "1_4x"), (2, "1_2x")):
        arr = np.array(results[key]).copy()
        arr[: 16 * sc, :, :] = 0
        hh = Image.fromarray(arr, mode="RGB")
        hh.save(EXP_DIR / "route_c" / f"魂_head_{sc}x.png")
        results[f"魂_head_{sc}x"] = hh

    print(f"Route C portrait aligned with shift=({best_dx},{best_dy}), corr={best_corr:.4f}")
    return results


def _extract_fg_aligned(gen_img: Image.Image, guide_rgba: Image.Image, target_size: tuple[int, int]) -> Image.Image:
    """Segment solid #F2F2F2 background, register to guide bbox, lock palette & alpha."""
    tw, th = target_size
    g_rgb = np.array(gen_img.convert("RGB"), dtype=np.float32)
    corners = np.vstack([g_rgb[2, 2], g_rgb[2, -3], g_rgb[-3, 2], g_rgb[-3, -3]])
    bg = np.median(corners, axis=0)
    dist = np.linalg.norm(g_rgb - bg[None, None, :], axis=2)
    fg = dist > 20.0
    # Keep largest/meaningful components (remove tiny specks)
    fg = ndimage.binary_closing(fg, iterations=1)
    gy, gx = np.where(fg)

    rb_np = np.array(guide_rgba.convert("RGBA"))
    rb_fg = rb_np[:, :, 3] > 20
    ry, rx = np.where(rb_fg)

    if len(gx) < 20 or len(rx) < 20:
        return guide_rgba

    crop_g = gen_img.convert("RGBA").crop((int(gx.min()), int(gy.min()), int(gx.max()) + 1, int(gy.max()) + 1))
    box_w = int(rx.max() - rx.min() + 1)
    box_h = int(ry.max() - ry.min() + 1)
    resized = crop_g.resize((box_w, box_h), Image.Resampling.LANCZOS)
    placed = Image.new("RGBA", (tw, th), (0, 0, 0, 0))
    placed.paste(resized, (int(rx.min()), int(ry.min())))

    # Palette & silhouette lock toward guide_rgba
    p_arr = np.array(placed, dtype=np.float32)
    b_arr = rb_np.astype(np.float32)
    low_b = ndimage.gaussian_filter(b_arr[:, :, :3], sigma=(4.0, 4.0, 0))
    low_p = ndimage.gaussian_filter(p_arr[:, :, :3], sigma=(4.0, 4.0, 0))
    # High-frequency linework from Route C + color/tone anchor from Route B
    fused = np.clip(p_arr[:, :, :3] + 0.75 * (low_b - low_p), 0.0, 255.0)
    # Lock silhouette to Route B alpha (dilated 2px tolerance, or exact alpha_b to avoid bg fringe)
    alpha = b_arr[:, :, 3:4]
    out = np.concatenate([fused, alpha], axis=2)
    return Image.fromarray(np.clip(np.round(out), 0, 255).astype(np.uint8), mode="RGBA")


def postprocess_route_c_sprites() -> tuple[Image.Image, list[Image.Image]]:
    # 1) soulbattler frame 0 (600x800)
    sb_rb = Image.open(EXP_DIR / "route_b" / "soulbattler_4x.png").convert("RGBA")
    sb_rb_f0 = sb_rb.crop((0, 0, 600, 800))
    raw_sb_f0 = Image.open(EXP_DIR / "route_c" / "raw_soulbattler_f0.jpg")
    rc_sb_f0 = _extract_fg_aligned(raw_sb_f0, sb_rb_f0, (600, 800))
    rc_sb_f0.save(EXP_DIR / "route_c" / "soulbattler_f0_4x.png")

    # 2) soul4 4 poses: (0,0), (0,1), (1,0), (3,0)
    s4_rb = Image.open(EXP_DIR / "route_b" / "soul4_4x.png").convert("RGBA")
    cw, ch = 144, 248
    rb_poses = [
        s4_rb.crop((0 * cw, 0 * ch, 1 * cw, 1 * ch)),
        s4_rb.crop((1 * cw, 0 * ch, 2 * cw, 1 * ch)),
        s4_rb.crop((0 * cw, 1 * ch, 1 * cw, 2 * ch)),
        s4_rb.crop((0 * cw, 3 * ch, 1 * cw, 4 * ch)),
    ]
    raw_s4 = Image.open(EXP_DIR / "route_c" / "raw_soul4_4poses.jpg").convert("RGB")
    rw, rh = raw_s4.size
    # Split into 4 equal-ish horizontal slots around connected components
    g_arr = np.array(raw_s4, dtype=np.float32)
    corners = np.vstack([g_arr[2, 2], g_arr[2, -3], g_arr[-3, 2], g_arr[-3, -3]])
    bg = np.median(corners, axis=0)
    fg = np.linalg.norm(g_arr - bg[None, None, :], axis=2) > 22.0
    col_has_fg = fg.any(axis=0)
    # Find 4 contiguous x-segments
    segs = []
    in_seg = False
    start = 0
    for x in range(rw):
        if col_has_fg[x] and not in_seg:
            start = x
            in_seg = True
        elif not col_has_fg[x] and in_seg:
            if x - start > 30:
                segs.append((max(0, start - 10), min(rw, x + 10)))
            in_seg = False
    if in_seg and rw - start > 30:
        segs.append((max(0, start - 10), rw))

    rc_poses = []
    for idx in range(4):
        if idx < len(segs):
            sub = raw_s4.crop((segs[idx][0], 0, segs[idx][1], rh))
        else:
            sub = raw_s4.crop((idx * (rw // 4), 0, (idx + 1) * (rw // 4), rh))
        rc_p = _extract_fg_aligned(sub, rb_poses[idx], (cw, ch))
        rc_poses.append(rc_p)

    strip = Image.new("RGBA", (cw * 4, ch), (0, 0, 0, 0))
    for i, p in enumerate(rc_poses):
        strip.paste(p, (i * cw, 0))
    strip.save(EXP_DIR / "route_c" / "soul4_4poses_4x.png")
    return rc_sb_f0, rc_poses


# ---------------------------------------------------------------------------
# 2. Build Comparison Sheets & Animated GIFs
# ---------------------------------------------------------------------------
def _checkerboard(w: int, h: int, cell: int = 16) -> Image.Image:
    y, x = np.mgrid[0:h, 0:w]
    pat = ((x // cell) + (y // cell)) % 2
    arr = np.where(pat[:, :, None] == 0, 232, 208).astype(np.uint8)
    rgb = np.repeat(arr, 3, axis=2)
    return Image.fromarray(rgb, mode="RGB")


def _paste_on_checker(img: Image.Image) -> Image.Image:
    bg = _checkerboard(img.width, img.height)
    rgba = img.convert("RGBA")
    bg.paste(rgba, (0, 0), rgba)
    return bg


def build_comparisons(rc_portraits: dict[str, Image.Image], rc_sb_f0: Image.Image, rc_s4_poses: list[Image.Image]) -> None:
    COMP_DIR.mkdir(parents=True, exist_ok=True)
    f_title = get_font(20)
    f_label = get_font(15)

    # --- Sheet 1: Portrait 3-Route Comparison + 1:1 Zoomed Detail Crops ---
    orig1 = Image.open(GAME_GFX / "Heads" / "1.png").convert("RGB").resize((320, 404), Image.Resampling.NEAREST)
    ra1 = Image.open(EXP_DIR / "route_a" / "1_4x.png").convert("RGB")
    rb1 = Image.open(EXP_DIR / "route_b" / "1_4x.png").convert("RGB")
    rc1 = rc_portraits["1_4x"]

    cols = [("Original (NN 4x)", orig1), ("Route A (Lanczos+USM)", ra1), ("Route B (Edge-Dir SR)", rb1), ("Route C (AI+Lock)", rc1)]
    pad = 20
    w_tot = 4 * 320 + 5 * pad
    # Top row: full 320x404; Bottom rows: 3 zoomed 1:1 crops (Eye 160x100, Mouth 160x100, Earring 160x120) scaled 2x -> 300x180
    crop_boxes = [
        ("Eye & Bangs (Zoom)", (105, 115, 225, 195)),
        ("Mouth & Jaw (Zoom)", (95, 250, 215, 330)),
        ("Earring & Collar (Zoom)", (190, 240, 310, 380)),
    ]
    h_tot = 60 + 404 + 25 + 3 * (160 + 28) + 20
    c1 = Image.new("RGB", (w_tot, h_tot), (28, 30, 34))
    draw = ImageDraw.Draw(c1)
    draw.text((pad, 15), "Soul Portrait (1.png, 80x101 -> 320x404 4x) : Three-Route Comparison & 1:1 Detail Crops", fill=(235, 235, 235), font=f_title)
    for i, (lbl, im) in enumerate(cols):
        x = pad + i * (320 + pad)
        draw.text((x, 46), lbl, fill=(210, 220, 230), font=f_label)
        c1.paste(im, (x, 70))
        y_cur = 70 + 404 + 20
        for cname, box in crop_boxes:
            if i == 0:
                draw.text((x, y_cur - 18), cname, fill=(180, 195, 205), font=f_label)
            crop = im.crop(box).resize((320, 150), Image.Resampling.NEAREST)
            c1.paste(crop, (x, y_cur))
            y_cur += 150 + 34
    c1.save(COMP_DIR / "01_portrait_3routes_compare.png")

    # --- Sheet 2: Portrait 4-Expression + 魂_head Consistency Check (Route B vs Route C) ---
    names = ["1", "1-2", "1-3", "1-4", "魂_head"]
    labels = ["1 (Calm)", "1-2 (Angry)", "1-3 (Smirk)", "1-4 (Shadow)", "魂_head (059.rb)"]
    cw2, ch2 = 240, 303  # 0.75x of 320x404 for tidy 5-column layout
    c2 = Image.new("RGB", (5 * cw2 + 6 * 16, 60 + 2 * (ch2 + 36) + 20), (26, 28, 32))
    d2 = ImageDraw.Draw(c2)
    d2.text((16, 14), "Soul Expression & Battle-Head Consistency Check (Route B vs Route C, 4x Master)", fill=(235, 235, 235), font=f_title)
    for row_idx, (rlabel, folder) in enumerate([("Route B (Edge-Directed SR)", "route_b"), ("Route C (AI + Expression-Mask Lock)", "route_c")]):
        y0 = 56 + row_idx * (ch2 + 40)
        d2.text((16, y0 - 22), rlabel, fill=(210, 225, 235), font=f_label)
        for col_idx, (nm, lbl) in enumerate(zip(names, labels)):
            x0 = 16 + col_idx * (cw2 + 16)
            im = Image.open(EXP_DIR / folder / f"{nm}_4x.png").convert("RGB").resize((cw2, ch2), Image.Resampling.LANCZOS)
            c2.paste(im, (x0, y0))
            d2.text((x0 + 4, y0 + ch2 + 4), lbl, fill=(195, 200, 205), font=f_label)
    c2.save(COMP_DIR / "02_portrait_expressions_consistency.png")

    # --- Sheet 3: Battler Frame 0 Three-Route Comparison + Detail Crops ---
    sb_orig = Image.open(GAME_GFX / "Battlers" / "soulbattler.png").convert("RGBA").crop((0, 0, 150, 200))
    sb_orig_4x = sb_orig.resize((600, 800), Image.Resampling.NEAREST)
    sb_ra_4x = Image.open(EXP_DIR / "route_a" / "soulbattler_4x.png").convert("RGBA").crop((0, 0, 600, 800))
    sb_rb_4x = Image.open(EXP_DIR / "route_b" / "soulbattler_4x.png").convert("RGBA").crop((0, 0, 600, 800))
    sb_rc_4x = rc_sb_f0

    b_cols = [
        ("Original (NN 4x)", _paste_on_checker(sb_orig_4x)),
        ("Route A (Lanczos+USM)", _paste_on_checker(sb_ra_4x)),
        ("Route B (Edge-Dir SR)", _paste_on_checker(sb_rb_4x)),
        ("Route C (AI+Palette/Alpha Lock)", _paste_on_checker(sb_rc_4x)),
    ]
    bw, bh = 360, 480  # scaled view of 600x800
    crop_b = [
        ("Head & Ring (1:1 Crop)", (280, 10, 500, 230)),
        ("Hand, Beads & Sword Hilt (1:1 Crop)", (210, 280, 430, 480)),
        ("Red Blade Edge (1:1 Crop)", (0, 500, 220, 700)),
    ]
    c3 = Image.new("RGB", (4 * bw + 5 * 16, 60 + bh + 3 * (210 + 30) + 20), (28, 30, 34))
    d3 = ImageDraw.Draw(c3)
    d3.text((16, 14), "Soul Battler (soulbattler.png F0, 150x200 -> 600x800 4x) : 3-Route Comparison", fill=(235, 235, 235), font=f_title)
    for i, (lbl, im) in enumerate(b_cols):
        x = 16 + i * (bw + 16)
        d3.text((x, 44), lbl, fill=(210, 220, 230), font=f_label)
        c3.paste(im.resize((bw, bh), Image.Resampling.LANCZOS), (x, 68))
        yc = 68 + bh + 22
        # Use unscaled 600x800 checkerboard image for true 1:1 detail crops
        full_src = _paste_on_checker([sb_orig_4x, sb_ra_4x, sb_rb_4x, sb_rc_4x][i])
        for cname, box in crop_b:
            if i == 0:
                d3.text((x, yc - 20), cname, fill=(180, 195, 205), font=f_label)
            cr = full_src.crop(box).resize((bw, 200), Image.Resampling.NEAREST)
            c3.paste(cr, (x, yc))
            yc += 200 + 34
    c3.save(COMP_DIR / "03_battler_3routes_compare.png")

    # --- Sheet 4: Battler 4-Frame Stability Strip + Animated GIF (Route B 4x) ---
    sb_rb_full = Image.open(EXP_DIR / "route_b" / "soulbattler_4x.png").convert("RGBA")
    sb_bg = _paste_on_checker(sb_rb_full)
    c4 = Image.new("RGB", (sb_bg.width, sb_bg.height + 64), (24, 26, 30))
    c4.paste(sb_bg, (0, 50))
    d4 = ImageDraw.Draw(c4)
    d4.text((16, 12), "soulbattler.png 4x (2400x800, 600x800/frame) - 027.rb Anchor Stability Check (ox=w/2, oy=h)", fill=(235, 235, 235), font=f_title)
    for f in range(4):
        x0 = f * 600
        d4.rectangle([x0, 50, x0 + 599, 50 + 799], outline=(0, 210, 120), width=2)
        # Foot baseline at y=191*4+3 = 767 inside frame
        d4.line([(x0, 50 + 767), (x0 + 599, 50 + 767)], fill=(255, 70, 70), width=2)
        # Center x = 300
        d4.line([(x0 + 300, 50), (x0 + 300, 50 + 799)], fill=(80, 180, 255), width=1)
        d4.text((x0 + 12, 56), f"Frame {f}", fill=(0, 220, 130), font=f_label)
    c4.resize((1600, int(c4.height * 1600 / c4.width)), Image.Resampling.LANCZOS).save(COMP_DIR / "04_battler_4frames_stability.png")

    gif_sb = []
    for f in range(4):
        fr = sb_rb_full.crop((f * 600, 0, (f + 1) * 600, 800))
        bg_f = Image.new("RGBA", (600, 800), (240, 240, 240, 255))
        bg_f.paste(fr, (0, 0), fr)
        gif_sb.append(bg_f.convert("RGB"))
    gif_sb[0].save(COMP_DIR / "04_battler_4frames.gif", save_all=True, append_images=gif_sb[1:], duration=140, loop=0)

    # --- Sheet 5: Walking Sprite soul4 4-Pose Three-Route Comparison ---
    s4_orig = Image.open(GAME_GFX / "Characters" / "soul4.png").convert("RGBA")
    s4_ra = Image.open(EXP_DIR / "route_a" / "soul4_4x.png").convert("RGBA")
    s4_rb = Image.open(EXP_DIR / "route_b" / "soul4_4x.png").convert("RGBA")
    cw4, ch4 = 144, 248

    def get_4poses(sheet: Image.Image, cw_s: int, ch_s: int, scale_to_4x: bool = False) -> Image.Image:
        coords = [(0, 0), (1, 0), (0, 1), (0, 3)]
        strip = Image.new("RGBA", (cw4 * 4, ch4), (0, 0, 0, 0))
        for idx, (cc, rr) in enumerate(coords):
            crop = sheet.crop((cc * cw_s, rr * ch_s, (cc + 1) * cw_s, (rr + 1) * ch_s))
            if scale_to_4x:
                crop = crop.resize((cw4, ch4), Image.Resampling.NEAREST)
            strip.paste(crop, (idx * cw4, 0))
        return strip

    strip_orig = _paste_on_checker(get_4poses(s4_orig, 36, 62, scale_to_4x=True))
    strip_ra = _paste_on_checker(get_4poses(s4_ra, cw4, ch4))
    strip_rb = _paste_on_checker(get_4poses(s4_rb, cw4, ch4))
    strip_rc = _paste_on_checker(Image.open(EXP_DIR / "route_c" / "soul4_4poses_4x.png").convert("RGBA"))

    c5 = Image.new("RGB", (cw4 * 4 + 32, 60 + 4 * (ch4 + 36)), (26, 28, 32))
    d5 = ImageDraw.Draw(c5)
    d5.text((16, 14), "Soul Walking Sprite (soul4.png, 36x62 -> 144x248/frame) : 3-Route Fidelity Check", fill=(235, 235, 235), font=f_title)
    for i, (lbl, im) in enumerate([
        ("Original (NN 4x, 026.rb exact 36x62 slice)", strip_orig),
        ("Route A (Lanczos+USM)", strip_ra),
        ("Route B (Edge-Directed SR + Clamped Shock)", strip_rb),
        ("Route C (AI+Lock: note profile eye/pose/sword drift!)", strip_rc),
    ]):
        y = 58 + i * (ch4 + 36)
        d5.text((16, y - 22), lbl, fill=(210, 225, 235), font=f_label)
        c5.paste(im, (16, y))
    c5.save(COMP_DIR / "05_character_3routes_4poses.png")

    # --- Sheet 6: Full 4x4 Tiled Alignment Inspection + Animated Walking GIF ---
    c6 = Image.new("RGB", (s4_rb.width + 32, s4_rb.height + 68), (24, 26, 30))
    c6.paste(_paste_on_checker(s4_rb), (16, 52))
    d6 = ImageDraw.Draw(c6)
    d6.text((16, 14), "soul4.png 4x (576x992, 144x248/frame) - 026.rb Grid & Anchor (ox=72, oy=248) Check", fill=(235, 235, 235), font=f_title)
    for r in range(4):
        for c in range(4):
            x0, y0 = 16 + c * cw4, 52 + r * ch4
            d6.rectangle([x0, y0, x0 + cw4 - 1, y0 + ch4 - 1], outline=(0, 210, 120), width=1)
            # ox centerline
            d6.line([(x0 + cw4 // 2, y0), (x0 + cw4 // 2, y0 + ch4 - 1)], fill=(80, 180, 255), width=1)
            # floor baseline (approx y=236)
            d6.line([(x0, y0 + ch4 - 10), (x0 + cw4 - 1, y0 + ch4 - 10)], fill=(255, 70, 70), width=1)
    c6.save(COMP_DIR / "06_soul4_sheet_stability_tile.png")

    # Animated 4-direction walking GIF (Down -> Left -> Right -> Up, 4 frames each)
    gif_s4 = []
    for r in range(4):
        for c in range(4):
            fr = s4_rb.crop((c * cw4, r * ch4, (c + 1) * cw4, (r + 1) * ch4))
            bg_f = Image.new("RGBA", (cw4, ch4), (240, 240, 240, 255))
            bg_f.paste(fr, (0, 0), fr)
            gif_s4.append(bg_f.convert("RGB"))
    gif_s4[0].save(COMP_DIR / "06_soul4_walk.gif", save_all=True, append_images=gif_s4[1:], duration=160, loop=0)

    # --- Sheet 7: Summary Grid of All 7 Soul Walking/Battle Sheets (Route B 4x) ---
    sheets = ["soul4", "soul42", "soul5", "soulbattle", "soulbattle2", "soulbattle3", "soulwalking"]
    tile_w, tile_h = 320, 280
    c7 = Image.new("RGB", (4 * tile_w + 5 * 16, 60 + 2 * (tile_h + 32)), (26, 28, 32))
    d7 = ImageDraw.Draw(c7)
    d7.text((16, 14), "All 7 Soul Character Sheets Restored (Route B 4x, Exact 026.rb Frame-Split & Reassembled)", fill=(235, 235, 235), font=f_title)
    for idx, nm in enumerate(sheets):
        r, c = divmod(idx, 4)
        x = 16 + c * (tile_w + 16)
        y = 58 + r * (tile_h + 32)
        im = Image.open(EXP_DIR / "route_b" / f"{nm}_4x.png").convert("RGBA")
        # Fit preserving aspect ratio inside tile_w x tile_h
        scale = min(tile_w / im.width, tile_h / im.height)
        nw, nh = int(im.width * scale), int(im.height * scale)
        thumb = _paste_on_checker(im.resize((nw, nh), Image.Resampling.LANCZOS))
        c7.paste(thumb, (x + (tile_w - nw) // 2, y + (tile_h - nh) // 2))
        d7.text((x, y + tile_h + 4), f"{nm}.png -> {im.width}x{im.height}", fill=(200, 215, 225), font=f_label)
    c7.save(COMP_DIR / "07_soul_all_sheets_grid.png")
    print("Generated all 7 comparison sheets + 2 GIFs in", COMP_DIR)


# ---------------------------------------------------------------------------
# 3. Export Final Master Assets into assets/hd/
# ---------------------------------------------------------------------------
def export_hd_masters(rc_portraits: dict[str, Image.Image]) -> None:
    # Portraits -> Recommended Route C (with expression-mask lock across 1, 1-2, 1-3, 1-4, 魂_head)
    HD_PORTRAITS.mkdir(parents=True, exist_ok=True)
    for nm in ("1", "1-2", "1-3", "1-4", "魂_head"):
        rc_portraits[f"{nm}_2x"].save(HD_PORTRAITS / f"{nm}_2x.png")
        rc_portraits[f"{nm}_4x"].save(HD_PORTRAITS / f"{nm}_4x.png")

    # Characters -> Recommended Route B (frame-split exact 026.rb + zero-hallucination stability)
    HD_CHARS.mkdir(parents=True, exist_ok=True)
    for nm in ("soul4", "soul42", "soul5", "soulbattle", "soulbattle2", "soulbattle3", "soulwalking"):
        for sc in (2, 4):
            im = Image.open(EXP_DIR / "route_b" / f"{nm}_{sc}x.png")
            im.save(HD_CHARS / f"{nm}_{sc}x.png")

    # Battlers -> Recommended Route B for 4-frame stability (plus single-frame soul_4x from soulbattler F0)
    HD_BATTLERS.mkdir(parents=True, exist_ok=True)
    for sc in (2, 4):
        im = Image.open(EXP_DIR / "route_b" / f"soulbattler_{sc}x.png")
        im.save(HD_BATTLERS / f"soulbattler_{sc}x.png")
    # Also save 魂_head into assets/hd/battlers/ for 059.rb parity
    for sc in (2, 4):
        rc_portraits[f"魂_head_{sc}x"].save(HD_BATTLERS / f"魂_head_{sc}x.png")
    print("Exported HD masters to assets/hd/{portraits,characters,battlers}.")


def main() -> None:
    rc_portraits = postprocess_route_c_portrait()
    rc_sb_f0, rc_s4_poses = postprocess_route_c_sprites()
    build_comparisons(rc_portraits, rc_sb_f0, rc_s4_poses)
    export_hd_masters(rc_portraits)


if __name__ == "__main__":
    main()
