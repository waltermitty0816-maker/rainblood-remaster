"""Compose work/experiments/hd_render/comparison.png from verified experimental captures."""
import json
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

EXP_DIR = Path(__file__).resolve().parent
CAPS = EXP_DIR / "captures"
RESULTS = json.loads((EXP_DIR / "results.json").read_text(encoding="utf-8"))

FONT_BOLD = Path(r"C:\Windows\Fonts\simhei.ttf")
FONT_REG = Path(r"C:\Windows\Fonts\simkai.ttf")

def load_font(path, size):
    return ImageFont.truetype(str(path), size) if path.is_file() else ImageFont.load_default()

def main():
    f_title = load_font(FONT_BOLD, 28)
    f_sub = load_font(FONT_BOLD, 20)
    f_body = load_font(FONT_REG, 17)
    f_small = load_font(FONT_BOLD, 15)

    # Canvas: 1920 x 1380 dark ink presentation board
    W, H = 1920, 1380
    canvas = Image.new("RGB", (W, H), (16, 18, 21))
    draw = ImageDraw.Draw(canvas)

    # Header
    draw.rectangle((0, 0, W, 72), fill=(24, 27, 31))
    draw.rectangle((0, 70, W, 73), fill=(182, 58, 46))
    draw.text((28, 18), "《雨血：死镇 Remastered》v0.5 高清渲染管线与字体兼容性实测对比", fill=(244, 238, 224), font=f_title)
    draw.text((1310, 24), "mkxp-z (ANGLE D3D11) · 1280×960 PrintWindow 实拍", fill=(185, 192, 198), font=f_body)

    # Quadrant boxes:
    # Q1 (Top-Left): Font Probe (x=24..948, y=90..690)
    # Q2 (Top-Right): Exp A Scaling Comparison (x=972..1896, y=90..690)
    # Q3 (Bottom-Left): Exp B0 Hires No-Probe Bug (x=24..948, y=710..1356)
    # Q4 (Bottom-Right): Exp B1/B2 Hires + Window Probe (x=972..1896, y=710..1356)
    quads = [
        (24, 90, 948, 690, "1. 字体核查：5 项字体 Font.exist? 全 true，无乱码/基线正常", (96, 188, 130)),
        (972, 90, 1896, 690, "2. 实验 A (enableHires=false, 640×480+Lanczos3)：缩放尺度对比", (220, 186, 118)),
        (24, 710, 948, 1356, "3. 实验 B0 (enableHires=true 无探针)：103/178 帧 TL 1/4 黑屏，6 次闪烁", (225, 92, 82)),
        (972, 710, 1896, 1356, "4. 实验 B1/B2 (Ruby 34×34 Window 探针)：0/178 异常，仍含 126 条引擎 BUG", (96, 188, 130)),
    ]
    for x0, y0, x1, y1, title, col in quads:
        draw.rectangle((x0, y0, x1, y1), fill=(24, 27, 31), outline=(66, 74, 82), width=2)
        draw.rectangle((x0, y0, x1, y0 + 38), fill=(32, 36, 42))
        draw.rectangle((x0, y0, x0 + 5, y0 + 38), fill=col)
        draw.text((x0 + 16, y0 + 8), title, fill=(240, 236, 226), font=f_sub)

    # Q1: Font Probe
    fp_img = Image.open(CAPS / "font_probe.png").convert("RGB")
    fp_fit = fp_img.resize((880, 540), Image.Resampling.LANCZOS)
    # Wait: keep 4:3 exact aspect: 720x540
    fp_fit = fp_img.resize((720, 540), Image.Resampling.LANCZOS)
    canvas.paste(fp_fit, (42, 138))
    # Add summary list on right side of Q1
    tx = 776
    ty = 152
    draw.text((tx, ty), "Font.exist? 实测:", fill=(220, 190, 125), font=f_small)
    ty += 30
    for fn in ["KaiTi", "SimHei", "STXingkai", "STSong", "STFangsong"]:
        ok = RESULTS["font_probe"]["exist"][fn]
        m = RESULTS["font_probe"]["metrics_20px"][fn]
        draw.text((tx, ty), f"{fn}: {ok}", fill=(120, 220, 145), font=f_small)
        draw.text((tx, ty + 20), f"  20px={m['w']}×{m['h']}", fill=(175, 182, 190), font=f_small)
        ty += 48
    draw.text((tx, ty + 12), "工具链:", fill=(220, 190, 125), font=f_small)
    draw.text((tx, ty + 36), "MSVC 19.51 +", fill=(185, 192, 198), font=f_small)
    draw.text((tx, ty + 58), "CMake 4.3.1", fill=(185, 192, 198), font=f_small)
    draw.text((tx, ty + 80), "(缺 meson/依赖库)", fill=(225, 140, 110), font=f_small)

    # Q2: Exp A crops — show exp_a_default (left) vs exp_a_lanczos_down (right) + metrics
    ea_def = Image.open(CAPS / "exp_a_default.png").convert("RGB")
    ea_lan = Image.open(CAPS / "exp_a_lanczos_down.png").convert("RGB")
    ea_mip = Image.open(CAPS / "exp_a_mipmap_down.png").convert("RGB")

    # Side-by-side miniature full frames + zoomed comparison strip
    # Full view of exp_a_lanczos_down on left (500x375), zoomed comparison crops on right!
    ea_lan_fit = ea_lan.resize((500, 375), Image.Resampling.LANCZOS)
    canvas.paste(ea_lan_fit, (990, 144))
    draw.text((990, 526), "exp_a_lanczos_down 完整布局 (4×@0.25 / 4×@0.6 / 1×@2.4)", fill=(195, 200, 206), font=f_small)

    # Right side of Q2: 3 zoomed ROI comparisons (each 180x226 or 170x170)
    # 1) 4x Soul z=0.6 (192x242 logical -> 384x484 in capture): x=40..424, y=392..876
    crop_4x_06 = ea_lan.crop((40, 392, 424, 876)).resize((180, 227), Image.Resampling.NEAREST)
    # 2) 1x Soul z=2.4 (bitmapSmoothScaling=3): x=856..1240, y=392..876
    crop_1x_24 = ea_lan.crop((856, 392, 1240, 876)).resize((180, 227), Image.Resampling.NEAREST)
    # 3) 4x Chart z=0.6 (bitmapSmoothScaling=3 vs mipmap)
    crop_ch_lan = ea_lan.crop((448, 392, 832, 876)).resize((180, 227), Image.Resampling.NEAREST)
    crop_ch_mip = ea_mip.crop((448, 392, 832, 876)).resize((180, 227), Image.Resampling.NEAREST)

    canvas.paste(crop_4x_06, (1506, 144))
    canvas.paste(crop_1x_24, (1700, 144))
    draw.text((1506, 376), "4× z=0.6 (lap 633.8)", fill=(120, 220, 145), font=f_small)
    draw.text((1700, 376), "1× z=2.4 (lap 35.8)", fill=(225, 130, 110), font=f_small)

    canvas.paste(crop_ch_lan.crop((0, 0, 180, 150)), (1506, 408))
    canvas.paste(crop_ch_mip.crop((0, 0, 180, 150)), (1700, 408))
    draw.text((1506, 564), "靶标 Lanczos3 (2095)", fill=(120, 220, 145), font=f_small)
    draw.text((1700, 564), "靶标 Mipmap (587.5)", fill=(225, 170, 100), font=f_small)

    draw.text((990, 594), "结论: 4×缩入80×101(@0.25) 受640×480像素上限制约无法保留4×细节；", fill=(235, 230, 218), font=f_body)
    draw.text((990, 622), "      放大展示至192×242(@0.6)可保留 17.7× 边缘能量与锐利细线，彻底优于1×拉伸。", fill=(235, 230, 218), font=f_body)

    # Q3: Exp B0 (No Probe) — Map + Battle TL 1/4 black clip
    b0_map = Image.open(CAPS / "exp_b0_noprobe" / "03_map_idle_000_quarter_tl_pure.png").convert("RGB").resize((436, 327), Image.Resampling.LANCZOS)
    b0_bat = Image.open(CAPS / "exp_b0_noprobe" / "06_battle_2x_011_quarter_tl_with_ui.png").convert("RGB").resize((436, 327), Image.Resampling.LANCZOS)
    canvas.paste(b0_map, (40, 762))
    canvas.paste(b0_bat, (494, 762))
    draw.text((40, 1098), "地图空闲 (quarter_tl_pure): 右/下 3/4 纯黑", fill=(225, 120, 110), font=f_small)
    draw.text((494, 1098), "战斗 F6/F7 刷新 (quarter_tl_with_ui): 视口坍缩", fill=(225, 120, 110), font=f_small)
    draw.text((40, 1140), "实测数据: 178 帧中 103 帧异常 (57.9%)，6 次帧态跳变闪烁", fill=(235, 230, 218), font=f_body)
    draw.text((40, 1170), "Engine.log: 105× megaSurface BUG + 21× Tilemap autotile BUG + 38× 缺 Hires", fill=(200, 205, 210), font=f_body)
    draw.text((40, 1200), "平均帧率: 40.07 FPS (avg 24.957 ms/帧)", fill=(180, 188, 196), font=f_body)
    draw.text((40, 1236), "机理: Bitmap#clear/fill_rect 将 glScissor 锁回未缩放 (0,0,640,480)，", fill=(180, 188, 196), font=f_body)
    draw.text((40, 1266), "      PingPong FBO 翻转后使全部 Viewport 被裁切到屏幕左上角 1/4。", fill=(180, 188, 196), font=f_body)

    # Q4: Exp B1/B2 (With Probe) — Stress Map + Battle full screen
    b2_map = Image.open(CAPS / "exp_b2_probe_stress" / "05_f5_toast_000_full.png").convert("RGB").resize((436, 327), Image.Resampling.LANCZOS)
    b1_bat = Image.open(CAPS / "exp_b1_probe" / "06_battle_2x_000_full.png").convert("RGB").resize((436, 327), Image.Resampling.LANCZOS)
    canvas.paste(b2_map, (990, 762))
    canvas.paste(b1_bat, (1444, 762))
    draw.text((990, 1098), "B2 连续每帧 fill_rect + F5 快存: 100% 满屏无裁切", fill=(120, 220, 145), font=f_small)
    draw.text((1444, 1098), "B1 战斗 + 4× Hires/Heads/1.png: 2× 字效与立绘均正常", fill=(120, 220, 145), font=f_small)
    draw.text((990, 1140), "实测数据: B1/B2 各 178 帧均为 0 异常、0 闪烁 (40.64 / 40.97 FPS)", fill=(235, 230, 218), font=f_body)
    draw.text((990, 1170), "残留告警: 仍触发 105× megaSurface + 21× Tilemap autotile 引擎 BUG", fill=(235, 190, 120), font=f_body)
    draw.text((990, 1200), "安全约束: Window 宽高必须 ≥32 (本次用 34×34) 且置顶最低层 z=-99999", fill=(180, 188, 196), font=f_body)
    draw.text((990, 1236), "v0.5 推荐结论: 生产默认维持 640×480+Lanczos3 (0 引擎 BUG)，通过扩大", fill=(120, 220, 145), font=f_body)
    draw.text((990, 1266), "               状态/人物志/过场显示尺度 + HDLoader 双模式发挥 4× 母版价值。", fill=(120, 220, 145), font=f_body)

    out_path = EXP_DIR / "comparison.png"
    canvas.save(out_path, optimize=True)
    print("Saved comparison:", out_path, canvas.size)

if __name__ == "__main__":
    main()
