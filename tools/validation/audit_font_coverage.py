"""Audit LXGW WenKai internal TTF metadata and full-game character coverage."""
import json, re, sys
from pathlib import Path
from fontTools.ttLib import TTFont

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools"))

FONT_DIR = ROOT / "vendor" / "fonts" / "lxgw-wenkai"
REG_TTF = FONT_DIR / "LXGWWenKai-Regular.ttf"
MED_TTF = FONT_DIR / "LXGWWenKai-Medium.ttf"

# Minimal Ruby Marshal 4.8 string extractor (scans UTF-8/GBK/Shift-JIS safe strings)
def read_marshal_strings(raw_bytes):
    chars = set()
    # In RMXP rxdata, text is UTF-8 encoded inside Marshal byte strings
    pos = 0
    n = len(raw_bytes)
    def read_int():
        nonlocal pos
        if pos >= n:
            return 0
        b = raw_bytes[pos]
        pos += 1
        if b == 0:
            return 0
        if 5 < b < 128:
            return b - 5
        if 128 <= b < 251:
            return b - 251
        if 1 <= b <= 4:
            val = int.from_bytes(raw_bytes[pos:pos+b], "little")
            pos += b
            return val
        size = 256 - b
        if 1 <= size <= 4:
            val = int.from_bytes(raw_bytes[pos:pos+size], "little") - (1 << (8 * size))
            pos += size
            return val
        return 0

    # Walk raw bytes finding Marshal string markers '"' (0x22)
    i = 2 if raw_bytes[:2] == b"\x04\x08" else 0
    # Better: use rubymarshal if installed, else regex-free utf-8 decode of raw strings
    try:
        import rubymarshal.reader as mr
        def walk(obj):
            if isinstance(obj, bytes):
                try:
                    s = obj.decode("utf-8")
                    chars.update(s)
                except UnicodeDecodeError:
                    pass
            elif isinstance(obj, str):
                chars.update(obj)
            elif isinstance(obj, (list, tuple)):
                for x in obj:
                    walk(x)
            elif isinstance(obj, dict):
                for k, v in obj.items():
                    walk(k); walk(v)
            elif hasattr(obj, "attributes"):
                for v in obj.attributes.values():
                    walk(v)
        walk(mr.loads(raw_bytes))
        return chars
    except Exception:
        # Fallback: decode UTF-8 chunks inside Marshal strings
        pos = i
        while pos < n - 2:
            if raw_bytes[pos] == 0x22:
                saved = pos
                pos += 1
                slen = read_int()
                if 0 < slen < 100000 and pos + slen <= n:
                    chunk = raw_bytes[pos:pos+slen]
                    try:
                        s = chunk.decode("utf-8")
                        if not re.search(r"[\x00-\x08\x0b\x0c\x0e-\x1f]", s):
                            chars.update(s)
                            pos += slen
                            continue
                    except UnicodeDecodeError:
                        pass
                pos = saved + 1
            else:
                pos += 1
        return chars

def font_info(ttf_path):
    tt = TTFont(str(ttf_path))
    names = {}
    for rec in tt["name"].names:
        if rec.nameID in (1, 2, 4, 6, 16, 17):
            try:
                val = rec.toUnicode()
                key = (rec.nameID, rec.platformID, rec.langID)
                names[f"id{rec.nameID}_p{rec.platformID}_l{rec.langID}"] = val
            except Exception:
                pass
    cmap = set(tt.getBestCmap().keys())
    return names, cmap

def main():
    reg_names, reg_cmap = font_info(REG_TTF)
    med_names, med_cmap = font_info(MED_TTF)
    print("=== LXGWWenKai-Regular ===")
    for k, v in sorted(reg_names.items()):
        if "p3_l1033" in k or "p3_l2052" in k or "id1_" in k or "id16_" in k or "id17_" in k or "id4_" in k:
            print(f"  {k}: {v}")
    print(f"  Total codepoints: {len(reg_cmap)}")

    print("=== LXGWWenKai-Medium ===")
    for k, v in sorted(med_names.items()):
        if "p3_l1033" in k or "p3_l2052" in k or "id1_" in k or "id16_" in k or "id17_" in k or "id4_" in k:
            print(f"  {k}: {v}")
    print(f"  Total codepoints: {len(med_cmap)}")

    # Collect all characters from Game/Data/*.rxdata (excluding Scripts.rxdata) + src/**/*.rb + src/Launcher.cs
    all_chars = set()
    data_files = sorted((ROOT / "Game" / "Data").glob("*.rxdata"))
    for p in data_files:
        if p.name == "Scripts.rxdata":
            continue
        all_chars.update(read_marshal_strings(p.read_bytes()))

    for p in sorted((ROOT / "src").rglob("*.rb")):
        all_chars.update(p.read_text(encoding="utf-8", errors="ignore"))
    launcher = ROOT / "src" / "Launcher.cs"
    if launcher.is_file():
        all_chars.update(launcher.read_text(encoding="utf-8", errors="ignore"))

    # Also test required Chinese punctuation & special symbols
    required = set("“”‘’……——·×÷±「」『』《》【】（）！，。？；：、—…·•0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz")
    all_chars.update(required)

    # Filter out whitespace / control chars / private-use / BOM
    printable = {ch for ch in all_chars if ord(ch) >= 0x20 and ch != "\ufeff"}
    missing_reg = sorted([ch for ch in printable if ord(ch) not in reg_cmap], key=ord)
    missing_med = sorted([ch for ch in printable if ord(ch) not in med_cmap], key=ord)

    print(f"\n=== Full-game coverage audit ===")
    print(f"  Unique printable chars scanned: {len(printable)}")
    print(f"  Covered by Regular: {len(printable) - len(missing_reg)} / {len(printable)} ({100*(len(printable)-len(missing_reg))/max(1,len(printable)):.2f}%)")
    print(f"  Missing in Regular ({len(missing_reg)}): {''.join(missing_reg[:100])}")
    for ch in missing_reg[:40]:
        print(f"    U+{ord(ch):04X} {repr(ch)}")
    print(f"  Covered by Medium:  {len(printable) - len(missing_med)} / {len(printable)} ({100*(len(printable)-len(missing_med))/max(1,len(printable)):.2f}%)")

    # Save report JSON
    out = ROOT / "work" / "temporary" / "font_coverage.json"
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(json.dumps({
        "regular_names": reg_names,
        "medium_names": med_names,
        "regular_codepoints": len(reg_cmap),
        "medium_codepoints": len(med_cmap),
        "unique_chars_scanned": len(printable),
        "missing_regular": [{"cp": f"U+{ord(c):04X}", "char": c} for c in missing_reg],
        "missing_medium": [{"cp": f"U+{ord(c):04X}", "char": c} for c in missing_med],
    }, ensure_ascii=False, indent=2), encoding="utf-8")
    print(f"  Saved {out}")

if __name__ == "__main__":
    main()
