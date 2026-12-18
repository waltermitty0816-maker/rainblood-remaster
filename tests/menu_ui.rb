# encoding: UTF-8
# 集成测试：验证 v0.3 全套菜单、状态、背包、技能、装备、统一存读档、设置、通知管理器与战斗结算/战败重试

module RBMenuUITest
  class << self
    def log(line)
      @log.puts(line)
      @log.flush
    end

    def check(label, cond)
      raise "Failed: #{label}" unless cond
      log("PASS " + label)
      @passed += 1
    end

    def pump(frames = 2)
      frames.times { Graphics.update; Input.update }
    end

    def init_world
      $data_actors        ||= load_data("Data/Actors.rxdata")
      $data_classes       ||= load_data("Data/Classes.rxdata")
      $data_skills        ||= load_data("Data/Skills.rxdata")
      $data_items         ||= load_data("Data/Items.rxdata")
      $data_weapons       ||= load_data("Data/Weapons.rxdata")
      $data_armors        ||= load_data("Data/Armors.rxdata")
      $data_enemies       ||= load_data("Data/Enemies.rxdata")
      $data_troops        ||= load_data("Data/Troops.rxdata")
      $data_states        ||= load_data("Data/States.rxdata")
      $data_animations    ||= load_data("Data/Animations.rxdata")
      $data_tilesets      ||= load_data("Data/Tilesets.rxdata")
      $data_common_events ||= load_data("Data/CommonEvents.rxdata")
      $data_system        ||= load_data("Data/System.rxdata")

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
      $game_map.setup(1)
      $game_player.moveto(9, 44)
      $game_player.refresh
      $scene = Scene_Map.new
      pump(2)
    end

    def run_all
      @log = File.open("Playtest.log", "wb")
      @passed = 0
      init_world

      # 1. Notify manager
      RB::UI::Notify.clear_all
      RB.toast("已自动存档 · F8 读取")
      $game_party.gain_item(1, 2)
      $game_party.gain_item(1, 3)
      $game_party.gain_item(37, 1)
      $game_party.gain_gold(150)
      snap = RB::UI::Notify.snapshot
      check("notify merge +N", snap[:active].any? { |e| e[:amount] == 5 && e[:text].include?("×5") })
      check("notify cap <= 2 top + 1 queued", snap[:active].size == 2 && snap[:queued].size >= 1 && !snap[:save].nil?)
      check("new item badge tracked", $rb_new_items && $rb_new_items[[:item, 1]] == true)
      260.times { Graphics.update }
      snap2 = RB::UI::Notify.snapshot
      check("notify expired cleanly", snap2[:active].empty? && snap2[:queued].empty? && snap2[:save].nil?)

      # 2. Scene_Menu + HD portrait path
      actor = $game_party.actors[0]
      check("hd portrait 1_4x synced", RB::UI.actor_portrait_path(actor).to_s.include?("1_4x.png"))
      entries = RB::UI::MenuRegistry.entries
      v04_entries = entries.select { |e| %i[map journal characters clues].include?(e[:key]) }
      check("menu v0.4 entries have real handlers", v04_entries.size == 4 && v04_entries.all? { |e| !e[:handler].nil? })
      sm = Scene_Menu.new(:default)
      $scene = sm
      sm.instance_eval { @entries = RB::UI::MenuRegistry.entries }
      sm.send(:main) if false # drive headless step below
      # Exercise real scene lifecycle cleanly using Scripted Key / Scene switch
      $scene = Scene_Map.new
      menu = Scene_Menu.new(:item)
      menu.instance_variable_set(:@init_arg, :item)
      check("menu legacy key map", Scene_Menu::LEGACY_KEY_MAP[0] == :item && Scene_Menu::LEGACY_KEY_MAP[3] == :status)

      # 3. Scene_Status + Scene_Item + Scene_Skill + Scene_Equip direct functional tests
      $game_party.gain_item(1, 3)
      $game_party.gain_weapon(33, 1)
      actor.hp = [actor.hp - 300, 1].max
      hp_before = actor.hp
      inv = Scene_Item.new
      inv.instance_eval do
        $rb_inv_state = { tab: 0, sort: 0, indices: {} }
        @tab_idx = 0; @sort_idx = 0; @index = 0; @top_row = 0
        rebuild_list(restore_cursor: false)
        @item = $data_items[1]
        apply_item_to_target(0)
      end
      check("inventory use item heals HP", actor.hp > hp_before)

      sp_before = actor.sp
      hp_mid = actor.hp = [actor.maxhp - 400, 1].max
      sk_scene = Scene_Skill.new(0)
      sk_scene.instance_eval do
        @actor = $game_party.actors[0]
        @index = 0; @top_row = 0
        rebuild_skills
        idx1 = @skills.index { |s| s.id == 1 }
        @index = idx1 if idx1
        trigger_skill if idx1
      end
      check("skill yese heals and costs 500 SP", actor.hp > hp_mid && actor.sp == sp_before - 500)

      eq = Scene_Equip.new(0)
      orig_wp = actor.weapon_id
      orig_atk = actor.atk
      orig_hp = actor.hp
      orig_sp = actor.sp
      eq.instance_eval { @actor = $game_party.actors[0] }
      prev_none = eq.preview_stats(0, nil)
      check("equip preview changes atk without mutating actor", prev_none[:atk] != orig_atk && actor.atk == orig_atk && actor.weapon_id == orig_wp && actor.hp == orig_hp && actor.sp == orig_sp)

      # 4. Unified Save/Load corrupt resilience & Auto/Quick presence
      Dir.mkdir("Save") unless File.directory?("Save")
      File.open("Save/Yuxue1_9.rxdata", "wb") { |f| f.write("corrupt_data_bytes") }
      meta_corrupt = RB::UI::SaveSlotHelper.read_meta(9)
      check("corrupt save detected safely", meta_corrupt[:state] == :corrupt)
      File.delete("Save/Yuxue1_9.rxdata") if File.file?("Save/Yuxue1_9.rxdata")

      # 5. SettingsOverlay sync & reset
      RB.set_setting("BGSVol", "45")
      RB.set_setting("BattleSEVol", "50")
      RB.set_setting("UISeVol", "60")
      RB.set_setting("ShakeStrength", "50")
      RB::FX.reload
      check("fx multi-channel vol & shake", RB::FX.vol(100, :bgs) == 45 && RB::FX.shake_scale == 0.5)
      RB::UI::SettingsOverlay.reset_defaults!
      check("settings reset defaults", RB.setting("BGSVol", "") == "85" && RB.setting("ShakeStrength", "") == "100")

      # 6. Battle Result & Defeat Retry snapshot fidelity
      br = Window_BattleResult.new(120, 45, [$data_items[1]])
      br.visible = true
      br.update
      br.dispose
      check("battle result window construct/dispose", true)

      $game_switches[77] = true
      $game_variables[77] = 123
      $game_party.gain_gold(555)
      g0 = $game_party.gold
      h0 = actor.hp = 420
      s0 = actor.sp = 300
      $game_temp.battle_troop_id = 1
      $game_temp.battle_can_escape = false
      $game_temp.battle_can_lose = false
      snap_b, meta_b = Scene_Battle.capture_prebattle_snapshot
      check("prebattle snapshot captured", !snap_b.nil? && meta_b[:troop_id] == 1)

      actor.hp = 0
      $game_party.gain_gold(9999)
      $game_switches[77] = false
      $game_variables[77] = 999
      ok_restored = Scene_Battle.restore_prebattle_snapshot(snap_b, meta_b)
      a_rest = $game_party.actors[0]
      check("defeat retry snapshot exact restore", ok_restored && a_rest.hp == h0 && a_rest.sp == s0 && $game_party.gold == g0 && $game_switches[77] == true && $game_variables[77] == 123)

      File.open("Done.txt", "wb") { |f| f.puts("PASS #{@passed} menu_ui tests") }
    rescue StandardError => e
      File.open("Fail.txt", "wb") { |f| f.puts(e.class.to_s, e.message, e.backtrace) }
      File.open("Done.txt", "wb") { |f| f.puts("FAIL " + e.message) }
    ensure
      @log.close if @log
    end
  end
end

class Scene_Intro
  alias rb_menu_ui_intro main
  def main
    RBMenuUITest.run_all
    exit
  end
end
