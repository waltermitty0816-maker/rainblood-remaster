"""Isolated v0.5 HD rendering & font compatibility experiments for Rainblood Remastered.

Runs exclusively inside work/experiments/hd_render/.
Never modifies Game/, src/, tools/modern.py, or any builds/ release directory.
"""
import os
import sys
import time
import json
import zlib
import shutil
import ctypes
import subprocess
from ctypes import wintypes
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont, ImageFilter, ImageEnhance
import numpy as np

ROOT = Path(__file__).resolve().parents[3]
EXP_DIR = Path(__file__).resolve().parent
RUNS_DIR = EXP_DIR / "runs"
CAPS_DIR = EXP_DIR / "captures"
ASSETS_DIR = EXP_DIR / "assets"

sys.path.insert(0, str(ROOT / "tools"))
from export_scripts import ScriptArchive, decode
from build import pack

try:
    ctypes.windll.shcore.SetProcessDpiAwareness(2)
except Exception:
    ctypes.windll.user32.SetProcessDPIAware()

user32 = ctypes.windll.user32
gdi32 = ctypes.windll.gdi32
kernel32 = ctypes.windll.kernel32

INPUT_KEYBOARD = 1
KEYEVENTF_SCANCODE = 0x0008
KEYEVENTF_KEYUP = 0x0002
KEYEVENTF_EXTENDEDKEY = 0x0001

class KEYBDINPUT(ctypes.Structure):
    _fields_ = [
        ("wVk", wintypes.WORD), ("wScan", wintypes.WORD), ("dwFlags", wintypes.DWORD),
        ("time", wintypes.DWORD), ("dwExtraInfo", ctypes.POINTER(ctypes.c_ulong)),
    ]

class MOUSEINPUT(ctypes.Structure):
    _fields_ = [
        ("dx", wintypes.LONG), ("dy", wintypes.LONG), ("mouseData", wintypes.DWORD),
        ("dwFlags", wintypes.DWORD), ("time", wintypes.DWORD), ("dwExtraInfo", ctypes.POINTER(ctypes.c_ulong)),
    ]

class HARDWAREINPUT(ctypes.Structure):
    _fields_ = [("uMsg", wintypes.DWORD), ("wParamL", wintypes.WORD), ("wParamH", wintypes.WORD)]

class _INPUTunion(ctypes.Union):
    _fields_ = [("ki", KEYBDINPUT), ("mi", MOUSEINPUT), ("hi", HARDWAREINPUT)]

class INPUT(ctypes.Structure):
    _fields_ = [("type", wintypes.DWORD), ("union", _INPUTunion)]

class RECT(ctypes.Structure):
    _fields_ = [("left", wintypes.LONG), ("top", wintypes.LONG), ("right", wintypes.LONG), ("bottom", wintypes.LONG)]

class POINT(ctypes.Structure):
    _fields_ = [("x", wintypes.LONG), ("y", wintypes.LONG)]

class BITMAPINFOHEADER(ctypes.Structure):
    _fields_ = [
        ("biSize", wintypes.DWORD), ("biWidth", wintypes.LONG), ("biHeight", wintypes.LONG),
        ("biPlanes", wintypes.WORD), ("biBitCount", wintypes.WORD), ("biCompression", wintypes.DWORD),
        ("biSizeImage", wintypes.DWORD), ("biXPelsPerMeter", wintypes.LONG), ("biYPelsPerMeter", wintypes.LONG),
        ("biClrUsed", wintypes.DWORD), ("biClrImportant", wintypes.DWORD),
    ]

SCAN = {
    "esc": (0x01, False), "enter": (0x1C, False), "space": (0x39, False),
    "up": (0x48, True), "down": (0x50, True), "left": (0x4B, True), "right": (0x4D, True),
    "f5": (0x3F, False), "f6": (0x40, False), "f7": (0x41, False), "f8": (0x42, False),
}

def send_key(name, down=True):
    sc, ext = SCAN[name]
    flags = KEYEVENTF_SCANCODE | (KEYEVENTF_EXTENDEDKEY if ext else 0)
    if not down:
        flags |= KEYEVENTF_KEYUP
    inp = INPUT(type=INPUT_KEYBOARD)
    inp.union.ki = KEYBDINPUT(0, sc, flags, 0, None)
    user32.SendInput(1, ctypes.byref(inp), ctypes.sizeof(INPUT))

def tap_key(name, hold=0.07, after=0.12):
    send_key(name, True)
    time.sleep(hold)
    send_key(name, False)
    time.sleep(after)

def find_window_by_pid(pid, timeout=15.0):
    t0 = time.time()
    found = []
    EnumWindowsProc = ctypes.WINFUNCTYPE(wintypes.BOOL, wintypes.HWND, wintypes.LPARAM)
    def cb(hwnd, lparam):
        if not user32.IsWindowVisible(hwnd):
            return True
        wpid = wintypes.DWORD()
        user32.GetWindowThreadProcessId(hwnd, ctypes.byref(wpid))
        if wpid.value == pid:
            r = RECT()
            user32.GetClientRect(hwnd, ctypes.byref(r))
            if r.right - r.left >= 320 and r.bottom - r.top >= 240:
                found.append(hwnd)
        return True
    proc = EnumWindowsProc(cb)
    while time.time() - t0 < timeout:
        found.clear()
        user32.EnumWindows(proc, 0)
        if found:
            return found[0]
        time.sleep(0.1)
    return None

def force_focus(hwnd):
    if not user32.IsWindow(hwnd):
        return False
    fg = user32.GetForegroundWindow()
    cur_tid = kernel32.GetCurrentThreadId()
    fg_tid = user32.GetWindowThreadProcessId(fg, None) if fg else 0
    tgt_tid = user32.GetWindowThreadProcessId(hwnd, None)
    if fg_tid and fg_tid != cur_tid:
        user32.AttachThreadInput(fg_tid, cur_tid, True)
    if tgt_tid and tgt_tid != cur_tid:
        user32.AttachThreadInput(tgt_tid, cur_tid, True)
    user32.ShowWindow(hwnd, 9)
    user32.BringWindowToTop(hwnd)
    user32.SetForegroundWindow(hwnd)
    user32.SetFocus(hwnd)
    if tgt_tid and tgt_tid != cur_tid:
        user32.AttachThreadInput(tgt_tid, cur_tid, False)
    if fg_tid and fg_tid != cur_tid:
        user32.AttachThreadInput(fg_tid, cur_tid, False)
    time.sleep(0.08)
    return True

def capture_hwnd(hwnd):
    if not user32.IsWindow(hwnd):
        return None, (0, 0)
    r = RECT()
    cr = RECT()
    user32.GetWindowRect(hwnd, ctypes.byref(r))
    user32.GetClientRect(hwnd, ctypes.byref(cr))
    w, h = r.right - r.left, r.bottom - r.top
    cw, ch = cr.right - cr.left, cr.bottom - cr.top
    if w <= 0 or h <= 0 or cw <= 0 or ch <= 0:
        return None, (cw, ch)
    hdc_win = user32.GetWindowDC(hwnd)
    hdc_mem = gdi32.CreateCompatibleDC(hdc_win)
    hbmp = gdi32.CreateCompatibleBitmap(hdc_win, w, h)
    old = gdi32.SelectObject(hdc_mem, hbmp)
    ok = user32.PrintWindow(hwnd, hdc_mem, 2)  # PW_RENDERFULLCONTENT
    bmi = BITMAPINFOHEADER()
    bmi.biSize = ctypes.sizeof(BITMAPINFOHEADER)
    bmi.biWidth = w
    bmi.biHeight = -h
    bmi.biPlanes = 1
    bmi.biBitCount = 32
    buf = ctypes.create_string_buffer(w * h * 4)
    gdi32.GetDIBits(hdc_mem, hbmp, 0, h, buf, ctypes.byref(bmi), 0)
    gdi32.SelectObject(hdc_mem, old)
    gdi32.DeleteObject(hbmp)
    gdi32.DeleteDC(hdc_mem)
    user32.ReleaseDC(hwnd, hdc_win)
    if not ok:
        return None, (cw, ch)
    img = Image.frombuffer("RGBA", (w, h), buf, "raw", "BGRA", 0, 1).convert("RGB")
    pt = POINT(0, 0)
    user32.ClientToScreen(hwnd, ctypes.byref(pt))
    ox, oy = pt.x - r.left, pt.y - r.top
    return img.crop((ox, oy, ox + cw, oy + ch)), (cw, ch)

def capture_ready_window(pid, expected_w=1280, timeout=12.0):
    t0 = time.time()
    while time.time() - t0 < timeout:
        hwnd = find_window_by_pid(pid, timeout=0.5)
        if hwnd:
            _, sz = capture_hwnd(hwnd)
            if sz[0] >= expected_w:
                time.sleep(0.50)
                force_focus(hwnd)
                time.sleep(0.35)
                img, sz2 = capture_hwnd(hwnd)
                if img is not None and sz2[0] >= expected_w:
                    return hwnd, img, sz2
        time.sleep(0.08)
    hwnd = find_window_by_pid(pid, timeout=0.5)
    if hwnd:
        force_focus(hwnd)
        time.sleep(0.20)
        img, sz = capture_hwnd(hwnd)
        return hwnd, img, sz
    return None, None, (0, 0)

def classify_frame(arr):
    h, w, _ = arr.shape
    m = 8
    tl = arr[m:h//2-m, m:w//2-m]
    tr = arr[m:h//2-m, w//2+m:w-m]
    bl = arr[h//2+m:h-m, m:w//2-m]
    br = arr[h//2+m:h-m, w//2+m:w-m]
    mx = [int(q.max()) for q in (tl, tr, bl, br)]
    mn = [round(float(q.mean()), 2) for q in (tl, tr, bl, br)]
    act = [round(float((q.max(axis=2) > 8).mean()), 4) for q in (tl, tr, bl, br)]

    v_left = arr[m:h//2-m, w//2-3:w//2].astype(np.float32)
    v_right = arr[m:h//2-m, w//2:w//2+3].astype(np.float32)
    h_top = arr[h//2-3:h//2, m:w//2-m].astype(np.float32)
    h_bot = arr[h//2:h//2+3, m:w//2-m].astype(np.float32)
    v_jump = float(np.abs(v_left.mean(axis=1) - v_right.mean(axis=1)).mean())
    h_jump = float(np.abs(h_top.mean(axis=0) - h_bot.mean(axis=0)).mean())

    if max(mx) <= 8:
        kind = "black"
    elif act[0] > 0.15 and mx[1] <= 8 and mx[2] <= 8 and mx[3] <= 8:
        kind = "quarter_tl_pure"
    elif act[0] > 0.15 and mx[1] <= 8 and (v_jump > 15.0 or h_jump > 15.0):
        kind = "quarter_tl_with_ui"
    elif mx[0] <= 4 and mn[1] > 10 and mn[2] > 10 and mn[3] > 10 and v_jump > 12.0 and h_jump > 12.0:
        kind = "quarter_tl_inverted"
    else:
        kind = "full"
    return {
        "kind": kind, "max": mx, "mean": mn, "act": act,
        "seam": [round(v_jump, 1), round(h_jump, 1)],
    }

def is_anomalous(kind):
    return kind.startswith("quarter_tl")

def build_test_assets():
    """Create crisp 4x (320x404) portrait and resolution target assets in work/experiments/hd_render/assets/."""
    ASSETS_DIR.mkdir(parents=True, exist_ok=True)
    orig_head = ROOT / "Game" / "Graphics" / "Heads" / "1.png"
    im1x = Image.open(orig_head).convert("RGBA")
    assert im1x.size == (80, 101), f"Unexpected 1x head size {im1x.size}"
    im1x.save(ASSETS_DIR / "soul_1x_80x101.png")

    # 4x sharpened ink-style Soul portrait (320x404) with crisp 4x vector-like ink line details
    up = im1x.resize((320, 404), Image.Resampling.LANCZOS)
    rgb = up.convert("RGB").filter(ImageFilter.UnsharpMask(radius=2.2, percent=190, threshold=2))
    rgb = ImageEnhance.Contrast(rgb).enhance(1.12)
    draw = ImageDraw.Draw(rgb)
    # Subtle 4x fine ink frame & hairline engraving markers on top/bottom margin so 4x detail retention is unmistakable
    draw.rectangle((2, 2, 317, 401), outline=(185, 58, 46), width=2)
    draw.rectangle((6, 6, 313, 397), outline=(220, 214, 198), width=1)
    # Fine 1px/2px diagonal ink crosshatching in corners + crisp 4x label
    for i in range(10, 46, 4):
        draw.line((10, i, i, 10), fill=(210, 204, 190), width=1)
    font_path = Path(os.environ["WINDIR"]) / "Fonts" / "simkai.ttf"
    fnt = ImageFont.truetype(str(font_path), 18) if font_path.is_file() else ImageFont.load_default()
    draw.rectangle((10, 368, 310, 395), fill=(18, 20, 22))
    draw.text((16, 372), "4x 320x404 魂 · 细线测试", fill=(244, 238, 224), font=fnt)
    rgb.save(ASSETS_DIR / "soul_4x_320x404.png")

    # Pure high-frequency 4x (320x404) resolution & MTF target card
    card = Image.new("RGB", (320, 404), (20, 22, 24))
    dc = ImageDraw.Draw(card)
    dc.rectangle((0, 0, 319, 403), outline=(225, 220, 208), width=2)
    # 1px vertical & horizontal line pairs (top-left), 2px line pairs (top-right), 4px line pairs (mid-left)
    for x in range(16, 144, 2):
        dc.line((x, 16, x, 96), fill=(240, 236, 224), width=1)
    for y in range(106, 170, 2):
        dc.line((16, y, 144, y), fill=(240, 236, 224), width=1)
    for x in range(170, 302, 4):
        dc.line((x, 16, x, 96), fill=(220, 72, 54), width=2)
    for y in range(106, 170, 4):
        dc.line((170, y, 302, y), fill=(220, 72, 54), width=2)
    # Radial starburst lines (aliasing & Lanczos ringing detector)
    cx, cy = 160, 240
    for deg in range(0, 360, 10):
        rad = np.deg2rad(deg)
        dc.line((cx, cy, int(cx + 68 * np.cos(rad)), int(cy + 68 * np.sin(rad))), fill=(235, 230, 218), width=1)
    # Crisp 4x Chinese strokes at multiple small point sizes
    y_txt = 314
    for sz in [12, 16, 20, 26]:
        fn = ImageFont.truetype(str(font_path), sz)
        dc.text((16, y_txt), f"{sz}px 剑意残影ABC", fill=(245, 240, 228), font=fn)
        y_txt += sz + 4
    card.save(ASSETS_DIR / "chart_4x_320x404.png")

def prepare_isolated_run(name, mkxp_overrides=None, script_hook_rb=None, copy_graphics=False, with_hires_test=False):
    dest = RUNS_DIR / name
    if dest.exists():
        for sub in ("Audio", "Graphics"):
            p = dest / sub
            if p.exists():
                subprocess.run(["cmd", "/c", "rmdir", str(p)], check=False, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        shutil.rmtree(dest, ignore_errors=True)
    dest.mkdir(parents=True, exist_ok=True)

    base = ROOT / "builds" / "Rainblood-v0.2.1"
    for item in base.iterdir():
        if item.name in ("Save", ".rainblood-build", "Engine.log", "Fonts"):
            continue
        target = dest / item.name
        if item.name == "Audio" or (item.name == "Graphics" and not copy_graphics):
            subprocess.run(["cmd", "/c", "mklink", "/J", str(target), str(item)], check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        elif item.is_dir():
            shutil.copytree(item, target)
        else:
            shutil.copy2(item, target)

    # Explicitly copy the 5 fonts from Windows\Fonts as requested in Task 1
    fonts_dir = dest / "Fonts"
    fonts_dir.mkdir(exist_ok=True)
    copied_fonts = {}
    for font_file in ["STXINGKA.TTF", "STSONG.TTF", "STFANGSO.TTF", "simkai.ttf", "simhei.ttf"]:
        src_font = Path(os.environ["WINDIR"]) / "Fonts" / font_file
        if src_font.is_file():
            shutil.copy2(src_font, fonts_dir / font_file)
            copied_fonts[font_file] = (fonts_dir / font_file).stat().st_size
        else:
            copied_fonts[font_file] = -1

    # Isolated saves (identical setup to v0.2.1 investigate)
    save_dst = dest / "Save"
    save_dst.mkdir(exist_ok=True)
    shutil.copy2(ROOT / "builds" / "Rainblood-v0.2" / "Save" / "Auto.rxdata", save_dst / "Yuxue1_0.rxdata")
    shutil.copy2(ROOT / "builds" / "Rainblood-v0.2" / "Save" / "Yuxue1_0.png", save_dst / "Yuxue1_0.png")
    shutil.copy2(ROOT / "builds" / "Rainblood-v0.2" / "Save" / "Yuxue1_0.rxdata", save_dst / "Auto.rxdata")

    # TestAssets inside isolated folder
    ta_dir = dest / "TestAssets"
    ta_dir.mkdir(exist_ok=True)
    for f in ASSETS_DIR.glob("*.png"):
        shutil.copy2(f, ta_dir / f.name)

    if with_hires_test:
        hires_heads = dest / "Hires" / "Graphics" / "Heads"
        hires_heads.mkdir(parents=True, exist_ok=True)
        shutil.copy2(ASSETS_DIR / "soul_4x_320x404.png", hires_heads / "1.png")

    cfg_path = dest / "mkxp.json"
    cfg = json.loads(cfg_path.read_text(encoding="utf-8"))
    cfg["windowTitle"] = f"RB-HD-EXP-{name}"
    if mkxp_overrides:
        cfg.update(mkxp_overrides)
    cfg_path.write_text(json.dumps(cfg, ensure_ascii=False, indent=2), encoding="utf-8")

    (dest / "Rainblood.ini").write_text(
        "[Options]\nScreen=auto\nBattleSpeed=1\nAutoSave=1\nAlwaysRun=1\nMoveKeys=WSAD\nActionKey=E\nBGM=80\nSE=90\nFont=kaiti\nMouse=1\n",
        encoding="utf-8",
    )

    if script_hook_rb:
        sp = dest / "Data" / "Scripts.rxdata"
        items = ScriptArchive(sp.read_bytes()).read()
        items[-1:-1] = [[59900001, b"hd_probe", zlib.compress(script_hook_rb.encode("utf-8"))]]
        sp.write_bytes(pack(items))

    return dest, cfg, copied_fonts

def run_font_probe():
    print("\n=== [1] Font Probe ===", flush=True)
    hook_rb = r'''
class Scene_Title
  # not reached
end
class Scene_Intro
  def main
    # RB.screen already resized window to 1280x960; avoid duplicate resize_window call
    names = %w[KaiTi SimHei STXingkai STSong STFangsong FangSong SimSun] +
            ["楷体", "黑体", "华文行楷", "宋体", "华文宋体", "华文仿宋"]
    exist_map = {}
    metrics = {}
    tmp = Bitmap.new(512, 128)
    sample = "雨血：死镇 · 魂 (0123 ABC)「剑意」"
    names.each do |n|
      ok = Font.exist?(n)
      exist_map[n] = ok
      tmp.font.name = n
      tmp.font.size = 20
      r = tmp.text_size(sample)
      metrics[n] = [r.width, r.height]
    end
    tmp.dispose

    bg = Sprite.new
    bg.bitmap = Bitmap.new(640, 480)
    bg.bitmap.fill_rect(0, 0, 640, 480, Color.new(18, 20, 22))
    bg.bitmap.fill_rect(12, 12, 616, 456, Color.new(26, 29, 32))
    bg.bitmap.fill_rect(12, 12, 616, 2, Color.new(182, 58, 46))

    win = Window.new
    win.x = 24
    win.y = 24
    win.width = 592
    win.height = 432
    win.opacity = 255
    win.contents = Bitmap.new(560, 400)
    c = win.contents
    c.font.name = "SimHei"
    c.font.size = 16
    c.font.color = Color.new(220, 195, 130)
    c.draw_text(8, 4, 540, 24, "mkxp-z 字体存在性与基线渲染核查 (640x480 -> 1280x960 Lanczos3)")

    test_fonts = %w[KaiTi SimHei STXingkai STSong STFangsong]
    y = 38
    test_fonts.each do |fname|
      ok = exist_map[fname]
      c.font.name = "SimHei"
      c.font.size = 14
      c.font.color = ok ? Color.new(130, 220, 150) : Color.new(240, 90, 90)
      c.draw_text(8, y, 160, 24, "#{fname} [#{ok}]")
      [18, 24].each_with_index do |sz, idx|
        bx = idx == 0 ? 156 : 365
        bw = idx == 0 ? 200 : 190
        c.fill_rect(bx, y + sz + 2, bw, 1, Color.new(70, 95, 115))
        c.fill_rect(bx, y + 2, bw, 1, Color.new(50, 60, 70))
        c.font.name = fname
        c.font.size = sz
        c.font.color = Color.new(242, 238, 226)
        txt = idx == 0 ? "雨血死镇 · 魂 (18px)" : "剑意残梦 ABC 012"
        c.draw_text(bx, y, bw, sz + 10, txt)
      end
      y += 68
    end

    lines = ["GRAPHICS\t#{Graphics.width}\t#{Graphics.height}\t#{Graphics.display_width}\t#{Graphics.display_height}\t#{Graphics.scale}"]
    names.each do |n|
      w, h = metrics[n]
      lines << "FONT\t#{n}\t#{exist_map[n]}\t#{w}\t#{h}"
    end
    t_start = Time.now
    Graphics.transition(1)
    loop do
      Graphics.update
      Input.update
      sleep(0.015)
      if !File.file?("ProbeReady.txt") && (Time.now - t_start) > 0.8
        File.write("FontProbe.txt", lines.join("\n"))
        File.write("ProbeReady.txt", "1")
      end
      break if File.file?("StopProbe.txt") || (Time.now - t_start) > 20.0
    end
    exit(0)
  end
end
'''
    dest, cfg, copied_fonts = prepare_isolated_run("font_probe", mkxp_overrides={"enableHires": False}, script_hook_rb=hook_rb)
    env = os.environ.copy()
    env["ALSOFT_DRIVERS"] = "null"
    log_path = dest / "Engine.log"
    with log_path.open("wb") as logf:
        proc = subprocess.Popen([str(dest / "Game.exe")], cwd=str(dest), env=env, stdout=logf, stderr=logf)
        try:
            t0 = time.time()
            while time.time() - t0 < 12.0 and not (dest / "ProbeReady.txt").exists():
                time.sleep(0.05)
            assert (dest / "ProbeReady.txt").exists(), f"FontProbe did not become ready. Log:\n{log_path.read_text(encoding='utf-8', errors='ignore')}"
            hwnd, img, sz = capture_ready_window(proc.pid, expected_w=1280, timeout=10.0)
            assert hwnd and img is not None, f"FontProbe capture failed (hwnd={hwnd}, sz={sz})"
            CAPS_DIR.mkdir(parents=True, exist_ok=True)
            img.save(CAPS_DIR / "font_probe.png")
            (dest / "StopProbe.txt").write_text("1", encoding="utf-8")
            try:
                proc.wait(timeout=5.0)
            except subprocess.TimeoutExpired:
                proc.terminate()
                proc.wait(timeout=3.0)
        finally:
            if proc.poll() is None:
                proc.terminate()
    probe_data = {"exist": {}, "metrics_20px": {}}
    for line in (dest / "FontProbe.txt").read_text(encoding="utf-8").splitlines():
        parts = line.split("\t")
        if parts[0] == "GRAPHICS":
            probe_data["graphics"] = [int(parts[1]), int(parts[2]), int(parts[3]), int(parts[4]), float(parts[5])]
        elif parts[0] == "FONT":
            probe_data["exist"][parts[1]] = (parts[2] == "true")
            probe_data["metrics_20px"][parts[1]] = {"w": int(parts[3]), "h": int(parts[4])}
    probe_data["copied_fonts"] = copied_fonts
    probe_data["capture_size"] = list(sz)
    probe_data["engine_log_lines"] = len(log_path.read_text(encoding="utf-8", errors="ignore").splitlines())
    print("  Font.exist?:", {k: probe_data["exist"][k] for k in ["KaiTi", "SimHei", "STXingkai", "STSong", "STFangsong"]}, flush=True)
    print("  Capture size:", sz, flush=True)
    return probe_data

def calc_sharpness_metrics(arr_rgb):
    """Compute Laplacian variance and high-freq gradient energy on an RGB ROI."""
    gray = (0.299 * arr_rgb[:,:,0] + 0.587 * arr_rgb[:,:,1] + 0.114 * arr_rgb[:,:,2]).astype(np.float32)
    lap = (
        -4.0 * gray[1:-1, 1:-1]
        + gray[:-2, 1:-1] + gray[2:, 1:-1]
        + gray[1:-1, :-2] + gray[1:-1, 2:]
    )
    gx = np.abs(gray[:, 1:] - gray[:, :-1]).mean()
    gy = np.abs(gray[1:, :] - gray[:-1, :]).mean()
    return {
        "lap_var": round(float(np.var(lap)), 2),
        "grad_mean": round(float(gx + gy), 2),
    }

def run_experiment_a():
    print("\n=== [2] Experiment A: Stable 640x480 + Lanczos3 Scaling Comparison ===", flush=True)
    # Test both default bitmapSmoothScalingDown=0 (current modern.py) and bitmapSmoothScalingDown=1 + mipmaps / 3 (Lanczos3)
    hook_rb = r'''
class Scene_Intro
  def main
    # RB.screen already resized window to 1280x960
    bg = Sprite.new
    bg.bitmap = Bitmap.new(640, 480)
    bg.bitmap.fill_rect(0, 0, 640, 480, Color.new(16, 18, 20))

    # Draw guide frames on bg
    b = bg.bitmap
    b.font.name = "SimHei"
    b.font.size = 14
    b.font.color = Color.new(230, 210, 150)
    b.draw_text(16, 8, 608, 22, "Exp A (640x480 + screen Lanczos3 -> 1280x960) | 1x vs 4x@0.25 vs 4x@0.6 vs 1x@2.4")

    # Row 1: 80x101 boxes (y=42)
    b.font.size = 12
    b.font.color = Color.new(200, 200, 192)
    b.draw_text(20, 34, 130, 18, "1) 原版 80x101 (z=1.0)")
    b.draw_text(170, 34, 150, 18, "2) 4x头像缩0.25 (80x101)")
    b.draw_text(340, 34, 150, 18, "3) 4x靶标缩0.25 (80x101)")

    # Row 2: 192x242 boxes (y=194)
    b.draw_text(20, 174, 192, 18, "4) 4x头像 z=0.6 (192x242)")
    b.draw_text(224, 174, 192, 18, "5) 4x靶标 z=0.6 (192x242)")
    b.draw_text(428, 174, 192, 18, "6) 原版1x z=2.4 (192x242)")

    bmp_1x = Bitmap.new("TestAssets/soul_1x_80x101.png")
    bmp_4x = Bitmap.new("TestAssets/soul_4x_320x404.png")
    bmp_ch = Bitmap.new("TestAssets/chart_4x_320x404.png")

    s1 = Sprite.new; s1.bitmap = bmp_1x; s1.x = 20; s1.y = 56
    s2 = Sprite.new; s2.bitmap = bmp_4x; s2.x = 170; s2.y = 56; s2.zoom_x = 0.25; s2.zoom_y = 0.25
    s3 = Sprite.new; s3.bitmap = bmp_ch; s3.x = 340; s3.y = 56; s3.zoom_x = 0.25; s3.zoom_y = 0.25

    s4 = Sprite.new; s4.bitmap = bmp_4x; s4.x = 20; s4.y = 196; s4.zoom_x = 0.6; s4.zoom_y = 0.6
    s5 = Sprite.new; s5.bitmap = bmp_ch; s5.x = 224; s5.y = 196; s5.zoom_x = 0.6; s5.zoom_y = 0.6
    s6 = Sprite.new; s6.bitmap = bmp_1x; s6.x = 428; s6.y = 196; s6.zoom_x = 2.4; s6.zoom_y = 2.4

    t_start = Time.now
    Graphics.transition(1)
    loop do
      Graphics.update
      Input.update
      sleep(0.015)
      File.write("ProbeReady.txt", "1") if !File.file?("ProbeReady.txt") && (Time.now - t_start) > 0.8
      break if File.file?("StopProbe.txt") || (Time.now - t_start) > 20.0
    end
    exit(0)
  end
end
'''
    variants = [
        ("exp_a_default", {"enableHires": False, "smoothScaling": 3, "smoothScalingDown": 2, "bitmapSmoothScaling": 0, "bitmapSmoothScalingDown": 0}),
        ("exp_a_lanczos_down", {"enableHires": False, "smoothScaling": 3, "smoothScalingDown": 2, "bitmapSmoothScaling": 3, "bitmapSmoothScalingDown": 3}),
        ("exp_a_mipmap_down", {"enableHires": False, "smoothScaling": 3, "smoothScalingDown": 2, "bitmapSmoothScaling": 1, "bitmapSmoothScalingDown": 1, "smoothScalingMipmaps": True}),
    ]
    results = {}
    for vname, ov in variants:
        dest, cfg, _ = prepare_isolated_run(vname, mkxp_overrides=ov, script_hook_rb=hook_rb)
        env = os.environ.copy()
        env["ALSOFT_DRIVERS"] = "null"
        log_path = dest / "Engine.log"
        with log_path.open("wb") as logf:
            proc = subprocess.Popen([str(dest / "Game.exe")], cwd=str(dest), env=env, stdout=logf, stderr=logf)
            try:
                t0 = time.time()
                while time.time() - t0 < 12.0 and not (dest / "ProbeReady.txt").exists():
                    time.sleep(0.05)
                assert (dest / "ProbeReady.txt").exists(), f"{vname} did not become ready"
                hwnd, img, sz = capture_ready_window(proc.pid, expected_w=1280, timeout=10.0)
                assert hwnd and img is not None, f"{vname} capture failed (hwnd={hwnd}, sz={sz})"
                cap_path = CAPS_DIR / f"{vname}.png"
                img.save(cap_path)
                (dest / "StopProbe.txt").write_text("1", encoding="utf-8")
                try:
                    proc.wait(timeout=5.0)
                except subprocess.TimeoutExpired:
                    proc.terminate()
                    proc.wait(timeout=3.0)
            finally:
                if proc.poll() is None:
                    proc.terminate()
        arr = np.array(img)
        # Coordinates at 2x (1280x960): multiply logical coordinates by 2
        rois = {
            "1_orig_80x101": arr[56*2:(56+101)*2, 20*2:(20+80)*2],
            "2_4x_soul_z025": arr[56*2:(56+101)*2, 170*2:(170+80)*2],
            "3_4x_chart_z025": arr[56*2:(56+101)*2, 340*2:(340+80)*2],
            "4_4x_soul_z060": arr[196*2:(196+242)*2, 20*2:(20+192)*2],
            "5_4x_chart_z060": arr[196*2:(196+242)*2, 224*2:(224+192)*2],
            "6_orig_soul_z240": arr[196*2:(196+242)*2, 428*2:(428+192)*2],
        }
        metrics = {k: calc_sharpness_metrics(v) for k, v in rois.items()}
        log_txt = log_path.read_text(encoding="utf-8", errors="ignore")
        bug_lines = [l for l in log_txt.splitlines() if "BUG:" in l]
        results[vname] = {
            "capture": str(cap_path),
            "size": list(sz),
            "metrics": metrics,
            "bug_count": len(bug_lines),
            "bugs": bug_lines[:10],
        }
        print(f"  {vname}: size={sz}, bugs={len(bug_lines)}, metrics={metrics}", flush=True)
    return results

def capture_burst(hwnd, count, interval, out_dir, prefix):
    records = []
    out_dir.mkdir(parents=True, exist_ok=True)
    prev_arr = None
    saved_kinds = set()
    anom_saved = 0
    for i in range(count):
        t = time.perf_counter()
        img, sz = capture_hwnd(hwnd)
        if img is None:
            records.append({"i": i, "kind": "missing", "size": list(sz)})
        else:
            arr = np.array(img)
            info = classify_frame(arr)
            info["i"] = i
            info["t"] = round(t, 4)
            info["size"] = list(sz)
            info["diff"] = round(float(np.abs(arr.astype(np.int16) - prev_arr.astype(np.int16)).mean()), 2) if (prev_arr is not None and prev_arr.shape == arr.shape) else 0.0
            prev_arr = arr
            records.append(info)
            save_this = (info["kind"] not in saved_kinds) or (i in (0, count - 1))
            if is_anomalous(info["kind"]) and anom_saved < 3:
                save_this = True
                anom_saved += 1
            if save_this:
                saved_kinds.add(info["kind"])
                img.save(out_dir / f"{prefix}_{i:03d}_{info['kind']}.png")
        dt = time.perf_counter() - t
        if dt < interval:
            time.sleep(interval - dt)
    return records

def run_gameplay_hires_group(name, with_probe=False, stress_fill_rect=False):
    print(f"\n=== [3] Experiment B ({name}, probe={with_probe}, stress={stress_fill_rect}) ===", flush=True)
    probe_rb = ""
    if with_probe:
        probe_rb = r'''
module RBHiresProbe
  @win = nil
  @bmp = nil
  @stress_spr = nil
  @frame_times = []
  @last_t = nil
  def self.ensure_probe
    if !@win || @win.disposed?
      @bmp = Bitmap.new(1, 1) if !@bmp || @bmp.disposed?
      @win = Window.new
      @win.x = 0
      @win.y = 0
      @win.width = 34
      @win.height = 34
      @win.z = -99999
      @win.windowskin = nil
      @win.opacity = 255
      @win.back_opacity = 0
      @win.contents_opacity = 0
      @win.contents = @bmp
      @win.visible = true
    end
    @win.visible = true
  end
  def self.tick_stress
    return unless @stress_enabled
    if !@stress_spr || @stress_spr.disposed?
      @stress_spr = Sprite.new
      @stress_spr.z = 30000
      @stress_spr.bitmap = Bitmap.new(120, 20)
    end
    b = @stress_spr.bitmap
    b.clear
    b.fill_rect(0, 0, 120, 20, Color.new(20, 20, 20, 160))
    b.font.size = 13
    b.font.color = Color.new(230, 220, 200)
    b.draw_text(4, 0, 112, 20, "F:#{Graphics.frame_count}")
  end
  def self.enable_stress=(v); @stress_enabled = v; end
  def self.record_frame
    now = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    if @last_t
      @frame_times << (now - @last_t)
      dump_perf if (@frame_times.size % 15) == 0
    end
    @last_t = now
  end
  def self.dump_perf
    return if @frame_times.empty?
    avg = @frame_times.sum / @frame_times.size
    fps = avg > 0 ? 1.0 / avg : 0.0
    File.write("ProbePerf.txt", "frames=#{@frame_times.size} avg_ms=#{(avg*1000).round(3)} fps=#{fps.round(2)}")
  end
end
RBHiresProbe.enable_stress = __STRESS__
class << Graphics
  alias rb_probe_orig_update update
  def update
    RBHiresProbe.ensure_probe
    RBHiresProbe.tick_stress
    RBHiresProbe.record_frame
    rb_probe_orig_update
  end
end
at_exit { RBHiresProbe.dump_perf }
'''.replace("__STRESS__", "true" if stress_fill_rect else "false")
    else:
        probe_rb = r'''
module RBPerfOnly
  @frame_times = []
  @last_t = nil
  def self.record_frame
    now = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    if @last_t
      @frame_times << (now - @last_t)
      dump_perf if (@frame_times.size % 15) == 0
    end
    @last_t = now
  end
  def self.dump_perf
    return if @frame_times.empty?
    avg = @frame_times.sum / @frame_times.size
    fps = avg > 0 ? 1.0 / avg : 0.0
    File.write("ProbePerf.txt", "frames=#{@frame_times.size} avg_ms=#{(avg*1000).round(3)} fps=#{fps.round(2)}")
  end
end
class << Graphics
  alias rb_perf_orig_update update
  def update
    RBPerfOnly.record_frame
    rb_perf_orig_update
  end
end
at_exit { RBPerfOnly.dump_perf }
'''

    ov = {
        "enableHires": True,
        "framebufferScalingFactor": 2.0,
        "textureScalingFactor": 2.0,
        "atlasScalingFactor": 2.0,
        "smoothScaling": 3,
        "smoothScalingDown": 2,
        "vsync": True,
    }
    dest, cfg, _ = prepare_isolated_run(name, mkxp_overrides=ov, script_hook_rb=probe_rb, with_hires_test=True)
    frames_dir = CAPS_DIR / name
    if frames_dir.exists():
        shutil.rmtree(frames_dir)
    frames_dir.mkdir(parents=True, exist_ok=True)

    env = os.environ.copy()
    env["ALSOFT_DRIVERS"] = "null"
    log_path = dest / "Engine.log"
    phases = {}
    with log_path.open("wb") as logf:
        proc = subprocess.Popen([str(dest / "Game.exe")], cwd=str(dest), env=env, stdout=logf, stderr=logf)
        try:
            hwnd = find_window_by_pid(proc.pid, timeout=15.0)
            assert hwnd, f"{name} window not found"
            t0 = time.time()
            while time.time() - t0 < 3.0:
                _, sz = capture_hwnd(hwnd)
                if sz[0] > 640:
                    break
                time.sleep(0.1)
            time.sleep(0.4)
            _, (w, h) = capture_hwnd(hwnd)
            print(f"  Window client size: {w}x{h}", flush=True)

            # 1) Intro Map 063
            phases["01_intro"] = capture_burst(hwnd, 20, 0.04, frames_dir, "01_intro")
            # Skip to Title
            force_focus(hwnd)
            send_key("esc", True); time.sleep(0.65); send_key("esc", False)
            t1 = time.time()
            while time.time() - t1 < 12.0:
                im, _ = capture_hwnd(hwnd)
                if im is not None:
                    arr = np.array(im)
                    patch = arr[int(arr.shape[0]*0.30):int(arr.shape[0]*0.36), int(arr.shape[1]*0.29):int(arr.shape[1]*0.34)]
                    if ((patch[:,:,0] > 180) & (patch[:,:,1] > 170) & (patch[:,:,2] < 120)).mean() > 0.05:
                        break
                time.sleep(0.2)
            time.sleep(0.3)
            phases["02_title"] = capture_burst(hwnd, 8, 0.04, frames_dir, "02_title")

            # Enter Load -> Load Slot 0 (free-roam rainy town map)
            force_focus(hwnd); tap_key("enter", 0.09, 0.8)
            force_focus(hwnd); tap_key("enter", 0.09, 1.1)
            phases["03_map_idle"] = capture_burst(hwnd, 25, 0.04, frames_dir, "03_map_idle")

            # Walk up & down
            force_focus(hwnd)
            send_key("up", True); m1 = capture_burst(hwnd, 15, 0.04, frames_dir, "04_walk_up"); send_key("up", False)
            send_key("down", True); m2 = capture_burst(hwnd, 15, 0.04, frames_dir, "04_walk_dn"); send_key("down", False)
            phases["04_map_walk"] = m1 + m2

            # F5 QuickSave toast (Bitmap#clear + fill_rect on Map!)
            force_focus(hwnd); tap_key("f5", 0.08, 0.03)
            phases["05_f5_toast"] = capture_burst(hwnd, 25, 0.04, frames_dir, "05_f5_toast")

            # Double-tap F8 to load Auto.rxdata -> Battle
            force_focus(hwnd); tap_key("f8", 0.08, 0.25); tap_key("f8", 0.08, 0.6)
            b1 = capture_burst(hwnd, 25, 0.04, frames_dir, "06_battle_enter")
            force_focus(hwnd); tap_key("f6", 0.08, 0.1)
            b2 = capture_burst(hwnd, 20, 0.04, frames_dir, "06_battle_auto")
            force_focus(hwnd); tap_key("f7", 0.08, 0.05)
            b3 = capture_burst(hwnd, 25, 0.04, frames_dir, "06_battle_2x")
            phases["06_battle"] = b1 + b2 + b3

            # Cleanly terminate via WM_CLOSE first so at_exit writes ProbePerf.txt
            user32.PostMessageW(hwnd, 0x0010, 0, 0)
            try:
                proc.wait(timeout=4.0)
            except subprocess.TimeoutExpired:
                proc.terminate()
                proc.wait(timeout=3.0)
        finally:
            if proc.poll() is None:
                proc.terminate()

    log_txt = log_path.read_text(encoding="utf-8", errors="ignore")
    lines = log_txt.splitlines()
    warn_counts = {
        "total_lines": len(lines),
        "megaSurface": sum(1 for l in lines if "Called megaSurface()" in l),
        "tilemap_autotiles": sum(1 for l in lines if "High-res Tilemap blit autotiles" in l),
        "no_hires_bitmap": sum(1 for l in lines if "No high-res Bitmap found" in l),
        "save_to_file_lowres": sum(1 for l in lines if "saveToFile on low-res Bitmap" in l),
        "other_bug": sum(1 for l in lines if "BUG:" in l and "Called megaSurface()" not in l and "High-res Tilemap blit autotiles" not in l),
    }

    total_frames = 0
    anom_frames = 0
    flicker_transitions = 0
    phase_summary = {}
    for pname, recs in phases.items():
        anoms = sum(1 for r in recs if is_anomalous(r.get("kind", "")))
        total_frames += len(recs)
        anom_frames += anoms
        flips = 0
        prev_a = None
        for r in recs:
            cur_a = is_anomalous(r.get("kind", ""))
            if prev_a is not None and cur_a != prev_a:
                flips += 1
            prev_a = cur_a
        flicker_transitions += flips
        phase_summary[pname] = {"total": len(recs), "anomalous": anoms, "flips": flips}

    perf_txt = (dest / "ProbePerf.txt").read_text(encoding="utf-8") if (dest / "ProbePerf.txt").exists() else "N/A"
    res = {
        "name": name,
        "with_probe": with_probe,
        "stress_fill_rect": stress_fill_rect,
        "window_size": [w, h],
        "total_frames": total_frames,
        "anomalous_frames": anom_frames,
        "flicker_transitions": flicker_transitions,
        "phases": phase_summary,
        "warnings": warn_counts,
        "perf": perf_txt,
    }
    print(f"  Summary {name}: frames={total_frames}, anom={anom_frames}, flips={flicker_transitions}, warnings={warn_counts}, perf={perf_txt}", flush=True)
    return res

def main():
    build_test_assets()
    report = {}
    report["font_probe"] = run_font_probe()
    report["exp_a"] = run_experiment_a()
    report["exp_b0_noprobe"] = run_gameplay_hires_group("exp_b0_noprobe", with_probe=False, stress_fill_rect=False)
    report["exp_b1_probe"] = run_gameplay_hires_group("exp_b1_probe", with_probe=True, stress_fill_rect=False)
    report["exp_b2_probe_stress"] = run_gameplay_hires_group("exp_b2_probe_stress", with_probe=True, stress_fill_rect=True)
    (EXP_DIR / "results.json").write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8")
    print("\nALL EXPERIMENTS COMPLETE ->", EXP_DIR / "results.json")

if __name__ == "__main__":
    main()
