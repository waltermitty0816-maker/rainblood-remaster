"""Capture all v0.3.1 live UI screenshots in an isolated copy and build comparison boards."""
import os, shutil, subprocess, sys, zlib
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools"))
from export_scripts import ScriptArchive, decode
from build import assemble, pack, plugin

OUT_DIR = ROOT / "docs" / "design" / "screenshots" / "v0.3.1"
RUN_DIR = ROOT / "work" / "temporary" / "v031_shots_run"
PREVIEW = ROOT / "builds" / "Rainblood-v0.3.1-preview"
ALPHA1 = ROOT / "docs" / "design" / "screenshots" / "alpha1"
FONTS_DIR = Path(os.environ["WINDIR"]) / "Fonts"

CAPTURE_RB = r'''
module RBShot
  def self.snap(name)
    Graphics.update
    s = Graphics.snap_to_bitmap
    (s.hires || s).to_file("Shots/" + name + ".png")
  ensure
    s.dispose if s && !s.disposed?
  end
end

class Scene_Intro
  alias rb_shot_orig_main main
  def main
    Dir.mkdir("Shots") unless File.directory?("Shots")
    rb_shot_orig_main

    # 1. Dialogue bubble (portrait + tail + highlight) & F1 Backlog with real map scene
    $game_map.setup(1)
    $game_player.moveto(9, 17)
    $game_map.update
    map_ss = Spriteset_Map.new
    map_ss.update
    lines = load_data("Data/Map001.rxdata").events[9].pages[0].list
    $game_system.message_position = 2
    $game_system.message_frame = 0
    DialogueBacklog.clear if defined?(DialogueBacklog)

    # First dialogue bubble with character 9 portrait ("那个人" highlight)
    win = Window_FukiMessage.new
    $mes_id = 9
    $mes_name = "3"
    $game_temp.message_text = lines[50, 2].map { |c| c.parameters[0] }.join("\n") + "\n"
    32.times { map_ss.update; win.update; Graphics.update }
    RBShot.snap("v031_dialogue_highlight")
    win.terminate_message
    win.dispose

    # Second dialogue bubble with Soul portrait + character bubble
    win = Window_FukiMessage.new
    $mes_id = -1
    $mes_name = "1"
    $game_temp.message_text = "你是谁？"
    32.times { map_ss.update; win.update; Graphics.update }
    RBShot.snap("v031_dialogue_bubble")
    win.terminate_message
    win.dispose

    # Choice dialogue
    win = Window_FukiMessage.new
    $mes_id = nil
    $mes_name = ""
    $game_temp.choice_start = 0
    $game_temp.choice_max = 2
    $game_temp.choice_cancel_type = 2
    $game_temp.choice_proc = proc { |_| }
    $game_temp.message_text = "游戏指南\n跳过游戏指南\n"
    32.times { map_ss.update; win.update; Graphics.update }
    win.index = 1
    4.times { map_ss.update; win.update; Graphics.update }
    RBShot.snap("v031_dialogue_choice")
    win.terminate_message
    win.dispose

    # F1 Backlog view (using DialogueBacklog.draw with recorded portrait entries)
    bm = Bitmap.new(640, 480)
    rows = DialogueBacklog.wrap_all(bm, 326)
    DialogueBacklog.draw(bm, rows, [rows.size - 1, 0].max, 0)
    sp = Sprite.new
    sp.z = 99999
    sp.bitmap = bm
    Graphics.transition(1)
    RBShot.snap("v031_backlog_f1")
    sp.dispose
    bm.dispose
    map_ss.dispose

    # 2. Title screen (without auto, with auto, and QuickSettingsModal)
    t_sp = Sprite.new
    t_sp.z = 10
    t_sp.bitmap = RPG::Cache.title($data_system.title_name)
    rain = RB::UI::RainLayer.new(25, 44)
    menu = RB::UI::TitleMenu.new(true, false)
    24.times { rain.update(1.0); menu.update; Graphics.update }
    menu.index = 0
    10.times { rain.update(1.0); menu.update; Graphics.update }
    RBShot.snap("v031_title")
    menu.dispose

    menu2 = RB::UI::TitleMenu.new(true, true)
    24.times { rain.update(1.0); menu2.update; Graphics.update }
    RBShot.snap("v031_title_auto")

    modal = RB::UI::QuickSettingsModal.new(24000)
    4.times { Graphics.update }
    RBShot.snap("v031_title_settings")
    modal.dispose
    menu2.dispose
    rain.dispose
    t_sp.bitmap.dispose
    t_sp.dispose

    # 3. Battle screens (main, skill, target, auto 3x, battle dialogue) with real battle1 battleback
    $game_temp.in_battle = true
    $game_temp.battle_troop_id = 19
    $game_temp.battle_can_escape = false
    $game_temp.battle_can_lose = false
    $game_map.setup(1)
    $game_temp.battleback_name = "battle1"
    $game_map.battleback_name = "battle1" if $game_map.respond_to?(:battleback_name=)
    $game_troop.setup(19)
    $game_party.setup_starting_members
    $game_party.actors[0].add_state(20) if $game_party.actors[0]
    sb = Scene_Battle.new
    $scene = sb
    # Setup spriteset & windows without blocking main loop
    sb.instance_variable_set(:@spriteset, Spriteset_Battle.new)
    sb.instance_variable_set(:@party_command_window, Window_PartyCommand.new)
    sb.instance_variable_set(:@actor_command_window, RB::UI::BattleCommandBar.new)
    sb.instance_variable_set(:@status_window, Window_BattleStatus.new)
    sb.instance_variable_set(:@message_window, Window_Message.new)
    sb.instance_variable_set(:@wait_count, 0)
    sb.instance_variable_set(:@rb_auto, false)
    sb.instance_variable_set(:@rb_bars, RB::EnemyBars.new)
    pnl = Sprite.new; pnl.bitmap = Bitmap.new(236, 54); pnl.x = 396; pnl.y = 8; pnl.z = 12000
    sb.instance_variable_set(:@rb_panel, pnl)
    mist = Sprite.new; mist.x = 0; mist.y = 354; mist.z = 3200; mist.bitmap = Bitmap.new(640, 126)
    RB::UI::Draw.bottom_mist(mist.bitmap, 0, 0, 640, 126, max_alpha: 234)
    sb.instance_variable_set(:@rb_bottom_mist, mist)

    ss = sb.instance_variable_get(:@spriteset)
    acw = sb.instance_variable_get(:@actor_command_window)
    stw = sb.instance_variable_get(:@status_window)
    bars = sb.instance_variable_get(:@rb_bars)
    pcw = sb.instance_variable_get(:@party_command_window)
    pcw.active = false; pcw.visible = false
    acw.active = true; acw.visible = true
    stw.visible = true
    sb.instance_variable_set(:@phase, 3)

    16.times { ss.update; acw.update; stw.update; sb.rb_commands; bars.update(ss); Graphics.update }
    RBShot.snap("v031_battle_main")

    # Battle Skill scroll
    hw = Window_Help.new
    sw = Window_Skill.new($game_party.actors[0])
    sb.instance_variable_set(:@skill_window, sw)
    sw.help_window = hw
    sw.active = true; sw.visible = true
    8.times { ss.update; acw.update; sw.update; hw.update; stw.update; sb.rb_commands; bars.update(ss); Graphics.update }
    RBShot.snap("v031_battle_skill")
    sb.instance_variable_set(:@skill_window, nil)
    sw.dispose; hw.dispose

    # Battle Target selection (with brush reticle + expanded enemy readout)
    hw2 = Window_Help.new
    ea = Arrow_Enemy.new(ss.instance_variable_get(:@viewport2))
    ea.help_window = hw2
    sb.instance_variable_set(:@enemy_arrow, ea)
    8.times { ss.update; ea.update; hw2.update; stw.update; sb.rb_commands; bars.update(ss); Graphics.update }
    RBShot.snap("v031_battle_target")
    sb.instance_variable_set(:@enemy_arrow, nil)
    ea.dispose; hw2.dispose

    # Battle Auto 3x
    sb.instance_variable_set(:@rb_auto, true)
    RB::FX.speed = 3
    8.times { ss.update; acw.update; stw.update; sb.rb_commands; bars.update(ss); Graphics.update }
    RBShot.snap("v031_battle_auto3x")
    sb.instance_variable_set(:@rb_auto, false)
    RB::FX.speed = 1

    # Battle top dialogue
    mw = sb.instance_variable_get(:@message_window)
    $game_temp.message_text = "《雨血》中的战斗似乎很简单，但你需要\n选择正确的招式。"
    12.times { ss.update; mw.update; stw.update; bars.update(ss); Graphics.update }
    RBShot.snap("v031_battle_dialogue")

    mw.dispose; stw.dispose; acw.dispose; pcw.dispose; bars.dispose; pnl.bitmap.dispose; pnl.dispose; mist.bitmap.dispose; mist.dispose; ss.dispose
    File.write("Done.txt", "PASS shots")
    exit
  end
end
'''


def main():
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    if RUN_DIR.exists():
        shutil.rmtree(RUN_DIR)
    shutil.copytree(PREVIEW, RUN_DIR)

    # Inject CAPTURE_RB right before final Main script
    items = ScriptArchive((RUN_DIR / "Data" / "Scripts.rxdata").read_bytes()).read()
    cap_item = [59999999, b"RBShotDriver", zlib.compress(CAPTURE_RB.encode("utf-8"))]
    items[-1:-1] = [cap_item]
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

    shots_src = RUN_DIR / "Shots"
    for p in sorted(shots_src.glob("*.png")):
        shutil.copy2(p, OUT_DIR / p.name)
        print("Captured:", p.name)

    # Compose 3-way comparison sheets (v0.2.1 vs v0.3.0-alpha1 vs v0.3.1)
    f_title = ImageFont.truetype(str(FONTS_DIR / "STSONG.TTF"), 18)
    f_cap = ImageFont.truetype(str(FONTS_DIR / "STSONG.TTF"), 14)

    def make_3way(out_name, heading, old_img, a1_img, v31_img, caps):
        board = Image.new("RGBA", (1976, 560), (14, 17, 20, 255))
        d = ImageDraw.Draw(board)
        d.text((20, 12), heading, font=f_title, fill=(240, 241, 236, 255))
        for idx, (im, cap) in enumerate(zip([old_img, a1_img, v31_img], caps)):
            px = 16 + idx * 652
            d.text((px, 44), cap, font=f_cap, fill=(169, 150, 107, 255))
            board.alpha_composite(im.convert("RGBA").resize((640, 480)), (px, 66))
        board.save(OUT_DIR / out_name)

    # Crop v0.2.1 top-left panels from alpha1_*_compare.png (grid coordinates used in alpha1)
    tc = Image.open(ALPHA1 / "alpha1_title_compare.png")
    # Check crop box by detecting dark border or exact layout -> let's use direct alpha1 single shots + compare crops
    # Actually let's inspect exact panel coordinates in alpha1 compare sheets first? Better: build 2x2 compare sheets or exact crops!
    # Wait: let's crop cleanly from alpha1 compare sheets by finding the 640x480 region or use v0.3-alpha1 single PNGs + v0.3.1!
    def find_tl_panel(comp_im: Image.Image) -> Image.Image:
        # alpha1_title_compare.png is ~1316x1030 or similar; crop top-left 640x480 region proportionally
        w, h = comp_im.size
        # Detect top-left panel inside compare image (skip header)
        return comp_im.crop((12, 68, 12 + (w // 2 - 20), 68 + int((w // 2 - 20) * 0.75)))

    old_title = find_tl_panel(Image.open(ALPHA1 / "alpha1_title_compare.png"))
    a1_title = Image.open(ALPHA1 / "alpha1_title.png")
    v31_title = Image.open(OUT_DIR / "v031_title_auto.png")
    make_3way(
        "title_compare_v031.png",
        "《雨血：死镇》标题界面演进对比：原版 v0.2.1 → v0.3.0-alpha1 → v0.3.1（二次艺术重制）",
        old_title, a1_title, v31_title,
        ["原版 v0.2.1：RPG Maker 默认方框", "v0.3.0-alpha1：半透矩形菜单 + 卡片", "v0.3.1：极简开放留白 + 红丝牵引 + 无框续行"]
    )

    old_dlg = find_tl_panel(Image.open(ALPHA1 / "alpha1_dialogue_compare.png"))
    a1_dlg = Image.open(ALPHA1 / "alpha1_dialogue_highlight.png")
    v31_dlg = Image.open(OUT_DIR / "v031_dialogue_highlight.png")
    make_3way(
        "dialogue_compare_v031.png",
        "《雨血：死镇》对白系统演进对比：原版 v0.2.1 → v0.3.0-alpha1 → v0.3.1（二次艺术重制）",
        old_dlg, a1_dlg, v31_dlg,
        ["原版 v0.2.1：白框气泡 + 灰块", "v0.3.0-alpha1：1px 灰框 + 头像套框", "v0.3.1：无硬框漫散水墨云 + 羽化融边头像"]
    )

    old_bat = find_tl_panel(Image.open(ALPHA1 / "alpha1_battle_compare.png"))
    a1_bat = Image.open(ALPHA1 / "alpha1_battle_main.png")
    v31_bat = Image.open(OUT_DIR / "v031_battle_main.png")
    make_3way(
        "battle_compare_v031.png",
        "《雨血：死镇》战斗 HUD 演进对比：原版 v0.2.1 → v0.3.0-alpha1 → v0.3.1（二次艺术重制）",
        old_bat, a1_bat, v31_bat,
        ["原版 v0.2.1：全宽底栏 + 左侧指令窗遮挡", "v0.3.0-alpha1：双矩形积木卡 + 1×涂红 + 误写机制", "v0.3.1：渐隐墨雾 + 残剑杀气槽 + 真实机制"]
    )
    print("Built all 3-way comparison sheets in", OUT_DIR)


if __name__ == "__main__":
    main()
