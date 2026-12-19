"""Capture v0.4.2 baseline (before-fix) screenshots and diagnostic logs in an isolated copy."""
import os, shutil, subprocess, sys, zlib
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools"))
from export_scripts import ScriptArchive, decode
from build import build, pack

OUT_DIR = ROOT / "docs" / "design" / "screenshots" / "v0.4.2" / "before"
RUN_DIR = ROOT / "work" / "temporary" / "v042_baseline_run"

CAPTURE_RB = r'''
module RBBaseShot
  @log = []
  def self.log(msg)
    @log << msg
    File.open("Baseline.log", "ab") { |f| f.puts(msg) }
  end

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
  alias rb_b042_gfx_update update
  def update
    rb_b042_gfx_update
    RBBaseShot.tick
  end
end

class Scene_Intro
  alias rb_b042_orig_main main
  def main
    Dir.mkdir("Shots") unless File.directory?("Shots")
    File.delete("Baseline.log") if File.file?("Baseline.log")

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

    # 1. Title screen baseline
    sc = Scene_Title.new
    $scene = sc
    RBBaseShot.after(8) { RBBaseShot.snap("before_title"); $scene = nil }
    sc.main

    # 2. Reproduce M005E004P01 exact dialogue + S014 top-right notification!
    RB::ExtState.reset!
    $game_switches[1] = true
    $game_switches[4] = true
    $game_switches[6] = true
    $game_switches[11] = true
    $game_switches[12] = true
    $game_switches[14] = true
    $game_map.setup(5)
    $game_player.moveto(8, 10)
    $game_player.turn_up
    $game_map.update

    $scene = Scene_Map.new
    # Exact EV004 setup using Window_FukiMessage (what Scene_Map actually uses!)
    ms = Spriteset_Map.new
    mw = Window_FukiMessage.new
    $scene.instance_variable_set(:@spriteset, ms)
    $scene.instance_variable_set(:@message_window, mw)
    4.times { ms.update; Graphics.update }

    # Trigger notifications as Scene_Map does when S014 is ON
    RB::ExtState.sync_notifications
    4.times { ms.update; Graphics.update }
    RBBaseShot.log("M005_S014_NOTIFY=#{RB::UI::Notify.snapshot.inspect}")
    RBBaseShot.log("M005_S014_CHARS=#{RB::ExtState.unlocked_characters.map { |c| [c[:def][:id], c[:tier], c[:def][:portrait]] }.inspect}")

    $game_system.message_position = 0
    $game_system.message_frame = 0
    $game_temp.message_text = "饮水思源，昔日在冥使“黑伤”的手下，\n我雷当学会了很多东西。尽管我俩年纪相\n近，我依然如敬兄长般敬重“黑伤”大人。\n"
    $game_temp.message_proc = Proc.new {}
    $game_temp.message_window_showing = true
    $mes_id = 4
    $mes_name = "4"
    ev4 = $game_map.events[4]
    if ev4
      RBBaseShot.log("EV004 map=(#{ev4.x},#{ev4.y}) screen=(#{ev4.screen_x},#{ev4.screen_y})")
    end
    12.times { ms.update; mw.update; Graphics.update }

    px_sp = mw.instance_variable_get(:@name_contents)
    bg_sp = mw.instance_variable_get(:@rb_bg)
    RBBaseShot.log("GFX=#{Graphics.width}x#{Graphics.height} hires=#{RB::UI::HiRes.enabled?}")
    RBBaseShot.log("FUKI_WIN rect=(#{mw.x},#{mw.y},#{mw.width},#{mw.height}) vis=#{mw.visible} tail=#{mw.instance_variable_get(:@rb_has_tail)} side=#{mw.instance_variable_get(:@rb_portrait_side)}")
    if px_sp
      RBBaseShot.log("FUKI_PORTRAIT rect=(#{px_sp.x},#{px_sp.y},#{px_sp.bitmap ? px_sp.bitmap.width : -1},#{px_sp.bitmap ? px_sp.bitmap.height : -1}) vis=#{px_sp.visible}")
    end
    if bg_sp && bg_sp.respond_to?(:sprite) && bg_sp.sprite
      bs = bg_sp.sprite
      RBBaseShot.log("FUKI_BG rect=(#{bs.x},#{bs.y},#{bs.bitmap ? bs.bitmap.width : -1},#{bs.bitmap ? bs.bitmap.height : -1})")
    end
    RBBaseShot.snap("before_M005E004P01")

    # Left-edge dialogue (speaker near left edge)
    mw.terminate_message
    $game_temp.message_text = nil
    $game_temp.message_window_showing = false
    ev4.moveto(2, 7) if ev4
    $game_map.update
    $game_temp.message_text = "饮水思源，昔日在冥使“黑伤”的手下，\n我雷当学会了很多东西。尽管我俩年纪相\n近，我依然如敬兄长般敬重“黑伤”大人。\n"
    $game_temp.message_proc = Proc.new {}
    $game_temp.message_window_showing = true
    $mes_id = 4
    $mes_name = "4"
    12.times { ms.update; mw.update; Graphics.update }
    px_sp = mw.instance_variable_get(:@name_contents)
    RBBaseShot.log("LEFT_EDGE_FUKI rect=(#{mw.x},#{mw.y},#{mw.width},#{mw.height}) portrait=#{px_sp ? [px_sp.x, px_sp.y, px_sp.bitmap.width, px_sp.bitmap.height] : nil}")
    RBBaseShot.snap("before_left_edge_dialogue")

    mw.terminate_message
    $game_temp.message_text = nil
    $game_temp.message_window_showing = false
    $mes_id = nil
    $mes_name = ""
    mw.dispose
    ms.dispose
    RB::UI::Notify.clear_all

    # 3. Character archive showing wrong Zuo Shang portrait + spoiler
    sc = Scene_Characters.new("char_zuoshang")
    $scene = sc
    RBBaseShot.after(8) { RBBaseShot.snap("before_characters_zuoshang"); $scene = nil }
    sc.main

    # 4. Main menu baseline
    $game_map.setup(1)
    $game_player.moveto(11, 7)
    $game_map.update
    ms = Spriteset_Map.new
    4.times { ms.update; Graphics.update }
    Screen.shot
    ms.dispose
    sc = Scene_Menu.new(:map)
    $scene = sc
    RBBaseShot.after(8) { RBBaseShot.snap("before_menu"); $scene = nil }
    sc.main

    # 5. Battle T019 baseline (2 overlapping same-name ghost servants)
    $game_map.setup(1)
    $bgsm = "005-Rain01"
    $game_troop.setup(19)
    $game_temp.in_battle = true
    $game_temp.battle_troop_id = 19
    $game_temp.battle_can_escape = false
    $game_temp.battle_can_lose = true
    $game_system.battle_interpreter.setup($data_troops[19].pages[0].list, 0)
    sc = Scene_Battle.new
    $scene = sc
    RBBaseShot.after(18) do
      ss = sc.instance_variable_get(:@spriteset)
      es = ss ? ss.instance_variable_get(:@enemy_sprites) : []
      RBBaseShot.log("T019_TROOP_ENEMIES=" + $game_troop.enemies.map { |e| [e.index, e.id, e.name, e.screen_x, e.screen_y] }.inspect)
      RBBaseShot.log("T019_SPRITES_ORDER=" + es.each_with_index.map { |sp, i| [i, sp.battler ? sp.battler.index : nil, sp.x, sp.y, sp.ox, sp.oy, sp.src_rect.width, sp.src_rect.height] }.inspect)
      # Start enemy selection if not already
      sc.send(:start_enemy_select) if sc.respond_to?(:start_enemy_select, true)
      4.times { sc.update; Graphics.update }
      RBBaseShot.snap("before_battle_T019")
      $scene = nil
    end
    sc.main

    # 6. Battle T002 baseline (4 enemies)
    $game_troop.setup(2)
    $game_temp.in_battle = true
    $game_temp.battle_troop_id = 2
    $game_temp.battle_can_escape = false
    $game_temp.battle_can_lose = true
    sc = Scene_Battle.new
    $scene = sc
    RBBaseShot.after(18) do
      ss = sc.instance_variable_get(:@spriteset)
      es = ss ? ss.instance_variable_get(:@enemy_sprites) : []
      RBBaseShot.log("T002_TROOP_ENEMIES=" + $game_troop.enemies.map { |e| [e.index, e.id, e.name, e.screen_x, e.screen_y] }.inspect)
      RBBaseShot.log("T002_SPRITES_ORDER=" + es.each_with_index.map { |sp, i| [i, sp.battler ? sp.battler.index : nil, sp.x, sp.y, sp.ox, sp.oy, sp.src_rect.width, sp.src_rect.height] }.inspect)
      sc.send(:start_enemy_select) if sc.respond_to?(:start_enemy_select, true)
      4.times { sc.update; Graphics.update }
      RBBaseShot.snap("before_battle_T002")
      $scene = nil
    end
    sc.main

    File.write("Done.txt", "PASS baseline")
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
    items[-1:-1] = [[59999999, b"RBV042BaselineDriver", zlib.compress(CAPTURE_RB.encode("utf-8"))]]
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
    proc.wait(timeout=120)

    if (RUN_DIR / "Fail.txt").is_file():
        print("FAIL:", (RUN_DIR / "Fail.txt").read_text(encoding="utf-8", errors="replace"))
        sys.exit(1)

    if (RUN_DIR / "Baseline.log").is_file():
        txt = (RUN_DIR / "Baseline.log").read_text(encoding="utf-8", errors="replace")
        (OUT_DIR / "Baseline.log").write_text(txt, encoding="utf-8")
        print("--- Baseline.log ---")
        print(txt)

    shots_dir = RUN_DIR / "Shots"
    if shots_dir.is_dir():
        for p in sorted(shots_dir.glob("*.png")):
            shutil.copy2(p, OUT_DIR / p.name)
            print("Captured:", p.name)


if __name__ == "__main__":
    main()
