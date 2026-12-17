"""Capture all v0.3 live UI screenshots in an isolated copy of builds/Rainblood-v0.3."""
import os, shutil, subprocess, sys, zlib
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools"))
from export_scripts import ScriptArchive, decode
from build import pack

OUT_DIR = ROOT / "docs" / "design" / "screenshots" / "v0.3"
RUN_DIR = ROOT / "work" / "temporary" / "v03_shots_run"
BUILD_DIR = ROOT / "builds" / "Rainblood-v0.3"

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
  alias rb_shot_gfx_update update
  def update
    rb_shot_gfx_update
    RBShot.tick
  end
end

class Scene_Intro
  alias rb_shot_orig_main main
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
    actor = $game_party.actors[0]
    actor.hp = (actor.maxhp * 0.72).round
    actor.sp = (actor.maxsp * 0.65).round
    [1, 4, 34, 37, 42, 49, 50, 52, 54, 59].each { |id| $game_party.gain_item(id, id <= 5 ? 3 : 1) }
    $game_party.gain_weapon(33, 1)
    $game_party.gain_gold(680)
    $rb_new_items = { [:item, 1] => true, [:item, 37] => true }

    # Capture real Town street into Save/shot.png for Menu/Backdrop
    $game_map.setup(1)
    $game_player.moveto(9, 17)
    $game_map.update
    ms = Spriteset_Map.new
    4.times { ms.update; Graphics.update }
    Screen.shot
    ms.dispose

    # 1. Title & 3 Settings tabs (verifying BUG-006 zero ghosting)
    title_bg = Sprite.new; title_bg.z = 10; title_bg.bitmap = RPG::Cache.title($data_system.title_name)
    tmenu = RB::UI::TitleMenu.new(true, false)
    6.times { tmenu.update; Graphics.update }
    RBShot.snap("v03_title")
    tmenu.visible = false
    [0, 1, 2].each do |tab|
      ov = RB::UI::SettingsOverlay.new(24000)
      ov.send(:switch_tab, tab) if tab > 0
      RBShot.after(4) { RBShot.snap("v03_settings_tab#{tab + 1}"); ov.instance_variable_set(:@done, true) }
      ov.run
    end
    tmenu.dispose
    title_bg.bitmap.dispose; title_bg.dispose

    # 2. Main Menu
    sc = Scene_Menu.new(:default)
    $scene = sc
    RBShot.after(14) { RBShot.snap("v03_menu"); $scene = nil }
    sc.main

    # 3. Character Status (Soul 1_4x.png HD anchor)
    sc = Scene_Status.new(0)
    $scene = sc
    RBShot.after(8) { RBShot.snap("v03_status"); $scene = nil }
    sc.main

    # 4. Inventory
    sc = Scene_Item.new
    $scene = sc
    RBShot.after(8) { RBShot.snap("v03_inventory"); $scene = nil }
    sc.main

    # 5. Skills
    sc = Scene_Skill.new(0)
    $scene = sc
    RBShot.after(8) { RBShot.snap("v03_skills"); $scene = nil }
    sc.main

    # 6. Equipment (list open showing comparison)
    sc = Scene_Equip.new(0)
    $scene = sc
    RBShot.after(4) do
      sc.instance_variable_set(:@in_list, true)
      sc.instance_variable_set(:@cand_idx, 0)
      sc.send(:redraw_all)
      RBShot.after(4) { RBShot.snap("v03_equipment"); $scene = nil }
    end
    sc.main

    # 7. Save & Unified Load (populate slot 0 cleanly + corrupt slot 4 demo)
    Dir.mkdir("Save") unless File.directory?("Save")
    sc_s = Scene_Save.new
    File.open("Save/Yuxue1_0.rxdata", "wb") { |f| sc_s.write_save_data(f) }
    shutil_shot = "Save/shot.png"
    if FileTest.exist?(shutil_shot)
      s_tmp = Bitmap.new(shutil_shot)
      s_tmp.to_file("Save/Yuxue1_0.png")
      s_tmp.dispose
    end
    $scene = sc_s
    RBShot.after(8) { RBShot.snap("v03_save"); $scene = nil }
    sc_s.main

    # Corrupt sample on slot 3 + auto sample
    File.open("Save/Yuxue1_3.rxdata", "wb") { |f| f.write("corrupt_test") }
    RB::Saves.write(RB::Saves::AUTO) if defined?(RB::Saves)
    $game_temp.last_file_index = 0
    sc_l = Scene_Load.new
    $scene = sc_l
    RBShot.after(8) { RBShot.snap("v03_load"); $scene = nil }
    sc_l.main

    # 8. Notify Manager over Scene_Map
    $scene = Scene_Map.new
    ms = Spriteset_Map.new
    RB::UI::Notify.clear_all
    RB.toast("已自动存档 · F8 读取")
    $game_party.gain_item(1, 3)
    $game_party.gain_item(1, 2)
    $game_party.gain_gold(250)
    16.times { ms.update; Graphics.update }
    RBShot.snap("v03_notify")
    RB::UI::Notify.clear_all
    ms.dispose

    # 9. Battle Victory & Battle Defeat Retry Modal
    $game_temp.battle_troop_id = 1
    $game_temp.battleback_name = $game_map.battleback_name
    $game_troop.setup(1)
    bss = Spriteset_Battle.new
    10.times { bss.update; Graphics.update }
    $level_up = 1
    win_res = Window_BattleResult.new(360, 120, [$data_items[1], $data_items[54]])
    win_res.visible = true
    win_res.update
    4.times { bss.update; Graphics.update }
    RBShot.snap("v03_battle_victory")
    win_res.dispose

    modal = RB::UI::BattleDefeatModal.new(save_available: true, z: 26000)
    RBShot.after(4) { RBShot.snap("v03_battle_defeat"); modal.instance_variable_set(:@result, :retry) }
    modal.run
    bss.dispose

    File.write("Done.txt", "PASS v03 shots")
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
    items[-1:-1] = [[59999999, b"RBV03ShotDriver", zlib.compress(CAPTURE_RB.encode("utf-8"))]]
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

    launcher_png = ROOT / "work" / "phase2" / "launcher" / "launcher.png"
    if launcher_png.is_file():
        shutil.copy2(launcher_png, OUT_DIR / "v03_launcher.png")
        print("Copied: v03_launcher.png")


if __name__ == "__main__":
    main()
