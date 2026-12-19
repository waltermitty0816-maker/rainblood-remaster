"""Multi-resolution rendering alignment & zero-flicker/zero-crop check in an isolated copy."""
import json, os, shutil, subprocess, sys, zlib
from pathlib import Path
import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools"))
from build import build, pack
from export_scripts import ScriptArchive, decode

RUN_DIR = ROOT / "work" / "temporary" / "multires_check"
OUT_DIR = ROOT / "docs" / "design" / "screenshots" / "v0.4.2" / "multires"

DRIVER_RB = r'''
class Scene_Intro
  alias rb_mr_main main
  def main
    Dir.mkdir("MRShots") unless File.directory?("MRShots")
    $data_actors        = load_data("Data/Actors.rxdata")
    $data_classes       = load_data("Data/Classes.rxdata")
    $data_skills        = load_data("Data/Skills.rxdata")
    $data_items         = load_data("Data/Items.rxdata")
    $data_weapons       = load_data("Data/Weapons.rxdata")
    $data_armors        = load_data("Data/Armors.rxdata")
    $data_enemies       = load_data("Data/Enemies.rxdata")
    $data_troops        = load_data("Data/Troops.rxdata")
    $data_states        = load_data("Data/States.rxdata")
    $data_animations    = load_data("Data/Animations.rxdata")
    $data_tilesets      = load_data("Data/Tilesets.rxdata")
    $data_common_events = load_data("Data/CommonEvents.rxdata")
    $data_system        = load_data("Data/System.rxdata")

    $game_temp          = Game_Temp.new
    $game_system        = Game_System.new
    $game_switches      = Game_Switches.new
    $game_variables     = Game_Variables.new
    $game_self_switches = Game_SelfSwitches.new
    $game_screen        = Game_Screen.new
    $game_actors        = Game_Actors.new
    $game_party         = Game_Party.new
    $game_troop         = Game_Troop.new
    $game_map           = Game_Map.new
    $game_player        = Game_Player.new
    $game_party.setup_starting_members

    $game_map.setup(5)
    $game_player.moveto(8, 11)
    $game_player.turn_up
    $game_map.update
    $scene = Scene_Map.new
    ms = Spriteset_Map.new
    mw = Window_FukiMessage.new
    $game_temp.message_text = "饮水思源，昔日在冥使“黑伤”的手下，\n我雷当学会了很多东西。尽管我俩年纪相\n近，我依然如敬兄长般敬重“黑伤”大人。\n"
    $game_temp.message_proc = Proc.new {}
    $game_temp.message_window_showing = true
    $mes_id = 4; $mes_name = "4"

    mode = File.file?("MRMode.txt") ? File.read("MRMode.txt").strip : "auto"
    RB.set_setting("Screen", mode)
    RB.screen if RB.respond_to?(:screen)

    6.times { ms.update; mw.update; Graphics.update }
    # Capture 3 consecutive frames to verify 0 flicker / 0 quarter-screen crop
    3.times do |i|
      ms.update; mw.update; Graphics.update
      s = Graphics.snap_to_bitmap
      (s.hires || s).to_file("MRShots/#{mode}_f#{i}.png")
      s.dispose if s && !s.disposed?
    end
    File.write("MRDone.txt", "#{mode} #{Graphics.width}x#{Graphics.height} hires=#{RB::UI::HiRes.enabled?}")
    mw.terminate_message; mw.dispose; ms.dispose
    exit
  end
end
'''

def main():
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    if RUN_DIR.exists():
        shutil.rmtree(RUN_DIR)
    build(RUN_DIR, test=None, modern=True, full=True, fast=False, hd=False)
    items = ScriptArchive((RUN_DIR / "Data" / "Scripts.rxdata").read_bytes()).read()
    items[-1:-1] = [[59999998, b"RBMultiRes", zlib.compress(DRIVER_RB.encode("utf-8"))]]
    main_src = decode(zlib.decompress(items[-1][2]))[0].replace("\r", "")
    main_src = main_src.split("rescue Errno::ENOENT")[0] + "\nrescue SystemExit\n  raise\nrescue Exception => e\n  File.open('Fail.txt','wb'){|f| f.puts(e.class, e.message, e.backtrace)}\nend\n"
    items[-1][2] = zlib.compress(main_src.encode("utf-8"))
    (RUN_DIR / "Data" / "Scripts.rxdata").write_bytes(pack(items))

    opts = subprocess.STARTUPINFO()
    opts.dwFlags |= subprocess.STARTF_USESHOWWINDOW
    opts.wShowWindow = subprocess.SW_HIDE
    env = os.environ.copy()
    env["ALSOFT_DRIVERS"] = "null"

    results = []
    for mode in ["1", "2", "auto", "full"]:
        (RUN_DIR / "MRMode.txt").write_text(mode, encoding="ascii")
        for fn in ["MRDone.txt", "Fail.txt"]:
            if (RUN_DIR / fn).is_file():
                (RUN_DIR / fn).unlink()
        proc = subprocess.Popen([str(RUN_DIR / "Game.exe")], cwd=RUN_DIR, env=env, startupinfo=opts)
        proc.wait(timeout=60)
        if (RUN_DIR / "Fail.txt").is_file():
            print(f"FAIL mode={mode}:", (RUN_DIR / "Fail.txt").read_text(encoding="utf-8", errors="replace"))
            sys.exit(1)
        info = (RUN_DIR / "MRDone.txt").read_text(encoding="utf-8").strip() if (RUN_DIR / "MRDone.txt").is_file() else "missing"
        # Check 3 consecutive frames for flicker & bottom-right quadrant non-black (no quarter-screen crop!)
        f_paths = [RUN_DIR / "MRShots" / f"{mode}_f{i}.png" for i in range(3)]
        arrs = [np.asarray(Image.open(p).convert("RGB"), dtype=np.float32) for p in f_paths]
        shutil.copy2(f_paths[2], OUT_DIR / f"multires_{mode}.png")
        diff01 = float(np.mean(np.abs(arrs[1] - arrs[0])))
        diff12 = float(np.mean(np.abs(arrs[2] - arrs[1])))
        h, w, _ = arrs[2].shape
        br_mean = float(np.mean(arrs[2][h//2:, w//2:]))
        tr_mean = float(np.mean(arrs[2][:h//2, w//2:]))
        res = {"mode": mode, "info": info, "phys_size": f"{w}x{h}", "diff01": round(diff01, 3), "diff12": round(diff12, 3), "br_mean": round(br_mean, 2), "tr_mean": round(tr_mean, 2), "ok": (diff01 < 2.0 and diff12 < 2.0 and br_mean > 5.0 and tr_mean > 5.0)}
        results.append(res)
        print(f"mode={mode}: {res}")

    (OUT_DIR / "multires_report.json").write_text(json.dumps(results, ensure_ascii=False, indent=2), encoding="utf-8")
    all_ok = all(r["ok"] for r in results)
    print("MULTIRES ALL OK:", all_ok)
    sys.exit(0 if all_ok else 1)

if __name__ == "__main__":
    main()
