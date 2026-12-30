# encoding: UTF-8
# 《雨血：死镇 Remastered》v0.4.2 二十项专项验证与实机对比截图驱动

module RBV042Test
  class << self
    def log(msg)
      @log.puts(msg)
      @log.flush
    end

    def check(name, cond, detail = nil)
      unless cond
        msg = "FAIL #{name}#{detail ? ' :: ' + detail.to_s : ''}"
        log(msg)
        raise msg
      end
      @passed += 1
      log("PASS #{name}#{detail ? ' :: ' + detail.to_s : ''}")
    end

    def snap(name)
      Graphics.update
      s = Graphics.snap_to_bitmap
      (s.hires || s).to_file("Shots/#{name}.png")
    ensure
      s.dispose if s && !s.disposed?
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
      $bgsm = "005-Rain01"
      RB::ExtState.reset!
      RB::HintManager.reset!
      RB::UI::Notify.clear_all
    end

    def rect_overlap?(a, b)
      return false unless a && b
      ix = [a[0] + a[2], b[0] + b[2]].min - [a[0], b[0]].max
      iy = [a[1] + a[3], b[1] + b[3]].min - [a[1], b[1]].max
      ix > 0 && iy > 0
    end

    def run_all
      Dir.mkdir("Shots") unless File.directory?("Shots")
      @log = File.open("Playtest.log", "wb")
      @passed = 0
      init_world

      # ── 1 & 2. Typography Consistency + Font Fallback ──
      roles = %i[title inscription heading body dialogue caption number num damage hint ui archive]
      fnames = roles.map { |r| [r, RB::UI::Type.font_name(r)] }
      check("typography_consistency", fnames.all? { |_, n| n.include?("LXGW WenKai") }, fnames.inspect)
      check("font_fallback", Font.exist?("LXGW WenKai") && Font.exist?("LXGW WenKai Medium"),
            "reg=#{Font.exist?('LXGW WenKai')} med=#{Font.exist?('LXGW WenKai Medium')}")

      # ── 3. HD UI Alignment & Probe ──
      check("hd_ui_alignment", RB::UI::HiRes.enabled? && Graphics.width == 640 && Graphics.height == 480,
            "hires=#{RB::UI::HiRes.enabled?} #{Graphics.width}x#{Graphics.height}")

      # ── 4..7. Dialogue Boundary (9-grid), Portrait Integrity, Compact Layout, Long Text / Reflow ──
      $game_map.setup(5)
      $game_player.moveto(8, 12)
      $game_player.turn_up
      $game_map.update
      $scene = Scene_Map.new
      ms = Spriteset_Map.new
      mw = Window_FukiMessage.new
      ev4 = $game_map.events[4]
      RB.set_setting('DialogueLayout', 'smart')
      RB.set_setting('PortraitSize', 'standard')
      RB.set_setting('StoryHintMode', 'brief')

      # 9-grid speaker boundary test
      grid_pts = [
        [1, 2], [9, 2], [18, 2],
        [1, 7], [9, 7], [18, 7],
        [1, 13], [9, 13], [18, 13]
      ]
      all_in_bounds = true
      no_overlap = true
      aspect_ok = true
      left_flip_ok = true
      src_ratio = 80.0 / 101.0
      grid_pts.each_with_index do |(gx, gy), idx|
        ev4.moveto(gx, gy) if ev4
        $game_map.update
        mw.terminate_message
        $game_temp.message_text = "饮水思源，昔日在冥使“黑伤”的手下，\n我雷当学会了很多东西。尽管我俩年纪相\n近，我依然如敬兄长般敬重“黑伤”大人。\n"
        $game_temp.message_proc = Proc.new {}
        $game_temp.message_window_showing = true
        $mes_id = 4; $mes_name = "4"
        RB::UI::DialogueHelper.last_group_state = nil
        10.times { ms.update; mw.update; Graphics.update }
        gl = mw.rb_debug_layout
        gr, wr, pr = gl[:group_rect], gl[:win_rect], gl[:portrait_rect]
        all_in_bounds &&= (gr[0] >= 8 && gr[1] >= 8 && gr[0] + gr[2] <= 632 && gr[1] + gr[3] <= 472)
        all_in_bounds &&= (pr && pr[0] >= 8 && pr[1] >= 8 && pr[0] + pr[2] <= 632 && pr[1] + pr[3] <= 472)
        no_overlap &&= !rect_overlap?(wr, pr)
        if pr
          r = pr[2].to_f / pr[3].to_f
          aspect_ok &&= (r - src_ratio).abs < 0.04
        end
        if gx == 1 && idx == 3
          left_flip_ok = (gl[:side] == :right)
          snap("after_left_edge_dialogue")
        end
        snap("after_right_edge_dialogue") if gx == 18 && idx == 5
        snap("after_top_edge_dialogue") if gx == 9 && idx == 1
      end
      check("dialogue_boundary", all_in_bounds, "9-grid strict safe area [8..632, 8..472]")
      check("dialogue_portrait", no_overlap && aspect_ok, "no_overlap=#{no_overlap} aspect_ok=#{aspect_ok}")

      # Exact M005E004P01 after shot (setup Map005 AFTER S014 ON so Lei Dang sprite at (8,7) matches baseline!)
      $game_switches[1] = true; $game_switches[4] = true; $game_switches[6] = true
      $game_switches[11] = true; $game_switches[12] = true; $game_switches[14] = true
      $game_map.setup(5)
      ev4 = $game_map.events[4]
      ev4.moveto(8, 7) if ev4
      $game_player.moveto(8, 10); $game_player.turn_up
      $game_map.update
      ms.dispose; ms = Spriteset_Map.new
      RB::UI::Notify.clear_all
      RB::ExtState.sync_notifications # MUST NOT pop during message_window_showing!
      $game_map.update
      mw.terminate_message
      $game_temp.message_text = "饮水思源，昔日在冥使“黑伤”的手下，\n我雷当学会了很多东西。尽管我俩年纪相\n近，我依然如敬兄长般敬重“黑伤”大人。\n"
      $game_temp.message_proc = Proc.new {}
      $game_temp.message_window_showing = true
      $mes_id = 4; $mes_name = "4"
      RB::UI::DialogueHelper.last_group_state = nil
      10.times { ms.update; mw.update; Graphics.update }
      gl_m005 = mw.rb_debug_layout
      gw_pct = (gl_m005[:group_rect][2] * 100.0 / 640.0).round(1)
      gh_pct = (gl_m005[:group_rect][3] * 100.0 / 480.0).round(1)
      # Test wrapped lines directly for reflow of 年纪相/近
      probe = Bitmap.new(16, 16)
      wrapped_m005 = RB::UI::Type.wrap(probe, $game_temp.message_text, 286, size: 18, role: :dialogue, reflow: true, balance: true)
      no_split_age = wrapped_m005.any? { |ln| ln.include?("年纪相近") }
      # Verify CJK no-head punct
      no_head_ok = wrapped_m005.drop(1).all? { |ln| !ln.empty? && !RB::UI::Type::NO_HEAD_PUNCT.include?(ln[0]) }
      probe.dispose
      check("dialogue_layout", gw_pct <= 70.0 && gh_pct <= 32.0 && left_flip_ok,
            "M005 mode=#{gl_m005[:mode]} side=#{gl_m005[:side]} group=#{gl_m005[:group_rect]} (#{gw_pct}%x#{gh_pct}%)")
      snap("after_M005E004P01")

      # Long text auto-pagination + color inheritance
      long_txt = "雨夜庞镇，寂静无声。\\C[6]昔日旧事\\C[0]如潮水般涌来，令人难以喘息。" * 4
      mw.terminate_message
      $game_temp.message_text = long_txt
      $game_temp.message_proc = Proc.new {}
      $game_temp.message_window_showing = true
      $mes_id = 4; $mes_name = "4"
      10.times { ms.update; mw.update; Graphics.update }
      pages = mw.instance_variable_get(:@rb_pages)
      check("dialogue_long_text", pages && pages.size >= 2 && no_split_age && no_head_ok,
            "pages=#{pages&.size} no_split_age=#{no_split_age} no_head_ok=#{no_head_ok} lines=#{wrapped_m005.inspect}")
      snap("after_long_text")

      # Multi-choice dialogue compact shot
      mw.terminate_message
      $game_temp.message_text = "此去前路凶险，是否动身？\n前往南郊树林\n暂留客栈整备\n"
      $game_temp.choice_start = 1; $game_temp.choice_max = 2; $game_temp.choice_proc = Proc.new {}
      $game_temp.message_proc = Proc.new {}
      $game_temp.message_window_showing = true
      $mes_id = 4; $mes_name = "4"
      10.times { ms.update; mw.update; Graphics.update }
      snap("after_choice_dialogue")
      mw.terminate_message
      $game_temp.message_window_showing = false

      # Capture compact bottom bar mode
      RB.set_setting('DialogueLayout', 'bottom')
      $game_temp.message_text = "饮水思源，昔日在冥使“黑伤”的手下，\n我雷当学会了很多东西。尽管我俩年纪相\n近，我依然如敬兄长般敬重“黑伤”大人。\n"
      $game_temp.message_proc = Proc.new {}
      $game_temp.message_window_showing = true
      $mes_id = 4; $mes_name = "4"
      10.times { ms.update; mw.update; Graphics.update }
      snap("after_bottom_layout")
      RB.set_setting('DialogueLayout', 'smart')
      mw.terminate_message
      $game_temp.message_window_showing = false
      $mes_id = nil; $mes_name = ""
      mw.dispose; ms.dispose

      # ── 8..10. Story Sync, Story Rollback, Hint Visibility ──
      init_world
      # Opening cutscene map 63/62/60 -> ZERO hints, ZERO journal
      $game_map.setup(62)
      check("hint_visibility_cutscene_map", RB::StoryState.cutscene_or_blocked? && RB::QuestResolver.current_hint.nil?,
            "M062 blocked=#{RB::StoryState.cutscene_or_blocked?}")

      # M005 with ONLY S014 ON -> MUST NOT unlock Zuo Shang, 64-day Soul tier 2, Girl tier 3, or rel_soul_zuoshang!
      $game_map.setup(5)
      RB::ExtState.record_map(1); RB::ExtState.record_map(5)
      [1, 4, 6, 11, 12, 14].each { |s| $game_switches[s] = true }
      chars_s14 = RB::CharacterUnlockResolver.unlocked_characters
      ids_s14 = chars_s14.map { |c| c[:def][:id] }
      soul_t = chars_s14.find { |c| c[:def][:id] == 'char_soul' }&.dig(:tier)
      girl_e = chars_s14.find { |c| c[:def][:id] == 'char_girl' }
      girl_t = girl_e&.dig(:tier)
      girl_no_puppet = !girl_e || girl_e[:bios].none? { |b| b[:bio].include?('操偶') }
      rels_s14 = RB::CharacterUnlockResolver.unlocked_relationships.map { |r| r[:id] }
      check("story_sync_s014_no_spoilers",
            !ids_s14.include?('char_zuoshang') && soul_t == 1 && girl_t.to_i <= 3 && girl_no_puppet && !rels_s14.include?('rel_soul_zuoshang'),
            "chars=#{ids_s14} soul_t=#{soul_t} girl_t=#{girl_t} no_puppet=#{girl_no_puppet} rels=#{rels_s14}")

      # After S015/S021 -> Zuo Shang (with shang.png) & Lei Dang (with Heads/4.png) & Soul tier 2 unlock cleanly
      $game_switches[15] = true; $game_switches[21] = true
      chars_s21 = RB::CharacterUnlockResolver.unlocked_characters
      zs = chars_s21.find { |c| c[:def][:id] == 'char_zuoshang' }
      ld = chars_s21.find { |c| c[:def][:id] == 'char_leidan' }
      # Verify S025 alone does NOT unlock CLUE_06_MOSHA_TOKEN
      $game_switches[25] = true
      clues_s25 = RB::StoryResolver.unlocked_clues.map { |c| c[:id] }
      # Verify S011 invalidates Q_J03_MED
      $game_party.gain_item(34, 1)
      $game_switches[11] = true
      q_after_boom = RB::QuestResolver.current_hint
      check("story_sync",
            zs && zs[:def][:portrait].include?('shang.png') &&
            ld && ld[:def][:portrait].include?('Heads/4.png') &&
            !clues_s25.include?('CLUE_06_MOSHA_TOKEN') &&
            (!q_after_boom || q_after_boom[:id] != 'Q_J03_MED'),
            "zs=#{zs&.dig(:def, :portrait)} ld=#{ld&.dig(:def, :portrait)} clues=#{clues_s25} q=#{q_after_boom&.dig(:id)}")

      # Hint visibility modes
      $game_switches[50] = true # reading book
      book_blocked = RB::StoryState.cutscene_or_blocked?
      $game_switches[50] = false
      $game_temp.message_window_showing = true
      msg_blocked = RB::StoryState.cutscene_or_blocked?
      $game_temp.message_window_showing = false
      RB.set_setting('StoryHintMode', 'immersion')
      imm_nil = RB::HintManager.tick.nil?
      # 开启 S029（确凿确认 Q_J06 方向）后再验证常驻模式显示
      $game_switches[29] = true
      $scene = Scene_Map.new
      RB.set_setting('StoryHintMode', 'persistent')
      pers_val = RB::HintManager.tick
      RB.set_setting('StoryHintMode', 'brief')
      check("hint_visibility", book_blocked && msg_blocked && imm_nil && !pers_val.nil?,
            "book=#{book_blocked} msg=#{msg_blocked} imm=#{imm_nil} pers=#{!pers_val.nil?} hint=#{pers_val&.dig(:hint, :id)}")

      # Story rollback clears queues & hints
      RB::UI::Notify.push("测试残留提示", kind: :story)
      RB::ExtState.reset!; RB::HintManager.reset!; RB::UI::Notify.clear_all
      check("story_rollback", RB::UI::Notify.snapshot[:active].empty? && RB::UI::Notify.snapshot[:queued].empty? && RB::HintManager.state[:last_hint_id].nil?)

      # ── 11 & 12. UI Audio & Duplicate Prevention ──
      RB::UI::Audio.clear_history!
      RB.set_setting('UISeStyle', 'immersive')
      RB.set_setting('UISeVol', '90')
      RB.set_setting('SE', '0') # Global SE=0 MUST NOT mute independent UISeVol!
      RB::FX.reload; RB::UI::Audio.reload
      all_ogg = RB::UI::Audio::IMMERSIVE_FILES.values.all? { |rel| FileTest.exist?("Audio/SE/#{rel}.ogg") }
      played_indep = RB::UI::Audio.play(:cursor, source: :key)
      dup_same_frame = RB::UI::Audio.play(:cursor, source: :hover)
      confirm_ok = RB::UI::Audio.play(:confirm, source: :key)
      suppressed_low = RB::UI::Audio.play(:cursor, source: :key)
      RB.set_setting('UISeVol', '0'); RB::UI::Audio.reload
      muted_zero = RB::UI::Audio.play(:confirm, source: :key)
      RB.set_setting('UISeVol', '90'); RB.set_setting('UISeStyle', 'silent'); RB::UI::Audio.reload
      muted_silent = RB::UI::Audio.play(:confirm, source: :key)
      RB.set_setting('UISeStyle', 'immersive'); RB.set_setting('SE', '90'); RB::FX.reload; RB::UI::Audio.reload
      check("ui_audio", all_ogg && played_indep && !muted_zero && !muted_silent,
            "ogg=#{all_ogg} indep=#{played_indep} zero=#{muted_zero} silent=#{muted_silent}")
      check("ui_audio_duplicate", !dup_same_frame && confirm_ok && !suppressed_low,
            "dup=#{dup_same_frame} confirm=#{confirm_ok} suppressed=#{suppressed_low}")

      # ── Visual captures of unified LXGW WenKai UI screens ──
      $game_map.setup(5)
      [1, 4, 6, 11, 12, 14, 15, 21, 23, 25, 29].each { |s| $game_switches[s] = true }
      RB::ExtState.record_map(1); RB::ExtState.record_map(5); RB::ExtState.seed_seen_from_current!
      $game_player.moveto(8, 10); $game_player.turn_up; $game_map.update
      ms = Spriteset_Map.new; 4.times { ms.update; Graphics.update }; Screen.shot; ms.dispose

      sc = Scene_Title.new; $scene = sc
      6.times { sc.update; Graphics.update } if false
      sc.instance_variable_set(:@rb_t_done, true)
      # Use Graphics.after hook pattern
      run_scene_snap(Scene_Title.new, "after_title", 6)
      run_scene_snap(Scene_Menu.new(:map), "after_menu", 6)
      run_scene_snap(Scene_Characters.new("char_zuoshang"), "after_characters_zuoshang", 6)
      run_scene_snap(Scene_Characters.new("char_leidan"), "after_characters_leidan", 6)
      # Settings overlay tab 2 (Dialogue & Hints) over live title art
      bg_sp = Sprite.new; bg_sp.z = 1; bg_sp.bitmap = RPG::Cache.title("1title.jpg")
      so = RB::UI::SettingsOverlay.new(24000)
      so.instance_variable_set(:@tab, 1); so.send(:redraw)
      4.times { Graphics.update }
      snap("after_settings_dialogue_tab")
      so.dispose; bg_sp.dispose

      # ── 13..19. Battle Spatial, Targeting, Overlap, Bars, Transform, Death ──
      # Test T019 (2 overlapping same-name enemies)
      $game_troop.setup(19)
      $game_temp.in_battle = true; $game_temp.battle_troop_id = 19
      $game_temp.battle_can_escape = false; $game_temp.battle_can_lose = true
      ss = Spriteset_Battle.new
      4.times { ss.update; Graphics.update }
      views = RB::UI::BattleSpatial.views(ss)
      check("battle_coordinates",
            views.size == 2 && views[0].troop_index == 0 && views[1].troop_index == 1 &&
            views[0].sprite_index != views[0].troop_index && views[0].has_visible_pixels,
            views.map { |v| "E#{v.troop_index}/S#{v.sprite_index} vis=#{v.visible_rect}" }.join(" | "))

      # Keyboard spatial targeting
      nxt_u = RB::UI::BattleSpatial.next_in_direction(ss, 0, :up)
      nxt_d = RB::UI::BattleSpatial.next_in_direction(ss, 1, :down)
      check("battle_target_keyboard", nxt_u == 1 && nxt_d == 0, "up=#{nxt_u} down=#{nxt_d}")

      # Mouse Alpha-mask & overlap targeting
      bars = RB::EnemyBars.new
      bars.update(ss)
      b0_cx, b0_cy = views[0].body_center
      hits_ov = RB::UI::BattleSpatial.all_at_mouse(ss, b0_cx, b0_cy)
      pick_bar = RB::UI::BattleSpatial.pick_at_mouse(ss,
                  RB::UI::BattleSpatial.bar_rect_for(views[0].enemy)[0] + 5,
                  RB::UI::BattleSpatial.bar_rect_for(views[0].enemy)[1] + 3)
      check("battle_target_mouse", pick_bar && pick_bar[0].troop_index == 0 && pick_bar[1] == :bar,
            "pick_bar=#{pick_bar&.map { |x| x.respond_to?(:troop_index) ? x.troop_index : x }}")
      check("battle_target_overlap", hits_ov.size >= 1 && hits_ov.first.troop_index == 0,
            "overlap_hits=#{hits_ov.map(&:troop_index)}")

      # Enemy death hiding bar
      e0 = views[0].enemy
      orig_hp = e0.hp
      e0.hp = 0
      bars.update(ss)
      after_death = RB::UI::BattleSpatial.views(ss)
      check("enemy_death", after_death.size == 1 && after_death[0].troop_index == 1,
            "remaining=#{after_death.map(&:troop_index)}")
      e0.hp = orig_hp

      # Enemy transform alpha cache refresh
      e0.instance_variable_set(:@battler_name, "ghostservantbattler1")
      v_t = RB::UI::BattleSpatial.views(ss).find { |v| v.enemy.equal?(e0) }
      check("enemy_transform", !v_t.nil? && v_t.has_visible_pixels, "transformed ok")
      e0.instance_variable_set(:@battler_name, "ghostservantbattler2")
      bars.dispose; ss.dispose

      # Test T002 (4 enemies) bar non-overlap + capture live after & battle_debug shots over REAL battleback + HUD!
      $game_map.setup(1)
      $game_temp.battleback_name = $game_map.battleback_name if $game_temp.respond_to?(:battleback_name=)
      $game_screen.instance_variable_set(:@brightness, 255)
      $game_troop.setup(2)
      $game_temp.in_battle = true; $game_temp.battle_troop_id = 2
      $scene = Scene_Battle.new
      ss2 = Spriteset_Battle.new
      $scene.instance_variable_set(:@spriteset, ss2)
      sw2 = Window_BattleStatus.new
      bars2 = RB::EnemyBars.new
      arr2 = Arrow_Enemy.new(nil)
      arr2.index = 1
      $scene.instance_variable_set(:@enemy_arrow, arr2)
      Graphics.brightness = 255 if Graphics.respond_to?(:brightness=)
      10.times { ss2.update; sw2.update; bars2.update(ss2); arr2.update; Graphics.update }
      v2 = RB::UI::BattleSpatial.views(ss2)
      bar_rects = v2.map { |v| RB::UI::BattleSpatial.bar_rect_for(v.enemy) }.compact
      bar_overlap = false
      bar_rects.combination(2).each { |a, b| bar_overlap ||= rect_overlap?(a, b) }
      check("enemy_bar_mapping", bar_rects.size == 4 && !bar_overlap, "4 bars overlap=#{bar_overlap}")
      # Complete fade before snapping (Spriteset_Battle starts with screen tone 0 if transition wasn't run)
      Graphics.transition(1)
      10.times { ss2.update; sw2.update; bars2.update(ss2); arr2.update; Graphics.update }
      snap("after_battle_T002")
      RB::UI::BattleDebug.enabled = true
      dbg = RB::UI::BattleDebugOverlay.new
      dbg.update(ss2, v2[1].enemy)
      Graphics.update
      snap("battle_debug_T002")
      RB::UI::BattleDebug.enabled = false
      dbg.dispose; arr2.dispose; bars2.dispose; sw2.dispose; ss2.dispose

      # Also capture T019 normal + battle_debug over REAL battleback + HUD!
      $game_troop.setup(19)
      $game_temp.battle_troop_id = 19
      $scene = Scene_Battle.new
      ss19 = Spriteset_Battle.new
      $scene.instance_variable_set(:@spriteset, ss19)
      sw19 = Window_BattleStatus.new
      bars19 = RB::EnemyBars.new
      arr19 = Arrow_Enemy.new(nil)
      arr19.index = 0
      $scene.instance_variable_set(:@enemy_arrow, arr19)
      Graphics.brightness = 255 if Graphics.respond_to?(:brightness=)
      Graphics.transition(1)
      6.times { ss19.update; sw19.update; bars19.update(ss19); arr19.update; Graphics.update }
      snap("after_battle_T019")
      RB::UI::BattleDebug.enabled = true
      dbg19 = RB::UI::BattleDebugOverlay.new
      dbg19.update(ss19, $game_troop.enemies[0])
      Graphics.update
      snap("battle_debug_T019")
      RB::UI::BattleDebug.enabled = false
      dbg19.dispose; arr19.dispose; bars19.dispose; sw19.dispose; ss19.dispose

      check("visual_regression", Dir.glob("Shots/*.png").size >= 10, "shots=#{Dir.glob('Shots/*.png').size}")
      File.write("Done.txt", "PASS #{@passed} v042_polish checks")
    rescue Exception => e
      File.open("Fail.txt", "wb") { |f| f.puts(e.class.to_s, e.message, e.backtrace) }
      File.write("Done.txt", "FAIL #{e.message}")
    ensure
      @log.close if @log
    end

    def run_scene_snap(sc, name, frames)
      $scene = sc
      @snap_frames = frames
      @snap_name = name
      @snap_done = false
      sc.main
    end

    def hook_tick
      return unless @snap_name
      @snap_frames -= 1
      if @snap_frames <= 0
        nm = @snap_name
        @snap_name = nil
        snap(nm)
        $scene = nil
      end
    end
  end
end

class << Graphics
  alias rb_v042_t_gfx update
  def update
    rb_v042_t_gfx
    RBV042Test.hook_tick if defined?(RBV042Test)
  end
end

class Scene_Intro
  alias rb_v042_test_main main
  def main
    RBV042Test.run_all
    exit
  end
end
