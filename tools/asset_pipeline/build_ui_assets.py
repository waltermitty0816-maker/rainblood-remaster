"""Build authentic transparent wuxia ink/rice-paper/brush UI assets into assets/ui/."""
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw, ImageFilter
from scipy.ndimage import gaussian_filter

ROOT = Path(__file__).resolve().parents[2]
UI_DIR = ROOT / "assets" / "ui"
RAW_SHEET = Path(r"C:\Users\11293\.gemini\antigravity\brain\433f56c6-3c41-4c89-bf3e-501e8add856b\raw_ink_brushes_v2_1797525155891.jpg")

# v2.0 Rainblood cold-cyan ink & blood-sword palette
INK_DEEP = (12, 15, 18)       # #0C0F12
INK_BASE = (19, 24, 28)       # #13181C
INK_INKWELL = (29, 34, 38)    # #1D2226
ASH_SLATE = (44, 51, 57)      # #2C3339
ASH_CYAN = (76, 91, 93)       # #4C5B5D
ASH_MIST = (116, 123, 123)    # #747B7B
ASH_SILVER = (152, 158, 163)  # #989EA3
VERM_DARK = (115, 25, 26)     # #73191A
VERM_CORE = (174, 41, 13)     # #AE290D
VERM_BRIGHT = (200, 71, 50)   # #C84732
GOLD_MUTED = (169, 150, 107)  # #A9966B


def extract_alpha_from_white(gray: np.ndarray, lo=28.0, hi=236.0, gamma=1.1) -> np.ndarray:
    norm = np.clip((hi - gray.astype(np.float32)) / (hi - lo), 0.0, 1.0)
    return np.power(norm, gamma)


def crop_tight(alpha: np.ndarray, pad=4, thresh=0.03):
    ys, xs = np.where(alpha > thresh)
    if len(ys) == 0:
        return alpha
    y0 = max(0, int(ys.min()) - pad)
    y1 = min(alpha.shape[0], int(ys.max()) + pad + 1)
    x0 = max(0, int(xs.min()) - pad)
    x1 = min(alpha.shape[1], int(xs.max()) + pad + 1)
    return alpha[y0:y1, x0:x1]


def tint_rgba(alpha: np.ndarray, dark_rgb, light_rgb=None, max_alpha=255) -> Image.Image:
    h, w = alpha.shape
    a = np.clip(alpha * max_alpha, 0, 255).astype(np.uint8)
    out = np.zeros((h, w, 4), dtype=np.uint8)
    if light_rgb is None:
        out[..., 0], out[..., 1], out[..., 2] = dark_rgb
    else:
        t = np.clip(alpha, 0.0, 1.0)[..., None]
        c0 = np.array(light_rgb, dtype=np.float32)
        c1 = np.array(dark_rgb, dtype=np.float32)
        rgb = np.clip(c0 * (1.0 - t) + c1 * t, 0, 255).astype(np.uint8)
        out[..., :3] = rgb
    out[..., 3] = a
    return Image.fromarray(out, "RGBA")


def fbm_noise(h: int, w: int, seed=7) -> np.ndarray:
    rng = np.random.default_rng(seed)
    acc = np.zeros((h, w), dtype=np.float32)
    weights = [(24.0, 0.45), (10.0, 0.30), (4.0, 0.15), (1.4, 0.10)]
    for sigma, wt in weights:
        n = rng.normal(0.0, 1.0, (h, w)).astype(np.float32)
        sm = gaussian_filter(n, sigma=sigma, mode="wrap")
        sm = (sm - sm.min()) / (sm.max() - sm.min() + 1e-6)
        acc += sm * wt
    return (acc - acc.min()) / (acc.max() - acc.min() + 1e-6)


def make_paper_tile():
    h, w = 256, 256
    base = fbm_noise(h, w, seed=108)
    # Subtle horizontal + vertical rice paper fibers
    rng = np.random.default_rng(42)
    fib_h = gaussian_filter(rng.normal(0, 1, (h, w)).astype(np.float32), sigma=(0.55, 7.5), mode="wrap")
    fib_v = gaussian_filter(rng.normal(0, 1, (h, w)).astype(np.float32), sigma=(7.5, 0.55), mode="wrap")
    fib = (fib_h * 0.65 + fib_v * 0.35)
    fib = (fib - fib.min()) / (fib.max() - fib.min() + 1e-6)
    val = np.clip(0.65 * base + 0.35 * fib, 0.0, 1.0)
    # Subtle cold-slate tone (#13181C .. #1F252A) with low alpha for seamless overlay
    r = (17 + val * 14).astype(np.uint8)
    g = (22 + val * 16).astype(np.uint8)
    b = (26 + val * 18).astype(np.uint8)
    a = (195 + val * 42).astype(np.uint8)
    rgba = np.stack([r, g, b, a], axis=-1)
    Image.fromarray(rgba, "RGBA").save(UI_DIR / "textures" / "ink_paper_tile.png")


def make_vignette_side(cloud_alpha: np.ndarray):
    # Rotate vertical cloud to act as irregular organic right-side ink wash (300x480)
    w, h = 300, 480
    cloud_rot = np.array(
        Image.fromarray((cloud_alpha * 255).astype(np.uint8), "L")
        .transpose(Image.Transpose.ROTATE_90)
        .resize((w, h), Image.Resampling.LANCZOS)
    ).astype(np.float32) / 255.0
    xs = np.linspace(0.0, 1.0, w, dtype=np.float32)[None, :]
    ys = np.linspace(-1.0, 1.0, h, dtype=np.float32)[:, None]
    n = fbm_noise(h, w, seed=91)
    # Softly emerge from left (x=0 -> 0) toward right (x=1 -> ~0.72), irregular organic edge
    horiz = np.clip((xs - 0.08 + (n - 0.5) * 0.22) / 0.42, 0.0, 1.0)
    vert = 1.0 - 0.22 * (ys ** 4)
    alpha = np.clip(horiz * vert * (0.45 + 0.55 * cloud_rot), 0.0, 1.0)
    tint_rgba(alpha, INK_DEEP, INK_BASE, max_alpha=182).save(UI_DIR / "textures" / "ink_vignette_side.png")


def make_scroll_torn_mask():
    w, h = 320, 240
    n = fbm_noise(h, w, seed=213)
    ys, xs = np.mgrid[0:h, 0:w].astype(np.float32)
    dx = np.minimum(xs, w - 1 - xs)
    dy = np.minimum(ys, h - 1 - ys)
    edge = np.minimum(dx, dy * 1.15)
    # Irregular torn deckle edge 10..24px
    threshold = 10.0 + n * 16.0
    mask = np.clip((edge - threshold + 4.0) / 8.0, 0.0, 1.0)
    # Faint internal paper translucency variation
    mask = mask * (0.90 + 0.10 * n)
    out = np.zeros((h, w, 4), dtype=np.uint8)
    out[..., :3] = 255
    out[..., 3] = np.clip(mask * 255, 0, 255).astype(np.uint8)
    Image.fromarray(out, "RGBA").save(UI_DIR / "textures" / "scroll_torn_mask.png")


def make_portrait_ink_mask():
    w, h = 128, 128
    n = fbm_noise(h, w, seed=307)
    ys, xs = np.mgrid[0:h, 0:w].astype(np.float32)
    # Rectangular rounded/irregular edge distance (keeps face crisp, feathers outer 10-16px)
    nx = np.abs(xs - (w - 1) / 2.0) / (w / 2.0)
    ny = np.abs(ys - (h - 1) / 2.0) / (h / 2.0)
    dist = np.maximum(nx, ny) * 0.82 + np.sqrt(nx ** 2 + ny ** 2) * 0.18
    edge = dist + (n - 0.5) * 0.16
    alpha = np.clip((0.96 - edge) / 0.18, 0.0, 1.0)
    out = np.zeros((h, w, 4), dtype=np.uint8)
    out[..., :3] = 255
    out[..., 3] = np.clip(alpha * 255, 0, 255).astype(np.uint8)
    Image.fromarray(out, "RGBA").save(UI_DIR / "frames" / "portrait_ink_mask.png")


def make_dialogue_tail():
    # Curved calligraphic brush-flick ink drip tail (zero geometric triangle!)
    w, h = 28, 18
    im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    # Draw smooth curved ink brush stroke tapering to an off-center flick
    pts = [
        (4, 0), (22, 0), (17, 4), (13, 8), (11, 13), (8, 17),
        (9, 12), (8, 7), (6, 3)
    ]
    d.polygon(pts, fill=(*INK_BASE, 238))
    # Subtle cold-slate dry-brush highlight along left edge of stroke
    d.line([(6, 1), (8, 7), (9, 13), (8, 16)], fill=(*ASH_CYAN, 160), width=1)
    im.save(UI_DIR / "frames" / "dialogue_tail_ink.png")


def make_seal_tiny():
    # Weathered square vermilion Chinese stone seal (20x20, yang-wen / yin-wen hybrid)
    s = 40
    n = fbm_noise(s, s, seed=555)
    alpha = np.zeros((s, s), dtype=np.float32)
    # Outer weathered seal border (4px) + inner carved vertical blade glyph
    alpha[4:s-4, 4:s-4] = 1.0
    alpha[8:s-8, 8:s-8] = 0.0
    # Inner vertical seal character / sword stroke
    alpha[10:30, 18:22] = 1.0
    alpha[14:17, 12:28] = 1.0
    alpha[22:25, 14:26] = 1.0
    # Weathered stone pitting & chipped corners
    alpha[4:7, 4:7] = 0.0
    alpha[s-7:s-4, s-7:s-4] = 0.0
    pits = n < 0.22
    alpha[pits] *= 0.30
    im = tint_rgba(alpha, VERM_CORE, VERM_DARK, max_alpha=242)
    im = im.resize((20, 20), Image.Resampling.LANCZOS)
    im.save(UI_DIR / "symbols" / "seal_tiny.png")


def make_target_brush_mark(slash_alpha: np.ndarray):
    # Wuxia brush-blade cross + broken crescent target mark (no modern geometric ring)
    s = 96
    ring = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    sl_main = tint_rgba(slash_alpha, VERM_BRIGHT, VERM_CORE, max_alpha=245).resize((74, 11), Image.Resampling.LANCZOS)
    sl_sub = tint_rgba(slash_alpha, ASH_SILVER, VERM_DARK, max_alpha=210).resize((54, 8), Image.Resampling.LANCZOS)
    r1 = sl_main.rotate(36, expand=True, resample=Image.Resampling.BICUBIC)
    r2 = sl_sub.rotate(-52, expand=True, resample=Image.Resampling.BICUBIC)
    ring.alpha_composite(r2, ((s - r2.width) // 2 + 2, (s - r2.height) // 2))
    ring.alpha_composite(r1, ((s - r1.width) // 2, (s - r1.height) // 2))
    ring.resize((42, 42), Image.Resampling.LANCZOS).save(UI_DIR / "symbols" / "target_brush_mark.png")


def make_battle_glyphs(slash_alpha: np.ndarray):
    # 1. battle_auto_glyph.png (20x20): crossed twin brush blades
    s = 60
    sl_gold = tint_rgba(slash_alpha, GOLD_MUTED, ASH_SILVER, max_alpha=235).resize((48, 8), Image.Resampling.LANCZOS)
    a1 = sl_gold.rotate(42, expand=True, resample=Image.Resampling.BICUBIC)
    a2 = sl_gold.rotate(-42, expand=True, resample=Image.Resampling.BICUBIC)
    auto_im = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    auto_im.alpha_composite(a1, ((s - a1.width) // 2, (s - a1.height) // 2))
    auto_im.alpha_composite(a2, ((s - a2.width) // 2, (s - a2.height) // 2))
    auto_im.resize((20, 20), Image.Resampling.LANCZOS).save(UI_DIR / "symbols" / "battle_auto_glyph.png")

    # 2. battle_speed_glyph.png (20x20): twin slanted wind/blade chevrons
    sp_im = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    sl_silver = tint_rgba(slash_alpha, ASH_SILVER, ASH_MIST, max_alpha=235).resize((26, 7), Image.Resampling.LANCZOS)
    u1 = sl_silver.rotate(-35, expand=True, resample=Image.Resampling.BICUBIC)
    l1 = sl_silver.rotate(35, expand=True, resample=Image.Resampling.BICUBIC)
    for ox in (10, 24):
        sp_im.alpha_composite(u1, (ox, 12))
        sp_im.alpha_composite(l1, (ox, 24))
    sp_im.resize((20, 20), Image.Resampling.LANCZOS).save(UI_DIR / "symbols" / "battle_speed_glyph.png")


def main():
    for sub in ("textures", "brushes", "symbols", "frames"):
        (UI_DIR / sub).mkdir(parents=True, exist_ok=True)

    gray = np.array(Image.open(RAW_SHEET).convert("L"))
    # Extract the 5 hand-painted brush bands
    b1_sweep = crop_tight(extract_alpha_from_white(gray[72:255, :], lo=30, hi=235, gamma=1.05), pad=4)
    b2_slash = crop_tight(extract_alpha_from_white(gray[340:388, :], lo=30, hi=235, gamma=1.0), pad=2)
    b3_cloud = crop_tight(extract_alpha_from_white(gray[478:678, :], lo=25, hi=238, gamma=0.95), pad=6)
    b4_blade = crop_tight(extract_alpha_from_white(gray[755:882, :], lo=30, hi=232, gamma=1.05), pad=4)
    b5_trough = crop_tight(extract_alpha_from_white(gray[882:960, :], lo=30, hi=234, gamma=1.05), pad=4)

    # 1. Focus ink sweep (240x36) - visible cold-slate dry-brush sweep with feibai bristles
    sw_im = tint_rgba(b1_sweep, ASH_SLATE, ASH_CYAN, max_alpha=215).resize((240, 36), Image.Resampling.LANCZOS)
    sw_im.save(UI_DIR / "brushes" / "focus_ink_sweep.png")

    # 2. Ink divider (320x6) - FB-07: slender tapering warm-ash/gold dry-brush stroke (no gray rectangular band!)
    div_w, div_h = 320, 6
    x_norm = np.linspace(-1.0, 1.0, div_w, dtype=np.float32)
    y_idx = np.arange(div_h, dtype=np.float32)[:, None]
    # Taper strongly toward both ends; keep top row (y=0) and bottom row (y=5) completely transparent
    h_taper = np.clip(1.0 - np.abs(x_norm) ** 2.4, 0.0, 1.0)
    h_taper = np.where(np.abs(x_norm) > 0.82, h_taper * np.clip((1.0 - np.abs(x_norm)) / 0.18, 0.0, 1.0), h_taper)
    # Center bristle line between y=2.1 and y=2.9 with subtle organic dry-brush wave
    rng_div = np.random.default_rng(403)
    center_y = 2.5 + 0.18 * np.sin(x_norm * 9.0) + 0.08 * np.cos(x_norm * 23.0)
    dist_y = np.abs(y_idx - center_y[None, :])
    v_prof = np.clip(1.0 - (dist_y / 1.45) ** 1.9, 0.0, 1.0)
    v_prof[0, :] = 0.0
    v_prof[-1, :] = 0.0
    # Subtle feibai dry-brush gaps
    grain = gaussian_filter(rng_div.uniform(0.76, 1.0, (div_h, div_w)).astype(np.float32), sigma=(0.3, 1.4))
    div_alpha = np.clip(v_prof * h_taper[None, :] * grain, 0.0, 1.0)
    div_alpha[1, :] = np.minimum(div_alpha[1, :], 0.14)
    div_alpha[4, :] = np.minimum(div_alpha[4, :], 0.14)
    div_rgba = np.zeros((div_h, div_w, 4), dtype=np.uint8)
    # Warm faded ash-gold pigment so divider reads gracefully on dark ink panels without muddy slate stripe
    div_rgba[..., 0] = np.clip(148 + 38 * h_taper[None, :], 0, 255).astype(np.uint8)
    div_rgba[..., 1] = np.clip(144 + 34 * h_taper[None, :], 0, 255).astype(np.uint8)
    div_rgba[..., 2] = np.clip(134 + 24 * h_taper[None, :], 0, 255).astype(np.uint8)
    div_rgba[..., 3] = (div_alpha * 220).round().astype(np.uint8)
    Image.fromarray(div_rgba, "RGBA").save(UI_DIR / "brushes" / "ink_divider.png")

    # 3. Sword scar red (220x10) - razor-thin tapering crimson silk/sword stroke
    scar_im = tint_rgba(b2_slash, VERM_CORE, VERM_BRIGHT, max_alpha=245).resize((220, 10), Image.Resampling.LANCZOS)
    scar_im.save(UI_DIR / "brushes" / "sword_scar_red.png")

    # 4. Dialogue ink wash (440x128) - dense organic wet-ink core with NO rectangular halo
    cl_resized = np.array(
        Image.fromarray((b3_cloud * 255).astype(np.uint8), "L").resize((440, 128), Image.Resampling.LANCZOS)
    ).astype(np.float32) / 255.0
    cl_blur = gaussian_filter(cl_resized, sigma=6.0)
    hull_gate = np.clip((cl_blur - 0.10) / 0.28, 0.0, 1.0)
    wash_alpha = np.clip(np.maximum(cl_resized, hull_gate * 0.96) * np.clip(cl_resized * 1.6 + hull_gate * 0.80, 0.0, 1.0), 0.0, 1.0)
    tint_rgba(wash_alpha, INK_BASE, INK_INKWELL, max_alpha=238).save(UI_DIR / "frames" / "dialogue_ink_wash.png")

    # 5. HP trough & blood fill (180x16)
    tint_rgba(b5_trough, INK_DEEP, ASH_SLATE, max_alpha=225).resize((180, 16), Image.Resampling.LANCZOS).save(
        UI_DIR / "brushes" / "hp_trough_ink.png"
    )
    hp_a = np.array(
        Image.fromarray((b1_sweep * 255).astype(np.uint8), "L").resize((172, 10), Image.Resampling.LANCZOS)
    ).astype(np.float32) / 255.0
    hp_a = np.clip(hp_a * 1.45, 0.25, 1.0)
    hp_fill = tint_rgba(hp_a, VERM_DARK, VERM_CORE, max_alpha=245)
    hp_arr = np.array(hp_fill)
    hp_arr[1:3, :, 0] = np.clip(hp_arr[1:3, :, 0].astype(int) + 28, 0, 255).astype(np.uint8)
    Image.fromarray(hp_arr, "RGBA").save(UI_DIR / "brushes" / "hp_fill_blood.png")

    # 6. SP broken-blade frame & luminous cold-cyan-silver fill (180x18, 164x10)
    tint_rgba(b4_blade, ASH_SILVER, ASH_CYAN, max_alpha=225).resize((180, 18), Image.Resampling.LANCZOS).save(
        UI_DIR / "brushes" / "sp_blade_frame.png"
    )
    sp_fill = tint_rgba(hp_a, (94, 134, 140), (168, 188, 192), max_alpha=248).resize((164, 10), Image.Resampling.LANCZOS)
    sp_arr = np.array(sp_fill)
    sp_arr[1:3, :, :3] = np.clip(sp_arr[1:3, :, :3].astype(int) + 26, 0, 255).astype(np.uint8)
    Image.fromarray(sp_arr, "RGBA").save(UI_DIR / "brushes" / "sp_blade_fill.png")

    # 7. Procedural organic textures & carved symbols
    make_paper_tile()
    make_vignette_side(b3_cloud)
    make_scroll_torn_mask()
    make_portrait_ink_mask()
    make_dialogue_tail()
    make_seal_tiny()
    make_target_brush_mark(b2_slash)
    make_battle_glyphs(b2_slash)

    print("Built all UI assets in", UI_DIR)
    for p in sorted(UI_DIR.rglob("*.png")):
        im = Image.open(p)
        print(f"  {p.relative_to(UI_DIR)} -> {im.size} {im.mode}")


if __name__ == "__main__":
    main()
