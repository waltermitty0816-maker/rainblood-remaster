"""Generate curated, restrained martial-arts UI SEs from original Game/Audio/SE natural foley.

- Never modifies Game/.
- Never uses cheap sine/square/white-noise synthesis.
- Trims, band-shapes (reduces harsh >4kHz digital sibilance), smooth-envelopes (0 clicks/pops),
  and loudness-balances every asset so UI cues sit softly beneath rain BGS & dark wuxia BGM.
- Exports playable .ogg assets to assets/audio/ui/ AND audition .wav samples + metrics JSON
  to docs/testing/audio_samples/.
"""
import json, shutil, subprocess
from pathlib import Path
import numpy as np
from scipy.io import wavfile
from scipy.signal import butter, filtfilt

ROOT = Path(__file__).resolve().parents[2]
SRC_SE = ROOT / "Game" / "Audio" / "SE"
OUT_OGG = ROOT / "assets" / "audio" / "ui"
OUT_SAMPLES = ROOT / "docs" / "testing" / "audio_samples"
TMP = ROOT / "work" / "temporary" / "audio_build"

FFMPEG = shutil.which("ffmpeg") or r"C:\Users\11293\AppData\Local\Programs\Python\Python312\Scripts\ffmpeg.EXE"
SR = 44100

# Source recipe: (out_name, src_filename, start_ms, dur_ms, lowcut_hz, highcut_hz, fade_in_ms, fade_out_ms, target_rms_db, peak_cap_db, desc, speed_ratio)
RECIPES = [
    ("ui_cursor",         "042-Knock03.ogg",  0,   58,  140, 2100, 3,  34, -25.0, -14.0, "极轻木叩/指触（光标移动）", 1.25),
    ("ui_confirm",        "040-Knock01.ogg",  0,   128, 110, 2600, 3,  68, -20.5, -10.5, "短促沉木轻扣（确认）", 1.00),
    ("ui_cancel",         "003-System03.ogg", 0,   108, 90,  1800, 3,  56, -22.5, -12.0, "低频收束轻声（取消）", 0.92),
    ("ui_menu_open",      "047-Book02.ogg",   0,   240, 180, 2800, 12, 110, -23.0, -12.5, "轻柔宣纸翻卷（打开菜单）", 1.00),
    ("ui_menu_close",     "047-Book02.ogg",   25,  175, 160, 2300, 8,  95, -24.0, -13.0, "短促收卷（关闭菜单）", 1.18),
    ("ui_save",           "040-Knock01.ogg",  0,   240, 85,  2000, 4,  155, -20.0, -10.0, "沉厚落印封卷（存档）", 0.72),
    ("ui_load",           "047-Book02.ogg",   0,   220, 150, 2500, 12, 105, -22.5, -12.0, "轻柔启卷（读档）", 0.90),
    ("ui_buzzer",         "042-Knock03.ogg",  0,   145, 70,  1050, 4,  85, -22.0, -12.0, "沉闷轻钝阻滞（无效/禁止）", 0.62),
    ("ui_equip",          "063-Swing02.ogg",  10,  190, 220, 3000, 8,  95, -22.5, -11.5, "克制衣袂/鞘刃轻扣（换装）", 0.85),
    ("ui_loot",           "042-Knock03.ogg",  0,   180, 200, 3100, 3,  110, -22.0, -11.5, "短促东方木器清响（获物）", 1.10),
    ("ui_battle_cursor",  "042-Knock03.ogg",  0,   52,  200, 2600, 2,  28, -24.5, -13.5, "轻敏竹木切点（选敌移动）", 1.38),
    ("ui_battle_confirm", "063-Swing02.ogg",  0,   155, 200, 3200, 4,  80, -20.5, -10.0, "克制兵刃掠锋（确认出招）", 1.10),
]

def decode_to_mono(ogg_path, speed_ratio=1.0):
    wav_path = TMP / (ogg_path.stem + f"_{int(speed_ratio*100)}.wav")
    af = f"asetrate={int(SR * speed_ratio)},aresample={SR}" if abs(speed_ratio - 1.0) > 0.01 else f"aresample={SR}"
    cmd = [FFMPEG, "-y", "-i", str(ogg_path), "-af", af, "-ac", "1", "-ar", str(SR), "-sample_fmt", "s16", str(wav_path)]
    subprocess.run(cmd, check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    sr, data = wavfile.read(str(wav_path))
    return data.astype(np.float64) / 32768.0

def bandpass(sig, lo, hi):
    nyq = SR * 0.5
    b, a = butter(3, [max(lo / nyq, 0.002), min(hi / nyq, 0.95)], btype="band")
    return filtfilt(b, a, sig)

def metrics(sig):
    eps = 1e-12
    peak = float(np.max(np.abs(sig)))
    rms = float(np.sqrt(np.mean(sig ** 2)))
    peak_db = 20.0 * np.log10(max(peak, eps))
    rms_db = 20.0 * np.log10(max(rms, eps))
    clipped = int(np.sum(np.abs(sig) >= 0.999))
    spec = np.abs(np.fft.rfft(sig))
    freqs = np.fft.rfftfreq(len(sig), 1.0 / SR)
    ssum = float(np.sum(spec)) + eps
    centroid = float(np.sum(freqs * spec) / ssum)
    hi_ratio = float(np.sum(spec[freqs >= 4000]) / ssum) * 100.0
    return {
        "duration_ms": round(len(sig) * 1000.0 / SR, 1),
        "peak_dbfs": round(peak_db, 2),
        "rms_dbfs": round(rms_db, 2),
        "centroid_hz": round(centroid, 1),
        "energy_gt_4khz_pct": round(hi_ratio, 2),
        "clipped_samples": clipped,
    }

def process_one(recipe):
    name, src_fn, start_ms, dur_ms, lo, hi, fi_ms, fo_ms, target_rms_db, peak_cap_db, desc, speed = recipe
    sig = decode_to_mono(SRC_SE / src_fn, speed)
    s0 = int(start_ms * SR / 1000.0)
    n = int(dur_ms * SR / 1000.0)
    if s0 >= len(sig):
        s0 = 0
    seg = sig[s0:s0 + n]
    if len(seg) < n:
        seg = np.pad(seg, (0, n - len(seg)))
    seg = seg - np.mean(seg)
    seg = bandpass(seg, lo, hi)

    # Smooth cosine fade-in / fade-out (zero pops/clicks)
    fi = min(int(fi_ms * SR / 1000.0), len(seg) // 2)
    fo = min(int(fo_ms * SR / 1000.0), len(seg) // 2)
    if fi > 1:
        seg[:fi] *= 0.5 * (1.0 - np.cos(np.linspace(0, np.pi, fi)))
    if fo > 1:
        seg[-fo:] *= 0.5 * (1.0 + np.cos(np.linspace(0, np.pi, fo)))

    # RMS normalize with peak ceiling
    cur_rms = float(np.sqrt(np.mean(seg ** 2))) + 1e-12
    target_rms = 10.0 ** (target_rms_db / 20.0)
    seg = seg * (target_rms / cur_rms)
    cap = 10.0 ** (peak_cap_db / 20.0)
    pk = float(np.max(np.abs(seg)))
    if pk > cap:
        seg = seg * (cap / pk)

    # Export WAV sample
    pcm = np.clip(seg * 32767.0, -32767, 32767).astype(np.int16)
    wav_out = OUT_SAMPLES / f"{name}.wav"
    wavfile.write(str(wav_out), SR, pcm)

    # Encode OGG Vorbis asset for game runtime
    ogg_out = OUT_OGG / f"{name}.ogg"
    subprocess.run([FFMPEG, "-y", "-i", str(wav_out), "-c:a", "libvorbis", "-q:a", "5", str(ogg_out)],
                   check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    m = metrics(seg)
    m["source"] = src_fn
    m["desc"] = desc
    m["file"] = f"Audio/SE/UI/{name}.ogg"
    return name, m, seg

def render_sequence(seq_specs, out_wav):
    """Render a realistic menu action sequence timeline for before/after audition."""
    total_ms = max(t + 650 for t, _ in seq_specs)
    buf = np.zeros(int(total_ms * SR / 1000.0), dtype=np.float64)
    for t_ms, sig in seq_specs:
        i0 = int(t_ms * SR / 1000.0)
        i1 = min(i0 + len(sig), len(buf))
        buf[i0:i1] += sig[:i1 - i0]
    buf = np.clip(buf, -0.98, 0.98)
    wavfile.write(str(out_wav), SR, (buf * 32767.0).astype(np.int16))

def main():
    OUT_OGG.mkdir(parents=True, exist_ok=True)
    OUT_SAMPLES.mkdir(parents=True, exist_ok=True)
    TMP.mkdir(parents=True, exist_ok=True)

    # 1. Measure original System01..08 SEs (baseline comparison)
    orig_metrics = {}
    orig_sigs = {}
    for fn in ["001-System01.ogg", "002-System02.ogg", "003-System03.ogg", "004-System04.ogg",
               "005-System05.ogg", "006-System06.ogg", "007-System07.ogg", "008-System08.ogg"]:
        p = SRC_SE / fn
        if p.is_file():
            s = decode_to_mono(p, 1.0)
            orig_sigs[fn] = s
            orig_metrics[fn] = metrics(s)

    # 2. Build curated natural martial-arts UI SEs
    new_metrics = {}
    new_sigs = {}
    for r in RECIPES:
        name, m, seg = process_one(r)
        new_metrics[name] = m
        new_sigs[name] = seg
        print(f"Built {name}.ogg: {m['duration_ms']}ms, peak={m['peak_dbfs']}dB, rms={m['rms_dbfs']}dB, centroid={m['centroid_hz']}Hz, >4k={m['energy_gt_4khz_pct']}%, clip={m['clipped_samples']}")

    # 3. Synthesize before/after menu interaction sequence auditions (open -> cursor x3 -> confirm -> cancel -> save)
    before_seq = [
        (200,  orig_sigs["002-System02.ogg"]),  # open menu
        (650,  orig_sigs["001-System01.ogg"]),  # cursor
        (820,  orig_sigs["001-System01.ogg"]),  # rapid hover duplicate
        (835,  orig_sigs["001-System01.ogg"]),  # rapid hover spam
        (1050, orig_sigs["001-System01.ogg"]),  # cursor
        (1350, orig_sigs["002-System02.ogg"]),  # confirm
        (1358, orig_sigs["002-System02.ogg"]),  # double trigger
        (1850, orig_sigs["003-System03.ogg"]),  # cancel
        (2350, orig_sigs["007-System07.ogg"]),  # save
    ]
    after_seq = [
        (200,  new_sigs["ui_menu_open"]),
        (650,  new_sigs["ui_cursor"]),
        (820,  new_sigs["ui_cursor"]),
        (1050, new_sigs["ui_cursor"]),
        (1350, new_sigs["ui_confirm"]),
        (1850, new_sigs["ui_cancel"]),
        (2350, new_sigs["ui_save"]),
    ]
    render_sequence(before_seq, OUT_SAMPLES / "before_menu_sequence.wav")
    render_sequence(after_seq,  OUT_SAMPLES / "after_menu_sequence.wav")

    # 4. Save acoustic comparison JSON
    report = {"original_system_se": orig_metrics, "new_ui_se": new_metrics}
    (OUT_SAMPLES / "audio_metrics.json").write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8")
    print("Saved audio metrics & before/after menu sequences.")

if __name__ == "__main__":
    main()
