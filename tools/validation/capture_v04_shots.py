"""Capture all v0.4 live UI screenshots in an isolated copy of builds/Rainblood-v0.4."""
import os, shutil, subprocess, sys, zlib
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools"))
from export_scripts import ScriptArchive, decode
from build import pack

OUT_DIR = ROOT / "docs" / "design" / "screenshots" / "v0.4"
RUN_DIR = ROOT / "work" / "temporary" / "v04_shots_run"
BUILD_DIR = ROOT / "builds" / "Rainblood-v0.4"

CAPTURE_RB = r'''
module RBShot
  @hook = nil
  def self.snap(name)
    Graphics.update
    s = Graphics.snap_to_bitmap
    (s.hires || s).to_file("Shots/" + name + ".png")
  ensure
    s.dispose if s && !s.disposed?
  end

  def self.after(frames, &blk)
    @frames = frames
    @hook = blk
  end

  def self.tick
    return unless @hook
    @frames -= 1
    if @frames <= 0
      h = @hook
      @hook = nil
      h.call
    end
  end
end

class << Graphics
  alias rb_shot04_gfx_update update
  def update
    rb_shot04_gfx_update
    RBShot.tick
  end
end

class Scene_Intro
  alias rb_shot04_orig_main main
  def main
    Dir.mkdir("Shots") unless File.directory?("Shots")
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

    # Mid-game representative state (M01..M28 explored, switches 1..29 ON, key items held)
    RB::ExtState.reset!
    [1, 4, 6, 7, 11, 12, 14, 21, 23, 25, 29, 44].each { |s| $game_switches[s] = true }
    [34, 35, 37, 45].each { |id| $game_party.gain_item(id, 1) }
    [1, 2, 3, 5, 6, 8, 9, 10, 20, 26, 27, 28].each { |m| RB::ExtState.record_map(m) }
    RB::ExtState.add_marker(28, "林道截获密信处", icon: "pin")
    RB::ExtState.seed_seen_from_current!

    # Capture real Town street into Save/shot.png & capture Explore Hints live over Map 1
    $game_map.setup(1)
    # Stand right next to EV027 (3,22) or EV030 (11,6) so ExploreHintsOverlay renders live prompt
    $game_player.moveto(11, 7)
    $game_player.turn_up
    $game_map.update
    $scene = Scene_Map.new
    ms = Spriteset_Map.new
    4.times { ms.update; Graphics.update }
    Screen.shot

    eh = RB::UI::ExploreHintsOverlay.new
    4.times { ms.update; eh.update; Graphics.update }
    RBShot.snap("v04_explore_hint")
    eh.dispose
    ms.dispose

    # 1. Main Menu (now with 12 real entries)
    sc = Scene_Menu.new(:map)
    $scene = sc
    RBShot.after(12) { RBShot.snap("v04_menu_full"); $scene = nil }
    sc.main

    # 2. Explorable Topology Map
    sc = Scene_WorldMap.new
    $scene = sc
    RBShot.after(8) { RBShot.snap("v04_map"); $scene = nil }
    sc.main

    # 3. Martial Journal
    sc = Scene_Journal.new
    $scene = sc
    RBShot.after(8) { RBShot.snap("v04_journal"); $scene = nil }
    sc.main

    # 4. Character Archive (select Zuo Shang to show multi-tier bio + portrait)
    sc = Scene_Characters.new("char_zuoshang")
    $scene = sc
    RBShot.after(8) { RBShot.snap("v04_characters"); $scene = nil }
    sc.main

    # 5. Relationship Graph
    sc = Scene_Relationships.new("char_soul")
    $scene = sc
    RBShot.after(8) { RBShot.snap("v04_relationships"); $scene = nil }
    sc.main

    # 6. Clue Archive (select Secret Letter + toggle light hint ON)
    sc = Scene_Clues.new
    $scene = sc
    RBShot.after(4) do
      clues = sc.instance_variable_get(:@clues)
      idx = clues.index { |c| c[:id] == "CLUE_04_SECRET_LETTER" } || 0
      sc.instance_variable_set(:@index, idx)
      sc.instance_variable_set(:@show_hint, true)
      sc.send(:redraw_all)
      RBShot.after(4) { RBShot.snap("v04_clues"); $scene = nil }
    end
    sc.main

    File.write("Done.txt", "PASS v04 shots")
    exit
  end
end
'''


def main():
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    if RUN_DIR.exists():
        shutil.rmtree(RUN_DIR)
    shutil.copytree(BUILD_DIR, RUN_DIR)

    items = ScriptArchive((RUN_DIR / "Data" / "Scripts.rxdata").read_bytes()).read()
    items[-1:-1] = [[59999999, b"RBV04ShotDriver", zlib.compress(CAPTURE_RB.encode("utf-8"))]]
    main_src = decode(zlib.decompress(items[-1][2]))[0].replace("\r", "")
    main_src = main_src.split("rescue Errno::ENOENT")[0] + '''
rescue SystemExit
  raise
rescue Exception => e
  File.open("Fail.txt","wb"){|f| f.puts(e.class.to_s, e.message, e.backtrace)}
end
'''
    items[-1][2] = zlib.compress(main_src.encode("utf-8"))
    (RUN_DIR / "Data" / "Scripts.rxdata").write_bytes(pack(items))

    opts = subprocess.STARTUPINFO()
    opts.dwFlags |= subprocess.STARTF_USESHOWWINDOW
    opts.wShowWindow = subprocess.SW_HIDE
    env = os.environ.copy()
    env["ALSOFT_DRIVERS"] = "null"
    proc = subprocess.Popen([str(RUN_DIR / "Game.exe")], cwd=RUN_DIR, env=env, startupinfo=opts)
    proc.wait(timeout=90)

    if (RUN_DIR / "Fail.txt").is_file():
        print("FAIL:", (RUN_DIR / "Fail.txt").read_text(encoding="utf-8", errors="replace"))
        sys.exit(1)

    for p in sorted((RUN_DIR / "Shots").glob("*.png")):
        shutil.copy2(p, OUT_DIR / p.name)
        print("Captured:", p.name)


if __name__ == "__main__":
    main()
