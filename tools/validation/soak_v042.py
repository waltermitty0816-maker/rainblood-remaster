"""30-minute normal-render (non-fast-skip) stability soak test in an isolated copy.

Exercises continuous dialogue, long text pagination, map transfers, menu/settings/v0.4 panels,
battle targeting, auto/manual toggles, speed 1x/2x/3x, quick save/load, and window mode toggles.
Samples RSS memory (MB) & handle count every 60s into docs/testing/v0.4.2_soak_metrics.csv.
"""
import csv, ctypes, os, shutil, subprocess, sys, time, zlib
from ctypes import wintypes
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools"))
from build import build, pack
from export_scripts import ScriptArchive, decode

RUN_DIR = ROOT / "work" / "temporary" / "soak_v042"
CSV_OUT = ROOT / "docs" / "testing" / "v0.4.2_soak_metrics.csv"
DURATION_SEC = int(sys.argv[1]) if len(sys.argv) > 1 else 1800  # default 30 min

SOAK_RB = r'''
module RBSoak
  def self.run(target_sec)
    t0 = Time.now
    cycles = 0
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
    $bgsm = "005-Rain01"
    RB::ExtState.reset!
    [1, 4, 6, 11, 12, 14, 15, 21, 23, 25, 29].each { |s| $game_switches[s] = true }
    [34, 35, 37].each { |id| $game_party.gain_item(id, 1) }

    maps = [1, 2, 5, 26]
    modes = %w[1 2 auto]
    while (Time.now - t0) < target_sec
      cycles += 1
      # 1. Map transfer + Spriteset_Map render + explore hints + story hint
      mid = maps[cycles % maps.size]
      $game_map.setup(mid)
      $game_player.moveto([8, $game_map.width - 2].min, [8, $game_map.height - 2].min)
      $game_map.update
      $scene = Scene_Map.new
      ms = Spriteset_Map.new
      eh = RB::UI::ExploreHintsOverlay.new
      sh = RB::UI::StoryHintOverlay.new
      20.times { ms.update; eh.update; sh.update; Graphics.update }

      # 2. Dialogue (M005E004P01 + long text pagination)
      mw = Window_FukiMessage.new
      $game_temp.message_text = "饮水思源，昔日在冥使“黑伤”的手下，\n我雷当学会了很多东西。尽管我俩年纪相\n近，我依然如敬兄长般敬重“黑伤”大人。\n"
      $game_temp.message_proc = Proc.new {}
      $game_temp.message_window_showing = true
      $mes_id = 4; $mes_name = "4"
      16.times { ms.update; mw.update; sh.update; Graphics.update }
      mw.terminate_message
      $game_temp.message_text = ("雨夜庞镇，寂静无声。\\C[6]昔日旧事\\C[0]如潮水般涌来。" * 4)
      $game_temp.message_proc = Proc.new {}
      16.times { ms.update; mw.update; Graphics.update }
      mw.terminate_message
      $game_temp.message_window_showing = false
      $mes_id = nil; $mes_name = ""
      mw.dispose; sh.dispose; eh.dispose

      # 3. Quick save / reload cycle
      if cycles % 3 == 0 && defined?(RB::Saves)
        RB::Saves.write("Save/Quick.rxdata")
        RB::Saves.restore("Save/Quick.rxdata")
      end

      # 4. Screen shot + open/close menu & settings overlay
      Screen.shot
      ms.dispose
      so = RB::UI::SettingsOverlay.new(24000)
      4.times do |ti|
        so.instance_variable_set(:@tab, ti)
        so.send(:redraw)
        4.times { Graphics.update }
      end
      so.dispose

      # 5. Battle target switching, HP bars, speed 1/2/3 cycle, auto targeting
      $game_troop.setup((cycles % 2 == 0) ? 19 : 2)
      $game_temp.in_battle = true
      $game_temp.battle_troop_id = (cycles % 2 == 0) ? 19 : 2
      $scene = Scene_Battle.new
      ssb = Spriteset_Battle.new
      $scene.instance_variable_set(:@spriteset, ssb)
      bars = RB::EnemyBars.new
      arr = Arrow_Enemy.new(nil)
      $scene.instance_variable_set(:@enemy_arrow, arr)
      RB::FX.speed = (cycles % 3) + 1
      RB::Auto.choose($game_party.actors[0], $game_troop.enemies) if defined?(RB::Auto) && $game_party.actors[0]
      if defined?(RB::UI::Audio)
        RB::UI::Audio.play(:cursor, source: :key)
        RB::UI::Audio.play(:cursor, source: :key)
      end
      20.times do |f|
        if f % 5 == 0
          nxt = RB::UI::BattleSpatial.next_in_direction(ssb, arr.index, (f % 10 == 0) ? :right : :left)
          arr.index = nxt if nxt
        end
        ssb.update; bars.update(ssb); arr.update; Graphics.update
      end
      arr.dispose; bars.dispose; ssb.dispose
      $scene = nil
      $game_temp.in_battle = false
      RB::FX.speed = 1

      # 6. Occasional window mode toggle (avoid desktop spam; only toggle every 10 cycles)
      if cycles % 10 == 0
        m = modes[(cycles / 10) % modes.size]
        RB.set_setting("Screen", m)
        RB.screen if RB.respond_to?(:screen)
      end

      live_bmps = 0
      ObjectSpace.each_object(Bitmap) { |b| live_bmps += 1 unless b.disposed? }
      File.write("SoakStatus.txt", "cycles=#{cycles} elapsed=#{(Time.now - t0).round(1)} frame=#{Graphics.frame_count} live_bmps=#{live_bmps}")
    end
    live_bmps = 0
    ObjectSpace.each_object(Bitmap) { |b| live_bmps += 1 unless b.disposed? }
    File.write("SoakStatus.txt", "cycles=#{cycles} elapsed=#{(Time.now - t0).round(1)} frame=#{Graphics.frame_count} live_bmps=#{live_bmps}")
    File.write("Done.txt", "PASS soak cycles=#{cycles} elapsed=#{(Time.now - t0).round(1)} frame=#{Graphics.frame_count} live_bmps=#{live_bmps}")
  rescue Exception => e
    File.open("Fail.txt", "wb") { |f| f.puts(e.class.to_s, e.message, e.backtrace) }
    File.write("Done.txt", "FAIL #{e.message}")
  end
end

class Scene_Intro
  alias rb_soak_main main
  def main
    sec = File.file?("SoakSec.txt") ? File.read("SoakSec.txt").to_i : 1800
    RBSoak.run(sec)
    exit
  end
end
'''

class PROCESS_MEMORY_COUNTERS(ctypes.Structure):
    _fields_ = [
        ("cb", wintypes.DWORD), ("PageFaultCount", wintypes.DWORD),
        ("PeakWorkingSetSize", ctypes.c_size_t), ("WorkingSetSize", ctypes.c_size_t),
        ("QuotaPeakPagedPoolUsage", ctypes.c_size_t), ("QuotaPagedPoolUsage", ctypes.c_size_t),
        ("QuotaPeakNonPagedPoolUsage", ctypes.c_size_t), ("QuotaNonPagedPoolUsage", ctypes.c_size_t),
        ("PagefileUsage", ctypes.c_size_t), ("PeakPagefileUsage", ctypes.c_size_t),
    ]

def proc_stats(pid):
    k32 = ctypes.windll.kernel32
    psapi = ctypes.windll.psapi
    h = k32.OpenProcess(0x0410, False, pid)
    if not h:
        return 0.0, 0
    try:
        pmc = PROCESS_MEMORY_COUNTERS()
        pmc.cb = ctypes.sizeof(pmc)
        rss = 0.0
        if psapi.GetProcessMemoryInfo(h, ctypes.byref(pmc), pmc.cb):
            rss = pmc.WorkingSetSize / (1024.0 * 1024.0)
        hc = wintypes.DWORD(0)
        k32.GetProcessHandleCount(h, ctypes.byref(hc))
        return round(rss, 2), int(hc.value)
    finally:
        k32.CloseHandle(h)

def main():
    if RUN_DIR.exists():
        shutil.rmtree(RUN_DIR)
    build(RUN_DIR, test=None, modern=True, full=True, fast=False, hd=False)
    (RUN_DIR / "SoakSec.txt").write_text(str(DURATION_SEC), encoding="ascii")
    items = ScriptArchive((RUN_DIR / "Data" / "Scripts.rxdata").read_bytes()).read()
    items[-1:-1] = [[59999997, b"RBSoakDriver", zlib.compress(SOAK_RB.encode("utf-8"))]]
    main_src = decode(zlib.decompress(items[-1][2]))[0].replace("\r", "")
    main_src = main_src.split("rescue Errno::ENOENT")[0] + "\nrescue SystemExit\n  raise\nrescue Exception => e\n  File.open('Fail.txt','wb'){|f| f.puts(e.class, e.message, e.backtrace)}\nend\n"
    items[-1][2] = zlib.compress(main_src.encode("utf-8"))
    (RUN_DIR / "Data" / "Scripts.rxdata").write_bytes(pack(items))

    CSV_OUT.parent.mkdir(parents=True, exist_ok=True)
    opts = subprocess.STARTUPINFO()
    opts.dwFlags |= subprocess.STARTF_USESHOWWINDOW
    opts.wShowWindow = subprocess.SW_HIDE
    env = os.environ.copy()
    env["ALSOFT_DRIVERS"] = "null"

    t_start = time.time()
    proc = subprocess.Popen([str(RUN_DIR / "Game.exe")], cwd=RUN_DIR, env=env, startupinfo=opts)
    print(f"Started soak pid={proc.pid} target={DURATION_SEC}s", flush=True)

    def parse_live_bmps(status_text):
        for tok in status_text.split():
            if tok.startswith("live_bmps="):
                return tok.split("=", 1)[1]
        return ""

    rows = []
    rss_samples = []
    handle_samples = []
    bmp_samples = []
    next_sample = t_start
    last_rss, last_handles = 0.0, 0
    while proc.poll() is None:
        now = time.time()
        last_rss, last_handles = proc_stats(proc.pid)
        if now >= next_sample:
            status = (RUN_DIR / "SoakStatus.txt").read_text(encoding="utf-8", errors="replace").strip() if (RUN_DIR / "SoakStatus.txt").is_file() else "init"
            elapsed = round(now - t_start, 1)
            lb = parse_live_bmps(status)
            row = [elapsed, last_rss, last_handles, lb, status]
            rows.append(row)
            rss_samples.append(last_rss)
            handle_samples.append(last_handles)
            if lb.isdigit():
                bmp_samples.append(int(lb))
            print(f"SOAK t={elapsed}s rss={last_rss}MB handles={last_handles} live_bmps={lb} {status}", flush=True)
            next_sample = now + 60.0
        if now - t_start > DURATION_SEC + 180:
            proc.terminate()
            proc.wait(10)
            break
        time.sleep(2.0)

    # Final sample
    final_status = (RUN_DIR / "SoakStatus.txt").read_text(encoding="utf-8", errors="replace").strip() if (RUN_DIR / "SoakStatus.txt").is_file() else "init"
    final_lb = parse_live_bmps(final_status)
    final_elapsed = round(time.time() - t_start, 1)
    rows.append([final_elapsed, last_rss, last_handles, final_lb, final_status])
    if last_rss > 0:
        rss_samples.append(last_rss)
    if last_handles > 0:
        handle_samples.append(last_handles)
    if final_lb.isdigit():
        bmp_samples.append(int(final_lb))

    with CSV_OUT.open("w", newline="", encoding="utf-8") as f:
        w = csv.writer(f)
        w.writerow(["elapsed_sec", "rss_mb", "handles", "live_bmps", "status"])
        w.writerows(rows)

    done = (RUN_DIR / "Done.txt").read_text(encoding="utf-8", errors="replace").strip() if (RUN_DIR / "Done.txt").is_file() else "MISSING"
    fail = (RUN_DIR / "Fail.txt").read_text(encoding="utf-8", errors="replace").strip() if (RUN_DIR / "Fail.txt").is_file() else ""
    print("SOAK DONE:", done, flush=True)
    if fail:
        print("SOAK FAIL:", fail, flush=True)
    if rss_samples:
        delta = round(rss_samples[-1] - rss_samples[min(1, len(rss_samples)-1)], 2)
        print(f"RSS min={min(rss_samples)}MB max={max(rss_samples)}MB drift={delta}MB", flush=True)
    if handle_samples:
        print(f"HANDLES min={min(handle_samples)} max={max(handle_samples)}", flush=True)
    if bmp_samples:
        print(f"LIVE_BMPS min={min(bmp_samples)} max={max(bmp_samples)}", flush=True)
    sys.exit(0 if done.startswith("PASS") and not fail else 1)

if __name__ == "__main__":
    main()
