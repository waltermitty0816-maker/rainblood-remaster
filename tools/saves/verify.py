"""Reproduce read-only structural checks for this workspace's two baseline save files.
No Ruby, DLL, executable, or script from the game runs. No actual progress is printed.
"""
import csv
import hashlib
import sys
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
GAME = ROOT / "Game"
SAVES = GAME / "Save"
sys.dont_write_bytecode = True
sys.path.insert(0, str(ROOT / "tools" / "events"))
from index_events import Reader, read

TYPES = ("Array", "Integer", "Game_System", "Game_Switches", "Game_Variables",
         "Game_SelfSwitches", "Game_Screen", "Game_Actors", "Game_Party",
         "Game_Troop", "Game_Map", "Game_Player")


def check(condition, message):
    if not condition:
        raise ValueError(message)


class SaveReader(Reader):
    """Support self switches keyed by [map_id, event_id, letter]."""
    def val(self):
        if self.data[self.i:self.i+1] == b"{":
            self.take(1)
            obj = self.register({})
            for _ in range(self.num()):
                key = self.val()
                if isinstance(key, list):
                    key = tuple(key)
                check(key not in obj, "Duplicate key")
                obj[key] = self.val()
            return obj
        return super().val()

    def blocks(self):
        values, offsets = [], []
        for n, expected in enumerate(TYPES, 1):
            offsets.append(self.i)
            self.syms, self.objs = [], []
            check(self.take(2) == b"\x04\x08", f"Segment {n}: invalid header")
            entry = self.val()
            actual = ("Array" if type(entry) == list else "Integer" if type(entry) == int
                      else entry.get("_type") if type(entry) == dict else None)
            check(expected == actual, f"Segment {n}: expected {expected}")
            values.append(entry)
        check(self.i == len(self.data), "Unexpected bytes after segment 12")
        offsets.append(self.i)
        return values, offsets


def baseline():
    with (ROOT / "baseline-sha256.csv").open(encoding="utf-8-sig") as table:
        expected = {r['Path'].replace("\\", "/"): r['SHA256'].lower() for r in csv.DictReader(table)}
    for rel in sorted(expected):
        if rel.startswith('Save/') or rel in ('Data/System.rxdata', 'Data/Scripts.rxdata'):
            check(hashlib.sha256((GAME / rel).read_bytes()).hexdigest() == expected[rel], f"Baseline differs: {rel}")


def inspect(number, magic):
    p = SAVES / f"Yuxue1_{number}.rxdata"
    reader = SaveReader(p)
    values, offsets = reader.blocks()
    print(p.name, "section starts (0-based) + EOF:", *offsets)
    check(values[2]["magic_number"] == magic, "System magic differs")
    for key in ("map_interpreter", "battle_interpreter"):
        check(values[2][key]["_type"] == "Interpreter", "Unexpected interpreter type")
    check(all(isinstance(k, tuple) and len(k) == 3 for k in values[5]["data"]), "Self-switch key shape")
    check((GAME / "Data" / f"Map{values[10]['map_id']:03}.rxdata").is_file(), "Missing map")
    party = values[8]["actors"]
    check(len(party) == len(values[0]), "Roster count")
    for preview, actor in zip(values[0], party):
        check(list(map(type, preview)) == [str, int, int, str, int], "Character entry shape")
        fields = ("character_name", "character_hue", "actor_id", "battler_name", "battler_hue")
        check(preview == [actor[f] for f in fields], "Party and preview differ")
        check(values[7]["data"][preview[2]]["actor_id"] == preview[2], "Actor pool mismatch")
        check(any(q.stem == preview[3] for q in (GAME / "Graphics" / "Battlers").iterdir()), "Missing preview sprite")
    print("  12 segments OK. Magic, interpreters, map, roster, sprites and actor IDs OK.")
    print("  byte 0x1A count in preview prefix:", reader.data[:offsets[5]].count(b"\x1a"))


def main():
    baseline()
    magic = read("System")["magic_number"]
    for number in (0, 1):
        inspect(number, magic)
    tmp = (SAVES / "shot.jpg").read_bytes()
    for name in ("Yuxue1_0.jpg", "Yuxue1_1.jpg", "shot.jpg"):
        p = SAVES / name
        with Image.open(p) as im:
            im.load()
            check((im.format, im.size) == ("JPEG", (640, 480)), "Preview format or dimensions differ")
        print(name, "JPEG 640x480. Byte-identical to shot.jpg:", p.read_bytes() == tmp)
    print("Baseline file and structural checks passed. In-game loading untested.")


if __name__ == "__main__":
    main()

