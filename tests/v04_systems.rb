# encoding: UTF-8
# 集成测试：验证 v0.4 扩展存档(.rbext.json)、绝对无剧透读旧档、屏蔽测试图、可探索地图、手记、人物志、关系图、线索与探索提示

module RBV04Test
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
      RB::ExtState.reset!
      $game_map.setup(1)
      $game_player.moveto(9, 44)
      $game_player.refresh
      $scene = Scene_Map.new
    end

    def run_all
      @log = File.open("Playtest.log", "wb")
      @passed = 0
      init_world

      # 1. Early-game non-spoiler baseline & system_test/cutscene map filtering
      RB::ExtState.record_map(63)
      RB::ExtState.record_map(11)
      RB::ExtState.record_map(4)
      RB::ExtState.record_map(40)
      check("system/cutscene maps never recorded", RB::ExtState.explored_maps == [1])
      check("early journal only J01", RB::ExtState.unlocked_journal.map { |j| j[:id] } == ["J01"])
      check("early characters only char_soul", RB::ExtState.unlocked_characters.map { |c| c[:def][:id] } == ["char_soul"])
      check("early clues empty", RB::ExtState.unlocked_clues.empty?)
      check("early relationships empty", RB::ExtState.unlocked_relationships.empty?)

      # Save Slot 0 (early save)
      Dir.mkdir("Save") unless File.directory?("Save")
      sc_s = Scene_Save.new
      File.open("Save/Yuxue1_0.rxdata", "wb") { |f| sc_s.write_save_data(f) }
      check("slot 0 sidecar created", File.file?("Save/Yuxue1_0.rbext.json"))

      # 2. Advance to mid-game & save Slot 1
      [1, 4, 6, 7, 11, 12, 14, 21, 23, 25, 29].each { |s| $game_switches[s] = true }
      [34, 35, 37].each { |it| $game_party.gain_item(it, 1) }
      [2, 3, 5, 26, 27, 28, 33].each { |m| RB::ExtState.record_map(m) }
      RB::ExtState.record_event(1, 30)
      RB::ExtState.add_marker(28, "林道截信点", icon: "pin")
      check("mid-game journal J01..J06", RB::ExtState.unlocked_journal.size >= 6)
      check("mid-game characters include zuoshang/leidan/lengtu",
            (%w[char_soul char_girl char_zuoshang char_leidan char_lengtu] - RB::ExtState.unlocked_characters.map { |c| c[:def][:id] }).empty?)
      check("mid-game clues include 01/02/04/05",
            (%w[CLUE_01_HERBAL_MED CLUE_02_PRESCRIPTION CLUE_04_SECRET_LETTER CLUE_05_SNAKE_STATUE] - RB::ExtState.unlocked_clues.map { |c| c[:id] }).empty?)
      check("mid-game relationships unlocked", RB::ExtState.unlocked_relationships.size >= 5)

      File.open("Save/Yuxue1_1.rxdata", "wb") { |f| sc_s.write_save_data(f) }
      check("slot 1 sidecar created", File.file?("Save/Yuxue1_1.rbext.json"))

      # 3. CRITICAL ANTI-SPOILER: Load early Slot 0 after mid-game state -> ZERO leakage!
      sc_l = Scene_Load.new
      File.open("Save/Yuxue1_0.rxdata", "rb") { |f| sc_l.read_save_data(f) }
      check("load early slot resets explored_maps to [1]", RB::ExtState.explored_maps == [1])
      check("load early slot hides future journal", RB::ExtState.unlocked_journal.map { |j| j[:id] } == ["J01"])
      check("load early slot hides future characters", RB::ExtState.unlocked_characters.map { |c| c[:def][:id] } == ["char_soul"])
      check("load early slot hides future clues", RB::ExtState.unlocked_clues.empty?)
      check("load early slot hides future relationships", RB::ExtState.unlocked_relationships.empty?)
      check("load early slot clears future markers", RB::ExtState.custom_markers.empty?)

      # 4. Reload Slot 1 -> restores markers & explored maps cleanly
      File.open("Save/Yuxue1_1.rxdata", "rb") { |f| sc_l.read_save_data(f) }
      check("reload slot 1 restores custom marker", RB::ExtState.markers_for_map(28).size == 1)
      check("reload slot 1 restores investigated event", RB::ExtState.investigated?(1, 30))

      # 5. Legacy save fallback (no .rbext.json sidecar) -> deterministic rebuild without crash
      File.delete("Save/Yuxue1_1.rbext.json") if File.file?("Save/Yuxue1_1.rbext.json")
      File.delete("Save/Yuxue1_1.rbext.json.bak") if File.file?("Save/Yuxue1_1.rbext.json.bak")
      File.open("Save/Yuxue1_1.rxdata", "rb") { |f| sc_l.read_save_data(f) }
      check("legacy rebuild restores journal & clues", RB::ExtState.unlocked_journal.size >= 6 && RB::ExtState.unlocked_clues.size >= 3)
      check("legacy rebuild includes hub maps", RB::ExtState.explored_maps.include?(1) && RB::ExtState.explored_maps.include?(28))

      # 6. Tampered binding fingerprint rejected safely
      bad_json = RB::MiniJSON.dump({
        "schema_version" => 1, "save_kind" => "manual", "slot_index" => 0,
        "binding" => { "save_count" => 9999, "magic_number" => 0, "frame_count" => 0, "map_id" => 39, "actor1_level" => 99 },
        "explored_maps" => [1, 2, 3, 39], "investigated_events" => [], "custom_map_markers" => []
      })
      File.open("Save/Yuxue1_0.rbext.json", "wb") { |f| f.write(bad_json) }
      File.open("Save/Yuxue1_0.rxdata", "rb") { |f| sc_l.read_save_data(f) }
      check("tampered sidecar rejected without leaking Map39", !RB::ExtState.explored_maps.include?(39))

      # 7. ExploreHintsOverlay lifecycle check
      eh = RB::UI::ExploreHintsOverlay.new
      eh.update
      eh.dispose
      check("explore hints overlay lifecycle", true)

      File.open("Done.txt", "wb") { |f| f.puts("PASS #{@passed} v04_systems tests") }
    rescue StandardError => e
      File.open("Fail.txt", "wb") { |f| f.puts(e.class.to_s, e.message, e.backtrace) }
      File.open("Done.txt", "wb") { |f| f.puts("FAIL " + e.message) }
    ensure
      @log.close if @log
    end
  end
end

class Scene_Intro
  alias rb_v04_test_intro main
  def main
    RBV04Test.run_all
    exit
  end
end
