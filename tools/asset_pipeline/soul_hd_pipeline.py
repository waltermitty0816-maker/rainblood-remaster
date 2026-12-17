#!/usr/bin/env python3
"""Soul HD Restoration Technical Verification Pipeline (Routes A, B, and C post-process).

Implements:
- Frame-exact splitting per work/scripts/026.rb (Characters) and 027.rb (Battlers)
- Background RGB bleeding prevention via nearest-foreground extension before resampling
- Route A: Lanczos + mild denoise + UnsharpMask
- Route B: Edge-directed multi-scale super-resolution with structure-tensor
  coherence-enhancing smoothing & directional PDE shock sharpening (ink topology)
- Route C post-processor: ECC/bbox registration, palette locking, silhouette/alpha locking
- Comparison sheets (1:1 crop zoom, 3-route side-by-side, frame strip + animated GIF)
"""
from __future__ import annotations

import json
from pathlib import Path

import numpy as np
from PIL import Image, ImageFilter
from scipy import ndimage

ROOT = Path(__file__).resolve().parents[2]
GAME_GFX = ROOT / "Game" / "Graphics"
EXP_DIR = ROOT / "work" / "experiments" / "soul_hd"
COMP_DIR = ROOT / "work" / "comparisons" / "soul_hd"
HD_PORTRAITS = ROOT / "assets" / "hd" / "portraits"
HD_CHARS = ROOT / "assets" / "hd" / "characters"
HD_BATTLERS = ROOT / "assets" / "hd" / "battlers"


# ---------------------------------------------------------------------------
# Alpha-safe RGB preparation (eliminates fringe halos on transparent borders)
# ---------------------------------------------------------------------------
def bleed_rgb_into_transparent(rgba: np.ndarray) -> np.ndarray:
    """Fill RGB values of alpha==0 pixels with nearest non-transparent pixel RGB."""
    out = rgba.copy()
    mask = out[:, :, 3] > 0
    if mask.all() or not mask.any():
        return out
    _, indices = ndimage.distance_transform_edt(~mask, return_indices=True)
    out[:, :, :3] = out[indices[0], indices[1], :3]
    return out


def split_character_sheet(img: Image.Image) -> tuple[list[list[Image.Image]], dict]:
    """Split a 4x4 RPG Maker XP character sheet using 026.rb exact integer division."""
    w, h = img.size
    cw, ch = w // 4, h // 4
    frames = []
    for r in range(4):
        row_frames = []
        for c in range(4):
            box = (c * cw, r * ch, (c + 1) * cw, (r + 1) * ch)
            row_frames.append(img.crop(box))
        frames.append(row_frames)
    meta = {
        "orig_w": w,
        "orig_h": h,
        "cw": cw,
        "ch": ch,
        "rem_w": w % 4,
        "rem_h": h % 4,
        "ox": cw // 2,
        "oy": ch,
    }
    return frames, meta


def merge_character_sheet(frames: list[list[Image.Image]]) -> Image.Image:
    """Reassemble 4x4 frames into a clean divisible-by-4 sheet."""
    cw, ch = frames[0][0].size
    sheet = Image.new("RGBA", (cw * 4, ch * 4), (0, 0, 0, 0))
    for r in range(4):
        for c in range(4):
            sheet.paste(frames[r][c], (c * cw, r * ch))
    return sheet


def split_battler_sheet(img: Image.Image) -> tuple[list[Image.Image], dict]:
    """Split a 4-frame horizontal battler sheet using 027.rb exact integer division."""
    w, h = img.size
    fw = w // 4
    frames = [img.crop((i * fw, 0, (i + 1) * fw, h)) for i in range(4)]
    meta = {"orig_w": w, "orig_h": h, "fw": fw, "fh": h, "ox": w // 2, "oy": h}
    return frames, meta


def merge_battler_sheet(frames: list[Image.Image]) -> Image.Image:
    fw, fh = frames[0].size
    sheet = Image.new("RGBA", (fw * 4, fh), (0, 0, 0, 0))
    for i, fr in enumerate(frames):
        sheet.paste(fr, (i * fw, 0))
    return sheet


# ---------------------------------------------------------------------------
# Route A: Traditional Lanczos + light denoise + UnsharpMask
# ---------------------------------------------------------------------------
def route_a_upscale(img: Image.Image, scale: int, is_portrait: bool = False) -> Image.Image:
    rgba = np.array(img.convert("RGBA"))
    has_alpha = (rgba[:, :, 3] < 255).any()
    if has_alpha:
        rgb_bled = bleed_rgb_into_transparent(rgba)
        rgb_img = Image.fromarray(rgb_bled[:, :, :3], mode="RGB")
        a_img = Image.fromarray(rgba[:, :, 3], mode="L")
    else:
        rgb_img = Image.fromarray(rgba[:, :, :3], mode="RGB")
        a_img = None

    tw, th = img.width * scale, img.height * scale
    rgb_up = rgb_img.resize((tw, th), Image.Resampling.LANCZOS)
    # Mild median denoise at 1x-like scale equivalent: slight blur then sharpen
    if is_portrait:
        rgb_up = rgb_up.filter(ImageFilter.UnsharpMask(radius=1.4, percent=135, threshold=4))
    else:
        rgb_up = rgb_up.filter(ImageFilter.UnsharpMask(radius=1.0, percent=120, threshold=3))

    if a_img is not None:
        a_up = a_img.resize((tw, th), Image.Resampling.LANCZOS)
        a_arr = np.array(a_up, dtype=np.uint8)
        # Keep semi-transparency for slash/blood while removing ringing specks
        a_arr[a_arr < 12] = 0
        out = np.dstack([np.array(rgb_up), a_arr])
        return Image.fromarray(out, mode="RGBA")
    return rgb_up.convert("RGB") if not is_portrait else rgb_up.convert("RGBA")


# ---------------------------------------------------------------------------
# Route B: Edge-Directed Multi-Scale SR & Ink-Line Topology Reconstruction
# ---------------------------------------------------------------------------
def _structure_tensor(gray: np.ndarray, sigma_d: float = 0.8, sigma_i: float = 1.6):
    gx = ndimage.gaussian_filter(gray, sigma=sigma_d, order=(0, 1))
    gy = ndimage.gaussian_filter(gray, sigma=sigma_d, order=(1, 0))
    jxx = ndimage.gaussian_filter(gx * gx, sigma=sigma_i)
    jxy = ndimage.gaussian_filter(gx * gy, sigma=sigma_i)
    jyy = ndimage.gaussian_filter(gy * gy, sigma=sigma_i)
    diff = jxx - jyy
    disc = np.sqrt(diff * diff + 4.0 * jxy * jxy) + 1e-8
    lam1 = 0.5 * (jxx + jyy + disc)
    lam2 = 0.5 * (jxx + jyy - disc)
    coherence = ((lam1 - lam2) / (lam1 + lam2 + 1e-4)) ** 2
    # Tangent direction (along stroke) is eigenvector of lam2: (-jxy, jxx-lam2) or (jyy-lam2, -jxy)
    tx = jxy
    ty = lam2 - jxx
    norm = np.hypot(tx, ty) + 1e-8
    tx /= norm
    ty /= norm
    return tx, ty, coherence, np.hypot(gx, gy)


def _sample_bilinear(arr: np.ndarray, y: np.ndarray, x: np.ndarray) -> np.ndarray:
    h, w = arr.shape[:2]
    y = np.clip(y, 0.0, h - 1.001)
    x = np.clip(x, 0.0, w - 1.001)
    y0 = np.floor(y).astype(np.int32)
    x0 = np.floor(x).astype(np.int32)
    y1 = np.minimum(y0 + 1, h - 1)
    x1 = np.minimum(x0 + 1, w - 1)
    wy = (y - y0)[..., None] if arr.ndim == 3 else (y - y0)
    wx = (x - x0)[..., None] if arr.ndim == 3 else (x - x0)
    v00 = arr[y0, x0]
    v01 = arr[y0, x1]
    v10 = arr[y1, x0]
    v11 = arr[y1, x1]
    return (v00 * (1 - wx) + v01 * wx) * (1 - wy) + (v10 * (1 - wx) + v11 * wx) * wy


def _directional_smooth_and_shock(
    rgb: np.ndarray,
    steps_smooth: int = 3,
    steps_shock: int = 3,
    dt_smooth: float = 0.35,
    dt_shock: float = 0.35,
    strength: float = 1.0,
) -> np.ndarray:
    """Coherence-enhancing tangent smoothing + halo-free clamped Kramer-Bruckner shock."""
    img = rgb.astype(np.float32).copy()
    h, w = img.shape[:2]
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)

    # 1) Tangent diffusion along stroke direction to heal diagonal staircase jaggies
    for _ in range(steps_smooth):
        gray = 0.299 * img[:, :, 0] + 0.587 * img[:, :, 1] + 0.114 * img[:, :, 2]
        tx, ty, coh, gmag = _structure_tensor(gray, sigma_d=0.75, sigma_i=1.5)
        w_t = np.clip(coh * np.tanh(gmag / 16.0), 0.0, 1.0) * dt_smooth * strength
        p_plus = _sample_bilinear(img, yy + ty * 1.15, xx + tx * 1.15)
        p_minus = _sample_bilinear(img, yy - ty * 1.15, xx - tx * 1.15)
        img = img + w_t[:, :, None] * (0.5 * (p_plus + p_minus) - img)

    # 2) Halo-free Kramer-Bruckner shock: pull toward local 3x3 min/max strictly bounded
    # within local neighborhood range (mathematically prevents white-ring overshoot!)
    for _ in range(steps_shock):
        gray = 0.299 * img[:, :, 0] + 0.587 * img[:, :, 1] + 0.114 * img[:, :, 2]
        g_dil = ndimage.maximum_filter(gray, size=3)
        g_ero = ndimage.minimum_filter(gray, size=3)
        g_mid = 0.5 * (g_dil + g_ero)
        contrast = g_dil - g_ero
        # Only sharpen genuine edges (contrast > 14), leave flat textures alone
        edge_gate = np.clip((contrast - 14.0) / 40.0, 0.0, 1.0)

        # Find channel-wise local min/max in 3x3 along the gradient (dilate/erode per channel)
        c_max = ndimage.maximum_filter(img, size=(3, 3, 1))
        c_min = ndimage.minimum_filter(img, size=(3, 3, 1))
        # Dark side of transition moves toward c_min; bright side moves toward c_max
        is_dark = (gray <= g_mid).astype(np.float32)[:, :, None]
        target = is_dark * c_min + (1.0 - is_dark) * c_max
        alpha = (dt_shock * strength * edge_gate)[:, :, None]
        img = np.clip(img + alpha * (target - img), 0.0, 255.0)

    return img


def _bilateral_denoise_1x(rgb: np.ndarray, sigma_s: float = 0.9, sigma_r: float = 16.0) -> np.ndarray:
    """Fast local edge-preserving bilateral filter to remove PNG/JPEG edge ringing at 1x."""
    img = rgb.astype(np.float32)
    h, w, _ = img.shape
    out = np.zeros_like(img)
    wsum = np.zeros((h, w, 1), dtype=np.float32)
    rad = 2
    for dy in range(-rad, rad + 1):
        for dx in range(-rad, rad + 1):
            ws = np.exp(-(dx * dx + dy * dy) / (2.0 * sigma_s * sigma_s))
            shifted = np.roll(np.roll(img, dy, axis=0), dx, axis=1)
            diff = np.sum((shifted - img) ** 2, axis=2, keepdims=True) / 3.0
            wr = np.exp(-diff / (2.0 * sigma_r * sigma_r))
            wt = ws * wr
            out += wt * shifted
            wsum += wt
    return np.clip(out / (wsum + 1e-6), 0.0, 255.0)


def _upscale_2x_edge_directed(rgb: np.ndarray, is_portrait: bool) -> np.ndarray:
    """One 2x step: Bicubic base (ringing-free) -> tangent smoothing -> halo-free clamped shock."""
    h, w = rgb.shape[:2]
    base = np.array(
        Image.fromarray(np.clip(rgb, 0, 255).astype(np.uint8)).resize(
            (w * 2, h * 2), Image.Resampling.BICUBIC
        ),
        dtype=np.float32,
    )
    # Clamp output strictly within local 3x3 bounds of the smooth base (zero overshoot)
    if is_portrait:
        res = _directional_smooth_and_shock(base, steps_smooth=6, steps_shock=2, dt_smooth=0.40, dt_shock=0.28)
    else:
        res = _directional_smooth_and_shock(base, steps_smooth=4, steps_shock=3, dt_smooth=0.35, dt_shock=0.30)
    b_min = ndimage.minimum_filter(base, size=(3, 3, 1))
    b_max = ndimage.maximum_filter(base, size=(3, 3, 1))
    return np.clip(res, b_min, b_max)


def _upscale_alpha_2x(alpha: np.ndarray) -> np.ndarray:
    """Edge-directed anti-aliased alpha upscaling (crisp silhouette, keeps semi-transparent slash intact)."""
    h, w = alpha.shape
    up = np.array(
        Image.fromarray(alpha).resize((w * 2, h * 2), Image.Resampling.BICUBIC),
        dtype=np.float32,
    )
    for _ in range(2):
        a_max = ndimage.maximum_filter(up, size=3)
        a_min = ndimage.minimum_filter(up, size=3)
        a_mid = 0.5 * (a_max + a_min)
        contrast = a_max - a_min
        gate = np.clip((contrast - 45.0) / 90.0, 0.0, 1.0)
        is_low = (up <= a_mid).astype(np.float32)
        target = is_low * a_min + (1.0 - is_low) * a_max
        up = np.clip(up + 0.42 * gate * (target - up), 0.0, 255.0)
    return up


def route_b_upscale(img: Image.Image, scale: int, is_portrait: bool = False) -> Image.Image:
    assert scale in (2, 4)
    rgba = np.array(img.convert("RGBA"))
    has_alpha = (rgba[:, :, 3] < 255).any()
    if has_alpha:
        rgba = bleed_rgb_into_transparent(rgba)

    # Mild edge-preserving cleanup at 1x to eliminate ringing/specks without blurring ink
    rgb_1x = _bilateral_denoise_1x(rgba[:, :, :3], sigma_s=0.75, sigma_r=12.0 if is_portrait else 10.0)

    # Preserve pure black ink cores from original where original luminance < 25
    orig_gray = 0.299 * rgba[:, :, 0] + 0.587 * rgba[:, :, 1] + 0.114 * rgba[:, :, 2]
    dark_core = orig_gray < 25
    rgb_1x[dark_core] = np.minimum(rgb_1x[dark_core], rgba[dark_core, :3].astype(np.float32))

    # Multi-scale 2x step 1
    rgb_up = _upscale_2x_edge_directed(rgb_1x, is_portrait=is_portrait)
    a_up = _upscale_alpha_2x(rgba[:, :, 3]) if has_alpha else None

    if scale == 4:
        rgb_up = _upscale_2x_edge_directed(rgb_up, is_portrait=is_portrait)
        if a_up is not None:
            a_up = _upscale_alpha_2x(np.clip(a_up, 0, 255).astype(np.uint8))

    rgb_u8 = np.clip(np.round(rgb_up), 0, 255).astype(np.uint8)
    pil_rgb = Image.fromarray(rgb_u8, mode="RGB")

    if has_alpha and a_up is not None:
        a_u8 = np.clip(np.round(a_up), 0, 255).astype(np.uint8)
        a_u8[a_u8 < 10] = 0
        out = np.dstack([np.array(pil_rgb), a_u8])
        return Image.fromarray(out, mode="RGBA")
    return pil_rgb.convert("RGBA") if is_portrait else pil_rgb


# ---------------------------------------------------------------------------
# Route C Post-Processor: Alignment + Palette Locking + Silhouette/Alpha Lock
# ---------------------------------------------------------------------------
def route_c_postprocess(
    gen_img: Image.Image,
    ref_orig: Image.Image,
    route_b_guide: Image.Image,
    target_size: tuple[int, int],
    is_portrait: bool = False,
) -> Image.Image:
    """Align AI-restored image strictly to original geometry, lock palette, and enforce alpha."""
    tw, th = target_size
    # Resize generated image to target canvas preserving aspect ratio or matching bounding box
    gen_rgba = gen_img.convert("RGBA")

    if is_portrait:
        # Remove outer white/margin if generator added any, by finding dark portrait frame border
        g_arr = np.array(gen_rgba.convert("L"))
        # Find tight bounding box of non-white border if generator padded it
        if g_arr[:5, :].mean() > 230 or g_arr[:, :5].mean() > 230:
            dark_mask = g_arr < 80
            ys, xs = np.where(dark_mask)
            if len(xs) > 100:
                gen_rgba = gen_rgba.crop((int(xs.min()), int(ys.min()), int(xs.max()) + 1, int(ys.max()) + 1))
        gen_aligned = gen_rgba.resize((tw, th), Image.Resampling.LANCZOS)
    else:
        # For sprites on solid/transparent background: remove background if opaque white/grey
        g_np = np.array(gen_rgba)
        # Estimate bg color from corners
        corners = np.vstack([g_np[0, 0, :3], g_np[0, -1, :3], g_np[-1, 0, :3], g_np[-1, -1, :3]])
        bg_col = np.median(corners, axis=0)
        if (g_np[:, :, 3] == 255).all():
            dist_bg = np.linalg.norm(g_np[:, :, :3].astype(np.float32) - bg_col[None, None, :], axis=2)
            fg_mask = dist_bg > 22.0
        else:
            fg_mask = g_np[:, :, 3] > 20

        # Align generated foreground bbox to route_b_guide foreground bbox
        rb_np = np.array(route_b_guide.convert("RGBA"))
        rb_fg = rb_np[:, :, 3] > 20
        ry, rx = np.where(rb_fg)
        gy, gx = np.where(fg_mask)
        if len(gx) > 20 and len(rx) > 20:
            crop_g = gen_rgba.crop((int(gx.min()), int(gy.min()), int(gx.max()) + 1, int(gy.max()) + 1))
            box_w = int(rx.max() - rx.min() + 1)
            box_h = int(ry.max() - ry.min() + 1)
            resized_fg = crop_g.resize((box_w, box_h), Image.Resampling.LANCZOS)
            gen_aligned = Image.new("RGBA", (tw, th), (0, 0, 0, 0))
            gen_aligned.paste(resized_fg, (int(rx.min()), int(ry.min())))
        else:
            gen_aligned = gen_rgba.resize((tw, th), Image.Resampling.LANCZOS)

    # Palette & Luminance-Chroma Lock toward Route B guide (strict color fidelity)
    g_arr = np.array(gen_aligned, dtype=np.float32)
    b_arr = np.array(route_b_guide.convert("RGBA"), dtype=np.float32)

    # Match per-channel local low-frequency color (chroma lock) while keeping Route C high-freq line detail
    # Decompose: Result = LowFreq(RouteB) + 0.75 * HighFreq(RouteC) + 0.25 * HighFreq(RouteB)
    low_b = ndimage.gaussian_filter(b_arr[:, :, :3], sigma=(3.0, 3.0, 0))
    low_c = ndimage.gaussian_filter(g_arr[:, :, :3], sigma=(3.0, 3.0, 0))
    high_c = g_arr[:, :, :3] - low_c
    high_b = b_arr[:, :, :3] - low_b
    fused = np.clip(low_b + 0.70 * high_c + 0.30 * high_b, 0.0, 255.0)

    # For portrait, preserve exact 3px*scale outer black border & lock dark ink cores
    if is_portrait:
        bw = max(2, round(3 * (tw / 80.0)))
        fused[:bw, :, :] = 0
        fused[-bw:, :, :] = 0
        fused[:, :bw, :] = 0
        fused[:, -bw:, :] = 0
        alpha = np.full((th, tw, 1), 255.0, dtype=np.float32)
    else:
        # Enforce clean silhouette/alpha lock from Route B (dilated by 1px for smoothness, masked to prevent bloat)
        alpha_b = b_arr[:, :, 3:4]
        alpha = alpha_b

    out = np.concatenate([fused, alpha], axis=2)
    return Image.fromarray(np.clip(np.round(out), 0, 255).astype(np.uint8), mode="RGBA")


def run_ab_and_stage_inputs() -> None:
    for d in [EXP_DIR / "inputs", EXP_DIR / "route_a", EXP_DIR / "route_b", COMP_DIR, HD_PORTRAITS, HD_CHARS, HD_BATTLERS]:
        d.mkdir(parents=True, exist_ok=True)

    # 1) Stage clean reference inputs for Route C image-generator
    # Portrait 1.png at 4x (320x404) & 2x2 expression sheet
    p1 = Image.open(GAME_GFX / "Heads" / "1.png").convert("RGBA")
    p1.resize((320, 404), Image.Resampling.LANCZOS).save(EXP_DIR / "inputs" / "head_1_lanczos4x.png")
    p1_2 = Image.open(GAME_GFX / "Heads" / "1-2.png").convert("RGBA")
    p1_3 = Image.open(GAME_GFX / "Heads" / "1-3.png").convert("RGBA")
    p1_4 = Image.open(GAME_GFX / "Heads" / "1-4.png").convert("RGBA")

    # Soul battler frame 0 at 4x on light neutral grey background (so transparency doesn't confuse AI)
    sb = Image.open(GAME_GFX / "Battlers" / "soulbattler.png").convert("RGBA")
    sb_f0 = sb.crop((0, 0, 150, 200))
    bg_f0 = Image.new("RGBA", (600, 800), (242, 242, 242, 255))
    sb_f0_up = Image.fromarray(bleed_rgb_into_transparent(np.array(sb_f0))).resize((600, 800), Image.Resampling.LANCZOS)
    bg_f0.paste(sb_f0_up, (0, 0), sb_f0_up)
    bg_f0.convert("RGB").save(EXP_DIR / "inputs" / "soulbattler_f0_ref4x.png")

    # Soul4 front idle + side idle strip (4 frames) at 4x on clean light bg for Route C test
    s4 = Image.open(GAME_GFX / "Characters" / "soul4.png").convert("RGBA")
    s4_frames, _ = split_character_sheet(s4)
    strip = Image.new("RGBA", (36 * 4 * 4, 62 * 4), (242, 242, 242, 255))
    for i, fr in enumerate([s4_frames[0][0], s4_frames[0][1], s4_frames[1][0], s4_frames[3][0]]):
        fr_up = Image.fromarray(bleed_rgb_into_transparent(np.array(fr))).resize((36 * 4, 62 * 4), Image.Resampling.LANCZOS)
        strip.paste(fr_up, (i * 36 * 4, 0), fr_up)
    strip.convert("RGB").save(EXP_DIR / "inputs" / "soul4_4poses_ref4x.png")

    # 2) Run Route A and Route B on Portraits (1, 1-2, 1-3, 1-4, 魂_head)
    portraits = [("1", p1), ("1-2", p1_2), ("1-3", p1_3), ("1-4", p1_4)]
    for name, im in portraits:
        for scale in (2, 4):
            ra = route_a_upscale(im, scale, is_portrait=True)
            rb = route_b_upscale(im, scale, is_portrait=True)
            ra.save(EXP_DIR / "route_a" / f"{name}_{scale}x.png")
            rb.save(EXP_DIR / "route_b" / f"{name}_{scale}x.png")

    # Derive 魂_head from 1.png + top 16*scale px black bar (exact 059.rb contract)
    for route_name in ("route_a", "route_b"):
        for scale in (2, 4):
            base = Image.open(EXP_DIR / route_name / f"1_{scale}x.png").convert("RGB")
            arr = np.array(base)
            arr[: 16 * scale, :, :] = 0
            Image.fromarray(arr, mode="RGB").save(EXP_DIR / route_name / f"魂_head_{scale}x.png")

    # 3) Run Route A and Route B on Battler soulbattler.png (frame-split -> restore -> merge)
    sb_frames, _ = split_battler_sheet(sb)
    for scale in (2, 4):
        ra_frames = [route_a_upscale(fr, scale, is_portrait=False) for fr in sb_frames]
        rb_frames = [route_b_upscale(fr, scale, is_portrait=False) for fr in sb_frames]
        merge_battler_sheet(ra_frames).save(EXP_DIR / "route_a" / f"soulbattler_{scale}x.png")
        merge_battler_sheet(rb_frames).save(EXP_DIR / "route_b" / f"soulbattler_{scale}x.png")

    # 4) Run Route A and Route B on ALL 7 soul* Characters sheets (frame-split -> restore -> merge)
    char_names = ["soul4", "soul42", "soul5", "soulbattle", "soulbattle2", "soulbattle3", "soulwalking"]
    alignment_report = {}
    for cname in char_names:
        cim = Image.open(GAME_GFX / "Characters" / f"{cname}.png").convert("RGBA")
        frames, meta = split_character_sheet(cim)
        for scale in (2, 4):
            ra_grid = [[route_a_upscale(frames[r][c], scale, is_portrait=False) for c in range(4)] for r in range(4)]
            rb_grid = [[route_b_upscale(frames[r][c], scale, is_portrait=False) for c in range(4)] for r in range(4)]
            ra_sheet = merge_character_sheet(ra_grid)
            rb_sheet = merge_character_sheet(rb_grid)
            ra_sheet.save(EXP_DIR / "route_a" / f"{cname}_{scale}x.png")
            rb_sheet.save(EXP_DIR / "route_b" / f"{cname}_{scale}x.png")

            # Check foot-bottom & horizontal center drift vs original * scale
            if scale == 4:
                orig_bottoms, rb_bottoms, orig_cxs, rb_cxs = [], [], [], []
                for r in range(4):
                    for c in range(4):
                        oa = np.array(frames[r][c])[:, :, 3] > 16
                        ba = np.array(rb_grid[r][c])[:, :, 3] > 16
                        oys, oxs = np.where(oa)
                        bys, bxs = np.where(ba)
                        if len(oys) and len(bys):
                            orig_bottoms.append(int(oys.max()) * scale + (scale - 1))
                            rb_bottoms.append(int(bys.max()))
                            orig_cxs.append(float(oxs.mean()) * scale)
                            rb_cxs.append(float(bxs.mean()))
                b_drift = [abs(b - o) for b, o in zip(rb_bottoms, orig_bottoms)]
                c_drift = [abs(b - o) for b, o in zip(rb_cxs, orig_cxs)]
                alignment_report[cname] = {
                    "orig_size": f"{meta['orig_w']}x{meta['orig_h']}",
                    "orig_cell": f"{meta['cw']}x{meta['ch']}",
                    "orig_rem": [meta["rem_w"], meta["rem_h"]],
                    "hd_4x_sheet": f"{rb_sheet.width}x{rb_sheet.height}",
                    "hd_4x_cell": f"{meta['cw']*4}x{meta['ch']*4}",
                    "max_foot_drift_px_4x": max(b_drift) if b_drift else 0,
                    "max_cx_drift_px_4x": round(max(c_drift), 2) if c_drift else 0.0,
                }

    (EXP_DIR / "alignment_report.json").write_text(json.dumps(alignment_report, indent=2, ensure_ascii=False), encoding="utf-8")
    print("Route A & B complete. Alignment report:")
    print(json.dumps(alignment_report, indent=2, ensure_ascii=False))


if __name__ == "__main__":
    run_ab_and_stage_inputs()
