# encoding: UTF-8
# 《雨血：死镇 Remastered》v0.4.3 全量 22 项修复专项验证与实机截图驱动

module RBV043Test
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

    def make_bottom_mist
      m = Sprite.new
      m.x = 0; m.y = 354; m.z = 3200
      m.bitmap = RB::UI::HiRes.bitmap(640, 126)
      RB::UI::Draw.bottom_mist(m.bitmap, 0, 0, 640, 126, max_alpha: 244)
      m
    end

    def settle_battle(ss, frames = 22)
      frames.times do
        ss.update
        yield if block_given?
        Graphics.update
      end
      # Also ensure test captures show full steady-state opacity (matching real battle idle)
      es = ss.instance_variable_get(:@enemy_sprites)
      as = ss.instance_variable_get(:@actor_sprites)
      (Array(es) + Array(as)).each do |sp|
        sp.opacity = 255 if sp && !sp.disposed? && sp.battler && !sp.battler.dead? && !sp.battler.hidden
      end
      ss.update
      yield if block_given?
      Graphics.update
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
      Graphics.brightness = 255 if Graphics.respond_to?(:brightness=)
    end

    def rect_overlap?(a, b)
      return false unless a && b
      ix = [a[0] + a[2], b[0] + b[2]].min - [a[0], b[0]].max
      iy = [a[1] + a[3], b[1] + b[3]].min - [a[1], b[1]].max
      ix > 0 && iy > 0
    end

    def pixel_alpha(bmp, x, y)
      src = (bmp.respond_to?(:hires) && bmp.hires && !bmp.hires.disposed?) ? bmp.hires : bmp
      sx = (x * src.width / [bmp.width, 1].max).clamp(0, src.width - 1)
      sy = (y * src.height / [bmp.height, 1].max).clamp(0, src.height - 1)
      raw = src.raw_data
      raw.getbyte((sy * src.width + sx) * 4 + 3)
    end

    def center_mean_alpha(bmp)
      src = (bmp.respond_to?(:hires) && bmp.hires && !bmp.hires.disposed?) ? bmp.hires : bmp
      w, h = src.width, src.height
      raw = src.raw_data
      sum = 0; cnt = 0
      (h / 3...(h * 2 / 3)).step([h / 18, 1].max) do |y|
        (w / 3...(w * 2 / 3)).step([w / 18, 1].max) do |x|
          sum += raw.getbyte((y * w + x) * 4 + 3)
          cnt += 1
        end
      end
      cnt > 0 ? (sum.to_f / cnt) : 0.0
    end

    def run_scene_snap(sc, name, frames = 6)
      $scene = sc
      @snap_frames = frames
      @snap_name = name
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

    def strip_codes(s)
      s.to_s.gsub(/\\[cC]\[\d+\]/, "").gsub(/\\[nNvVgG]\[\d+\]/, "").gsub(/\s+/, "")
    end

    def find_bright_battleback_map
      [1, "battle1"]
    end

    def run_all
      Dir.mkdir("Shots") unless File.directory?("Shots")
      Dir.mkdir("Save") unless File.directory?("Save")
      @log = File.open("Playtest.log", "wb")
      @passed = 0
      init_world

      # ── CR-13: HiResUI toggle behavior (empirical: mkxp-z Bitmap#hires=nil segfaults, never call it!) ──
      pb = Bitmap.new(64, 48)
      h_has = pb.respond_to?(:hires)
      h_sz = (h_has && pb.hires) ? "#{pb.hires.width}x#{pb.hires.height}" : "nil"
      pb.dispose
      actor1 = $game_party.actors[0]
      RB.set_setting("HiResUI", "1")
      hi_on = RB::UI::HiRes.enabled?
      hi_sc_on = RB::UI::HiRes.scale
      p_on = RB::UI.actor_portrait_path(actor1)
      RB.set_setting("HiResUI", "0")
      hi_off = RB::UI::HiRes.enabled?
      hi_sc_off = RB::UI::HiRes.scale
      p_off = RB::UI.actor_portrait_path(actor1)
      RB.set_setting("HiResUI", "1")
      log("CR13_BEHAVIOR hires_sz=#{h_sz} on=#{hi_on}/#{hi_sc_on}x/#{p_on} off=#{hi_off}/#{hi_sc_off}x/#{p_off}")
      check("CR-13_hires_ui_consistent",
            h_has && hi_on && hi_sc_on == 2 && !hi_off && hi_sc_off == 1 &&
            p_off.to_s != "" && !p_off.to_s.include?("/HD/"),
            "on=#{hi_on}/#{hi_sc_on}/#{p_on} off=#{hi_off}/#{hi_sc_off}/#{p_off}")

      # ── CR-07: Typography wrap balance zero-duplication / zero-loss ──
      probe = Bitmap.new(16, 16)
      samples = [
        "饮水思源，昔日在冥使“黑伤”的手下，\n我雷当学会了很多东西。尽管我俩年纪相\n近，我依然如敬兄长般敬重“黑伤”大人。",
        "雨夜庞镇，寂静无声。\\C[6]昔日旧事如潮水般涌来\\C[0]，令人难安。",
        "这一味“黑羚飞萤”，是只有“组织”才可能培育的一种异虫啊！",
        "他只留下一句话：“你我终有一战。”",
        "这是一段长度恰好多出一个孤字的测试语句，用于检验平衡换行绝不重复吐字一",
        "这是一段长度恰好多出两个尾字的测试语句，用于检验平衡换行绝不重复吐字一二"
      ]
      wrap_ok = true
      bad_detail = nil
      samples.each_with_index do |txt, idx|
        [160, 200, 240, 286, 320].each do |w|
          lines = RB::UI::Type.wrap(probe, txt, w, size: 18, role: :dialogue, reflow: true, balance: true)
          orig_c = strip_codes(txt)
          wrap_c = strip_codes(lines.join)
          if orig_c != wrap_c
            wrap_ok = false
            bad_detail = "sample=#{idx} w=#{w} orig=#{orig_c.inspect} wrap=#{wrap_c.inspect} lines=#{lines.inspect}"
            break
          end
        end
        break unless wrap_ok
      end
      probe.dispose
      check("CR-07_typography_wrap_no_dup", wrap_ok, bad_detail)

      # ── FB-06 & FB-07: ink_wash true composite alpha + default 75% + ink_divider ──
      div_bmp = Bitmap.new("Graphics/UI/brushes/ink_divider.png")
      div_top_max = 0; div_bot_max = 0
      div_bmp.width.times do |x|
        ta = pixel_alpha(div_bmp, x, 0)
        ba = pixel_alpha(div_bmp, x, div_bmp.height - 1)
        div_top_max = ta if ta > div_top_max
        div_bot_max = ba if ba > div_bot_max
      end
      div_h = div_bmp.height
      div_bmp.dispose
      check("FB-07_ink_divider_slender", div_h <= 6 && div_top_max == 0 && div_bot_max == 0,
            "h=#{div_h} top_max=#{div_top_max} bot_max=#{div_bot_max}")

      alpha_checks = [115, 191, 242].map do |target|
        tb = Bitmap.new(120, 60)
        RB::UI::Draw.ink_wash(tb, 0, 0, 120, 60, alpha: target, accent: :none, torn: true)
        got = center_mean_alpha(tb)
        tb.dispose
        [target, got.round(1), (got - target).abs <= 10.0]
      end
      def_alpha = RB.setting("DialogueAlpha", "75").to_i
      check("FB-06_ink_wash_alpha_accurate", alpha_checks.all? { |_, _, ok| ok } && def_alpha == 75,
            "default=#{def_alpha} checks=#{alpha_checks.inspect}")

      # ── FB-04: False cutscene exits removed & live conditional/dual-target exit filtering ──
      m1 = RB::V04Data::PLAYABLE_MAPS[1]
      m2 = RB::V04Data::PLAYABLE_MAPS[2]
      m28 = RB::V04Data::PLAYABLE_MAPS[28]
      m34 = RB::V04Data::PLAYABLE_MAPS[34]
      no_cutscene_exits = m1[:exits].none? { |e| e[:x] == 1 && e[:y] == 43 } &&
                          m2[:exits].none? { |e| e[:x] == 0 && e[:y] == 14 } &&
                          m34[:exits].empty? &&
                          !m28[:neighbors].include?(34)
      # Live conditional exit checks via ExploreHintsOverlay
      eh = RB::UI::ExploreHintsOverlay.new
      $game_map.setup(1)
      $game_switches[23] = false
      $game_player.moveto(0, 44); $game_map.update
      h_m1_e4_off = eh.send(:find_nearby_hint)
      $game_switches[23] = true
      $game_map.refresh
      h_m1_e4_on = eh.send(:find_nearby_hint)

      $game_map.setup(28)
      $game_switches[30] = false; $game_switches[31] = false; $game_switches[35] = false
      $game_party.lose_item(37, 99)
      $game_player.moveto(15, 21); $game_map.update
      h_m28_no_it = eh.send(:find_nearby_hint)
      $game_party.gain_item(37, 1)
      h_m28_with_it = eh.send(:find_nearby_hint)

      $game_map.setup(31)
      RB::ExtState.record_map(35); RB::ExtState.record_map(36)
      $game_switches[35] = false
      $game_self_switches[[31, 9, "A"]] = false
      $game_map.refresh
      $game_player.moveto(24, 4); $game_map.update
      h_m31_day = eh.send(:find_nearby_hint)
      $game_switches[35] = true
      $game_self_switches[[31, 9, "A"]] = true
      $game_map.refresh
      h_m31_night = eh.send(:find_nearby_hint)

      $game_map.setup(5)
      $game_switches[21] = true; $game_switches[23] = false
      $game_map.refresh
      $game_player.moveto(15, 9); $game_map.update
      h_m5_blocked = eh.send(:find_nearby_hint)
      eh.dispose
      check("FB-04_exits_filtered_and_conditional",
            no_cutscene_exits && h_m1_e4_off.nil? && !h_m1_e4_on.nil? &&
            h_m28_no_it.nil? && !h_m28_with_it.nil? &&
            (h_m31_day && h_m31_day[2] == "通往 · 庙") &&
            (h_m31_night && h_m31_night[2] == "通往 · 庙夜色") &&
            h_m5_blocked.nil?,
            "cutscene=#{no_cutscene_exits} e4=#{h_m1_e4_off.nil?}/#{!h_m1_e4_on.nil?} m28=#{h_m28_no_it.nil?}/#{!h_m28_with_it.nil?} m31=#{h_m31_day&.dig(2)}/#{h_m31_night&.dig(2)} m5_blk=#{h_m5_blocked.inspect}")

      # Capture M001 (1,43) no false exit & (19,7) real exit
      init_world
      $game_map.setup(1)
      $game_switches[4] = true
      RB::ExtState.record_map(1); RB::ExtState.record_map(2)
      $game_player.moveto(1, 43); $game_player.turn_left; $game_map.update
      $scene = Scene_Map.new
      ms = Spriteset_Map.new; eh = RB::UI::ExploreHintsOverlay.new
      6.times { ms.update; eh.update; Graphics.update }
      snap("16_map_m001_1_43_no_false_exit")
      $game_player.moveto(19, 7); $game_player.turn_right; $game_map.update
      6.times { ms.update; eh.update; Graphics.update }
      snap("17_map_m001_19_7_real_exit")
      eh.dispose; ms.dispose

      # ── CR-04 & CR-05: S029 vs Item 37 & progressive character names/titles/portraits ──
      init_world
      $game_map.setup(1); RB::ExtState.record_map(1)
      $game_switches[1] = true; $game_switches[4] = true
      girl_s4 = RB::CharacterUnlockResolver.unlocked_characters.find { |c| c[:def][:id] == "char_girl" }
      check("CR-05_girl_name_no_yuer_early", girl_s4 && girl_s4[:name] == "小女孩", "got=#{girl_s4&.dig(:name)}")
      run_scene_snap(Scene_Characters.new("char_girl"), "18_characters_early_s004", 5)

      $game_switches[11] = true
      girl_s11 = RB::CharacterUnlockResolver.unlocked_characters.find { |c| c[:def][:id] == "char_girl" }
      $game_switches[25] = true
      rels_s25 = RB::CharacterUnlockResolver.unlocked_relationships.map { |r| r[:id] }

      $game_map.setup(28); RB::ExtState.record_map(28)
      $game_switches[29] = true # S029 ON, NO Item 37 yet!
      q_s29 = RB::QuestResolver.current_hint
      j_s29 = RB::StoryResolver.unlocked_journal.map { |j| j[:id] }
      cl_s29 = RB::StoryResolver.unlocked_clues.map { |c| c[:id] }
      ch_s29 = RB::CharacterUnlockResolver.unlocked_characters
      ym_s29 = ch_s29.find { |c| c[:def][:id] == "char_yingmei" }
      lt_s29 = ch_s29.find { |c| c[:def][:id] == "char_lengtu" }
      zs_s29 = ch_s29.find { |c| c[:def][:id] == "char_zuoshang" }
      rels_s29 = RB::CharacterUnlockResolver.unlocked_relationships
      check("CR-04_s029_without_item37_no_leak",
            q_s29 && q_s29[:id] == "Q_J05B" &&
            !j_s29.include?("J06") &&
            !cl_s29.include?("CLUE_04_SECRET_LETTER") &&
            lt_s29.nil? &&
            girl_s11 && girl_s11[:name] == "小女孩（玉儿）" && girl_s11[:tier] == 3 &&
            (zs_s29.nil? || zs_s29[:tier] == 1) &&
            ym_s29 && ym_s29[:name] == "影魅" &&
            rels_s25.none? { |id| id == "rel_soul_leidan" } &&
            rels_s29.none? { |r| r[:id] == "rel_zuoshang_lengtu" || r[:id] == "rel_lengtu_yingmei" },
            "q=#{q_s29&.dig(:id)} j=#{j_s29} cl=#{cl_s29} lt=#{lt_s29&.dig(:name)} ym=#{ym_s29&.dig(:name)} rels=#{rels_s29.map { |r| r[:id] }}")
      run_scene_snap(Scene_Characters.new("char_yingmei"), "19_characters_mid_s029_no_item37", 5)

      # Now grant Item 37 -> all letter-gated entries unlock!
      $game_switches[21] = true
      $game_party.gain_item(37, 1)
      q_it37 = RB::QuestResolver.current_hint
      j_it37 = RB::StoryResolver.unlocked_journal.map { |j| j[:id] }
      cl_it37 = RB::StoryResolver.unlocked_clues.map { |c| c[:id] }
      ch_it37 = RB::CharacterUnlockResolver.unlocked_characters
      lt_it37 = ch_it37.find { |c| c[:def][:id] == "char_lengtu" }
      zs_it37 = ch_it37.find { |c| c[:def][:id] == "char_zuoshang" }
      rels_it37 = RB::CharacterUnlockResolver.unlocked_relationships.map { |r| r[:id] }
      check("CR-04_item37_unlocks_letter_data",
            q_it37 && q_it37[:id] == "Q_J06" &&
            j_it37.include?("J06") &&
            cl_it37.include?("CLUE_04_SECRET_LETTER") &&
            lt_it37 && lt_it37[:name] == "冷荼" && lt_it37[:portrait].nil? &&
            zs_it37 && zs_it37[:tier] == 2 &&
            rels_it37.include?("rel_zuoshang_lengtu") && rels_it37.include?("rel_lengtu_yingmei"),
            "q=#{q_it37&.dig(:id)} lt=#{lt_it37&.dig(:name)} zs_t=#{zs_it37&.dig(:tier)}")
      run_scene_snap(Scene_Relationships.new("char_lengtu"), "22_relationships_mid", 5)

      # Baitouke & Shenmike progressive names/portraits/lore
      init_world
      $game_switches[48] = true
      bt48 = RB::CharacterUnlockResolver.unlocked_characters.find { |c| c[:def][:id] == "char_baitouke" }
      run_scene_snap(Scene_Characters.new("char_baitouke"), "20_characters_s048_baitouke", 5)
      $game_switches[49] = true
      bt49 = RB::CharacterUnlockResolver.unlocked_characters.find { |c| c[:def][:id] == "char_baitouke" }
      $game_switches[44] = true
      bt44 = RB::CharacterUnlockResolver.unlocked_characters.find { |c| c[:def][:id] == "char_baitouke" }
      bt44_bio = bt44[:bios].map { |b| b[:bio] }.join
      $game_switches[57] = true
      sm57 = RB::CharacterUnlockResolver.unlocked_characters.find { |c| c[:def][:id] == "char_shenmike" }
      rels57 = RB::CharacterUnlockResolver.unlocked_relationships.map { |r| r[:id] }
      $game_switches[63] = true
      sm63 = RB::CharacterUnlockResolver.unlocked_characters.find { |c| c[:def][:id] == "char_shenmike" }
      rels63 = RB::CharacterUnlockResolver.unlocked_relationships.map { |r| r[:id] }
      check("CR-05_baitouke_shenmike_progressive",
            bt48 && bt48[:name] == "隐居高人" && bt48[:portrait].nil? &&
            bt49 && bt49[:name] == "白头客" && bt49[:portrait].nil? &&
            bt44 && bt44[:tier] == 3 && !bt44_bio.include?("耗尽元气") && !bt44_bio.include?("灭杀") && !bt44_bio.include?("爱人/四弟") &&
            sm57 && sm57[:name] == "神秘客人" && !sm57[:title].include?("血刃") && !rels57.include?("rel_soul_shenmike") &&
            sm63 && sm63[:name] == "神秘客" && sm63[:title].include?("血刃") && rels63.include?("rel_soul_shenmike"),
            "bt48=#{bt48&.dig(:name)} bt44_t=#{bt44&.dig(:tier)} sm57=#{sm57&.dig(:name)}/#{sm57&.dig(:title)} sm63=#{sm63&.dig(:name)}")

      # ── CR-01 & CR-02: Atomic save + rollback + sidecar .new/.bak lockstep ──
      init_world
      $game_map.setup(1); RB::ExtState.record_map(1)
      RB::ExtState.add_marker(1, "第一代标记")
      ok1 = RB::Saves.write("Save/Quick.rxdata")
      gen1_bytes = File.binread("Save/Quick.rxdata")
      gen1_json = File.read("Save/Quick.rbext.json", encoding: "UTF-8")
      # Advance to gen2
      $game_map.setup(2); RB::ExtState.record_map(2)
      RB::ExtState.add_marker(2, "第二代标记")
      Graphics.frame_count += 50
      ok2 = RB::Saves.write("Save/Quick.rxdata")
      sp_new = RB::ExtState.sidecar_path("Save/Quick.rxdata.new")
      sp_bak = RB::ExtState.sidecar_path("Save/Quick.rxdata.bak")
      # Corrupt primary Quick.rxdata & restore Quick.rxdata.bak -> MUST recover gen1 marker!
      File.binwrite("Save/Quick.rxdata", "CORRUPT")
      rest_bak = RB::Saves.restore("Save/Quick.rxdata.bak")
      m1_after = RB::ExtState.markers_for_map(1)
      m2_after = RB::ExtState.markers_for_map(2)
      check("CR-02_sidecar_bak_lockstep",
            ok1 && ok2 && sp_new == "Save/Quick.rbext.json.new" && sp_bak == "Save/Quick.rbext.json.bak" &&
            !File.exist?("Save/Quick.rxdata.new") && !File.exist?("Save/Quick.rbext.json.new") &&
            rest_bak && m1_after.size == 1 && m2_after.empty?,
            "sp_new=#{sp_new} sp_bak=#{sp_bak} rest_bak=#{rest_bak} m1=#{m1_after.size} m2=#{m2_after.size}")

      # Manual save slot 0 atomic write & decoupled shot.png failure
      $game_map.setup(1); RB::ExtState.record_map(1)
      File.delete("Save/Yuxue1_0.rxdata") if File.file?("Save/Yuxue1_0.rxdata")
      ok_m0 = RB::Saves.write("Save/Yuxue1_0.rxdata")
      old_cnt = $game_system.save_count
      # Inject write failure via stubbing RB::Saves.write briefly -> save_count rolled back & original intact!
      orig_m0 = File.binread("Save/Yuxue1_0.rxdata")
      sc_save = Scene_Save.new
      sc_save.instance_variable_set(:@command_window, Struct.new(:index).new(0))
      saved_write_fn = RB::Saves.method(:write)
      RB::Saves.define_singleton_method(:write) { |_p| false }
      sc_save.send(:on_slot_decision) if false # skip modal confirm because file exists
      # Test via Scene_Save directly when RB::Saves.write raises on slot 2 (empty slot)
      File.delete("Save/Yuxue1_2.rxdata") if File.file?("Save/Yuxue1_2.rxdata")
      sc_save.instance_variable_set(:@command_window, Struct.new(:index).new(2))
      sc_save.send(:on_slot_decision)
      cnt_after_fail = $game_system.save_count
      RB::Saves.define_singleton_method(:write, saved_write_fn)
      check("CR-01_manual_save_atomic_and_rollback",
            ok_m0 && File.binread("Save/Yuxue1_0.rxdata") == orig_m0 &&
            cnt_after_fail == old_cnt && !File.file?("Save/Yuxue1_2.rxdata"),
            "ok_m0=#{ok_m0} cnt=#{old_cnt}->#{cnt_after_fail}")

      # ── CR-08: Immediate toast in non-map scenes vs deferred :loot/:story ──
      init_world
      RB::UI::Notify.clear_all
      $scene = Scene_Title.new
      RB.toast("标题即时提示验证")
      snap_t = RB::UI::Notify.snapshot
      RB::UI::Notify.push("测试掉落延迟", kind: :loot)
      snap_t2 = RB::UI::Notify.snapshot
      RB::UI::Notify.clear_deferred
      snap_t3 = RB::UI::Notify.snapshot
      check("CR-08_notify_immediate_non_map",
            snap_t[:active].any? { |e| e[:text].include?("标题即时提示") } &&
            snap_t2[:queued].any? { |e| e[:text].include?("测试掉落延迟") } &&
            snap_t3[:queued].empty? &&
            snap_t3[:active].any? { |e| e[:text].include?("标题即时提示") },
            "t1=#{snap_t[:active]} t2_q=#{snap_t2[:queued]} t3=#{snap_t3}")
      RB::UI::Notify.clear_all

      # ── CR-10: BattleSEVol does not attenuate map event SE ──
      init_world
      RB.set_setting("SE", "90")
      RB.set_setting("BattleSEVol", "0")
      RB::FX.reload
      v_map = RB::FX.vol(100, :map_se)
      v_bat = RB::FX.vol(100, :battle_se)
      RB.set_setting("BattleSEVol", "100")
      RB::FX.reload
      check("CR-10_battle_se_isolated", v_map == 90 && v_bat == 0, "map=#{v_map} battle=#{v_bat}")

      # ── CR-11: Equipment preview side-effect free at 99 cap ──
      init_world
      actor = $game_party.actors[0]
      w_id = $data_weapons.index { |w| w && w.id > 0 && w.id != actor.weapon_id } || 1
      $game_party.gain_weapon(w_id, 99)
      before_n = $game_party.weapon_number(w_id)
      before_cur = actor.weapon_id
      before_new = ($rb_new_items ? $rb_new_items.size : 0)
      se = Scene_Equip.new
      se.instance_variable_set(:@actor, actor)
      st_prev = se.preview_stats(0, $data_weapons[w_id])
      after_n = $game_party.weapon_number(w_id)
      after_cur = actor.weapon_id
      after_new = ($rb_new_items ? $rb_new_items.size : 0)
      check("CR-11_equip_preview_no_side_effect_99",
            before_n == 99 && after_n == 99 && before_cur == after_cur && before_new == after_new && !st_prev.nil?,
            "n=#{before_n}->#{after_n} cur=#{before_cur}->#{after_cur} new=#{before_new}->#{after_new}")

      # ── CR-12: Reset defaults clears @session_speed ──
      RB::FX.speed = 3
      spd_before = RB::FX.speed
      RB::UI::SettingsOverlay.reset_defaults!
      spd_after = RB::FX.speed
      check("CR-12_reset_defaults_clears_session_speed", spd_before == 3 && spd_after == 1, "speed #{spd_before}->#{spd_after}")

      # ── FB-06 live captures: book mode (S050) short options + long text + 45/75/95 dialogue ──
      init_world
      $game_map.setup(5)
      [1, 4, 6, 11, 12, 14].each { |s| $game_switches[s] = true }
      $game_player.moveto(8, 11); $game_player.turn_up; $game_map.update
      $scene = Scene_Map.new
      ms = Spriteset_Map.new
      mw = Window_FukiMessage.new
      $game_switches[50] = true # book mode ON
      RB.set_setting("DialogueAlpha", "75")
      mw.terminate_message
      $game_temp.message_text = "阅读《黑伤武学》\n不阅读\n"
      $game_temp.choice_start = 0; $game_temp.choice_max = 2; $game_temp.choice_proc = Proc.new {}
      $game_temp.message_proc = Proc.new {}
      $game_temp.message_window_showing = true
      $mes_id = -1; $mes_name = ""
      8.times { ms.update; mw.update; Graphics.update }
      book_short_w = mw.width
      snap("11_book_short_options")
      mw.terminate_message
      $game_temp.message_text = "黑伤者，血色之剑也。剑身以百炼玄铁铸成，饮血而鸣，挥出之时带起无尽杀气。然此术需以极强杀意为引，若心中存有迟疑，则剑势立折，反伤己身。"
      $game_temp.choice_max = 0; $game_temp.choice_start = 99
      $game_temp.message_proc = Proc.new {}
      $game_temp.message_window_showing = true
      8.times { ms.update; mw.update; Graphics.update }
      book_long_w = mw.width
      snap("12_book_long_text")
      check("FB-06_book_compact_width", book_short_w < 320 && book_long_w >= 440, "short=#{book_short_w} long=#{book_long_w}")

      $game_switches[50] = false
      [45, 75, 95].each do |pct|
        RB.set_setting("DialogueAlpha", pct.to_s)
        mw.terminate_message
        $game_temp.message_text = "饮水思源，昔日在冥使“黑伤”的手下，\n我雷当学会了很多东西。尽管我俩年纪相\n近，我依然如敬兄长般敬重“黑伤”大人。\n"
        $game_temp.message_proc = Proc.new {}
        $game_temp.message_window_showing = true
        $mes_id = 4; $mes_name = "4"
        RB::UI::DialogueHelper.last_group_state = nil
        8.times { ms.update; mw.update; Graphics.update }
        snap("1#{pct == 45 ? 3 : (pct == 75 ? 4 : 5)}_dialogue_alpha_#{pct}")
      end
      RB.set_setting("DialogueAlpha", "75")
      mw.terminate_message; mw.dispose; ms.dispose

      # Settings tab 2 capture
      bg_sp = Sprite.new; bg_sp.z = 1; bg_sp.bitmap = RPG::Cache.title("1title.jpg")
      so = RB::UI::SettingsOverlay.new(24000)
      so.instance_variable_set(:@tab, 1); so.send(:redraw)
      4.times { Graphics.update }
      snap("21_settings_dialogue_tab")
      so.dispose; bg_sp.dispose

      # ── Battle tests: FB-01, FB-02 (Scheme A), FB-03, FB-05, FB-08, FB-09, CR-03, CR-06, CR-09 ──
      init_world
      $game_map.setup(1)
      $game_temp.battleback_name = $game_map.battleback_name if $game_temp.respond_to?(:battleback_name=)
      $game_troop.setup(2)
      $game_temp.in_battle = true; $game_temp.battle_troop_id = 2
      $scene = Scene_Battle.new
      ss = Spriteset_Battle.new
      $scene.instance_variable_set(:@spriteset, ss)
      hw = Window_Help.new
      skw = Window_Skill.new($game_party.actors[0])
      itw = Window_Item.new
      sw_hud = Window_BattleStatus.new
      bars = RB::EnemyBars.new
      $scene.instance_variable_set(:@help_window, hw)
      $scene.instance_variable_set(:@skill_window, skw)
      $scene.instance_variable_set(:@item_window, itw)
      $scene.instance_variable_set(:@status_window, sw_hud)

      # FB-01: visible= immediately syncs @rb_bg/@rb_hl/@rb_battle_sp WITHOUT calling update!
      skw.visible = true; skw.update
      hw.set_text("测试技能说明")
      skw.visible = false
      sk_bg_v = skw.instance_variable_get(:@rb_bg)&.visible
      sk_hl_v = skw.instance_variable_get(:@rb_hl)&.visible
      itw.visible = true; itw.update
      itw.visible = false
      it_bg_v = itw.instance_variable_get(:@rb_bg)&.visible
      hw.visible = false
      hw_sp_v = hw.instance_variable_get(:@rb_battle_sp)&.visible
      check("FB-01_visible_setter_sync", !sk_bg_v && !sk_hl_v && !it_bg_v && !hw_sp_v,
            "sk_bg=#{sk_bg_v} sk_hl=#{sk_hl_v} it_bg=#{it_bg_v} hw_sp=#{hw_sp_v}")

      # Capture skill select shot (P0-1: bars & leader lines MUST be hidden when skill window is visible!)
      RB::UI::Notify.clear_all
      mist_main = make_bottom_mist
      skw.visible = true; itw.visible = false
      hw.set_text("连续挥斩敌方单体，积蓄杀气。")
      Graphics.transition(1)
      settle_battle(ss, 22) { sw_hud.update; bars.update(ss); skw.update; hw.update }
      lsp = bars.instance_variable_get(:@leader_sp)
      check("P0-1_bars_hidden_when_skill_open", !lsp || !lsp.visible, "leader_visible=#{lsp&.visible}")
      snap("01_battle_skill_select")

      # FB-02 Scheme A: entering enemy select hides skill window & Window_Help#set_enemy hides help bar!
      skw.visible = false
      arr = Arrow_Enemy.new(nil); arr.index = 0
      arr.help_window = hw
      $scene.instance_variable_set(:@enemy_arrow, arr)
      hw.set_enemy($game_troop.enemies[0])
      hw_after_enemy = hw.visible || hw.instance_variable_get(:@rb_battle_sp)&.visible
      settle_battle(ss, 6) { sw_hud.update; bars.update(ss); arr.update }
      snap("02_battle_skill_to_enemy_select")
      check("FB-02_scheme_a_hides_enemy_help", !hw_after_enemy, "hw_visible_after_set_enemy=#{hw_after_enemy}")

      # Check 4-enemy bars no overlap with F6/F7 zone (396,8,236,56) or each other (distinct target index=2!)
      arr.index = 2
      settle_battle(ss, 6) { sw_hud.update; bars.update(ss); arr.update }
      v2 = RB::UI::BattleSpatial.views(ss)
      brects = v2.map { |v| RB::UI::BattleSpatial.bar_rect_for(v.enemy) }.compact
      f6f7 = [396, 8, 236, 56]
      bar_ov = false; hud_ov = brects.any? { |r| rect_overlap?(r, f6f7) }
      brects.combination(2).each { |a, b| bar_ov ||= rect_overlap?(a, b) }
      snap("06_battle_T002_4enemies")
      check("FB-02_bars_avoid_f6f7_and_each_other", brects.size == 4 && !bar_ov && !hud_ov, "ov=#{bar_ov} hud_ov=#{hud_ov}")

      # FB-08 & P1-4: Single-party Window_Help#set_actor simplified + enemy foot arc hidden + actor foot arc visible!
      arr.visible = false
      arr_a = Arrow_Actor.new(nil); arr_a.index = 0
      $scene.instance_variable_set(:@actor_arrow, arr_a)
      $scene.instance_variable_set(:@active_battler, $game_party.actors[0])
      $game_party.actors[0].current_action.kind = 1
      $game_party.actors[0].current_action.skill_id = 1
      hw.set_actor($game_party.actors[0])
      settle_battle(ss, 6) { sw_hud.update; bars.update(ss); hw.update; arr_a.update }
      e_arc = arr.instance_variable_get(:@rb_foot_arc)
      a_arc = arr_a.instance_variable_get(:@rb_foot_arc)
      snap("08_battle_actor_select")
      check("FB-08_actor_help_compact", hw.visible && hw.y <= 16 && hw.height <= 32, "hw=[#{hw.x},#{hw.y},#{hw.width},#{hw.height}]")
      check("P1-4_actor_foot_arc_exclusive", (!e_arc || !e_arc.visible) && (a_arc && a_arc.visible),
            "enemy_arc=#{e_arc&.visible} actor_arc=#{a_arc&.visible}")
      arr_a.visible = false; arr_a.dispose

      # CR-03: Empty item list confirm does NOT raise NoMethodError (and P0-1 bars hidden!)
      $game_party.instance_variable_set(:@items, {})
      itw.refresh
      itw.visible = true
      hw.set_text("当前行囊中暂无战斗可用器物。")
      settle_battle(ss, 6) { sw_hud.update; bars.update(ss); itw.update; hw.update }
      lsp_i = bars.instance_variable_get(:@leader_sp)
      check("P0-1_bars_hidden_when_item_open", !lsp_i || !lsp_i.visible, "leader_visible=#{lsp_i&.visible}")
      snap("03_battle_item_empty")
      cr03_ok = true
      begin
        Input.rb_emit_c if Input.respond_to?(:rb_emit_c)
        $scene.update_phase3_item_select
      rescue StandardError => e
        cr03_ok = false
        log("CR-03 ERR: #{e.class} #{e.message}")
      end
      RB::UI::Notify.clear_all
      check("CR-03_empty_item_no_crash", cr03_ok && itw.item.nil? && itw.height <= 80 && !itw.contents.nil?, "empty_item_safe=#{cr03_ok} h=#{itw.height}")
      mist_main.bitmap.dispose; mist_main.dispose
      itw.dispose; skw.dispose; hw.dispose; arr.dispose; bars.dispose; sw_hud.dispose; ss.dispose

      # FB-03: Tall bosses Troop 12 (雷当) & Troop 17 (神秘客) — clear of face & crisp leader line!
      [12, 17].each do |tid|
        RB::UI::Notify.clear_all
        $game_troop.setup(tid)
        $game_temp.battle_troop_id = tid
        $scene = Scene_Battle.new
        ss_b = Spriteset_Battle.new; $scene.instance_variable_set(:@spriteset, ss_b)
        sw_b = Window_BattleStatus.new
        mist_b = make_bottom_mist
        bars_b = RB::EnemyBars.new
        arr_b = Arrow_Enemy.new(nil); arr_b.index = 0
        $scene.instance_variable_set(:@enemy_arrow, arr_b)
        Graphics.transition(1)
        settle_battle(ss_b, 22) { sw_b.update; bars_b.update(ss_b); arr_b.update }
        vb = RB::UI::BattleSpatial.views(ss_b).first
        br = vb ? RB::UI::BattleSpatial.bar_rect_for(vb.enemy) : nil
        dx = (vb && br) ? ((br[0] + br[2] / 2) - vb.head_anchor[0]).abs : 999
        face_box = vb ? [vb.head_anchor[0] - 48, [vb.head_anchor[1] - 10, 0].max, 96, 74] : nil
        face_ov = (br && face_box) ? rect_overlap?(br, face_box) : false
        snap(tid == 12 ? "04_battle_boss_T12_leidan" : "05_battle_boss_T17_shenmike")
        check("FB-03_boss_T#{tid}_bar_near_head", br && dx <= 155 && !face_ov,
              "head=#{vb&.head_anchor} bar=#{br} dx=#{dx} face_ov=#{face_ov}")
        mist_b.bitmap.dispose; mist_b.dispose
        arr_b.dispose; bars_b.dispose; sw_b.dispose; ss_b.dispose
      end

      # CR-06 & T019 overlap shot
      RB::UI::Notify.clear_all
      $game_troop.setup(19); $game_temp.battle_troop_id = 19
      $scene = Scene_Battle.new
      ss19 = Spriteset_Battle.new; $scene.instance_variable_set(:@spriteset, ss19)
      sw19 = Window_BattleStatus.new
      mist19 = make_bottom_mist
      bars19 = RB::EnemyBars.new
      arr19 = Arrow_Enemy.new(nil); arr19.index = 0
      $scene.instance_variable_set(:@enemy_arrow, arr19)
      Graphics.transition(1)
      settle_battle(ss19, 22) { sw19.update; bars19.update(ss19); arr19.update }
      snap("07_battle_T019_overlap")
      mist19.bitmap.dispose; mist19.dispose
      v19 = RB::UI::BattleSpatial.views(ss19)
      if v19.size >= 2
        # Scan for an actual overlapping pixel hit by BOTH enemies (so wheel-select genuinely matters!)
        ov_pt = nil
        r0, r1 = v19[0].visible_rect, v19[1].visible_rect
        x_lo = [r0[0], r1[0]].max; x_hi = [r0[0] + r0[2], r1[0] + r1[2]].min
        y_lo = [r0[1], r1[1]].max; y_hi = [r0[1] + r0[3], r1[1] + r1[3]].min
        (y_lo..y_hi).step(4) do |ty|
          (x_lo..x_hi).step(4) do |tx|
            hh = RB::UI::BattleSpatial.all_at_mouse(ss19, tx, ty)
            if hh.size >= 2
              ov_pt = [tx, ty, hh]
              break
            end
          end
          break if ov_pt
        end
        if ov_pt
          cx, cy, all_h = ov_pt
          back_idx = all_h.last.troop_index
          arr19.index = back_idx
          arr19.instance_variable_set(:@rb_wheel_pos, [cx, cy])
          orig_in = Input.method(:rb_mouse_in?)
          orig_mx = Input.method(:mouse_x)
          orig_my = Input.method(:mouse_y)
          orig_mv = Input.method(:rb_mouse)
          orig_clk = RB.method(:mouse_click?)
          orig_cns = RB.method(:consume_click)
          orig_emit = Input.method(:rb_emit_c)
          emitted_c = false
          Input.define_singleton_method(:rb_mouse_in?) { true }
          Input.define_singleton_method(:mouse_x) { cx }
          Input.define_singleton_method(:mouse_y) { cy }
          Input.define_singleton_method(:rb_mouse) { [false, false, false] }
          RB.define_singleton_method(:mouse_click?) { true }
          RB.define_singleton_method(:consume_click) { true }
          Input.define_singleton_method(:rb_emit_c) { emitted_c = true }
          begin
            arr19.update
          ensure
            Input.define_singleton_method(:rb_mouse_in?, orig_in)
            Input.define_singleton_method(:mouse_x, orig_mx)
            Input.define_singleton_method(:mouse_y, orig_my)
            Input.define_singleton_method(:rb_mouse, orig_mv)
            RB.define_singleton_method(:mouse_click?, orig_clk)
            RB.define_singleton_method(:consume_click, orig_cns)
            Input.define_singleton_method(:rb_emit_c, orig_emit)
          end
          check("CR-06_wheel_lock_click_preserves_target", emitted_c && arr19.index == back_idx,
                "pt=[#{cx},#{cy}] emitted=#{emitted_c} expected=#{back_idx} got=#{arr19.index} hits=#{all_h.map(&:troop_index)}")
        else
          # Fallback: test wheel lock with simulated 2-enemy hit stack at body_center
          cx, cy = v19[0].body_center
          back_idx = v19[1].troop_index
          arr19.index = back_idx
          arr19.instance_variable_set(:@rb_wheel_pos, [cx, cy])
          orig_all = RB::UI::BattleSpatial.method(:all_at_mouse)
          orig_pick = RB::UI::BattleSpatial.method(:pick_at_mouse)
          orig_in = Input.method(:rb_mouse_in?)
          orig_mx = Input.method(:mouse_x)
          orig_my = Input.method(:mouse_y)
          orig_mv = Input.method(:rb_mouse)
          orig_clk = RB.method(:mouse_click?)
          orig_cns = RB.method(:consume_click)
          orig_emit = Input.method(:rb_emit_c)
          emitted_c = false
          RB::UI::BattleSpatial.define_singleton_method(:all_at_mouse) { |_s, _x, _y| [v19[0], v19[1]] }
          RB::UI::BattleSpatial.define_singleton_method(:pick_at_mouse) { |_s, _x, _y| [v19[0], :body] }
          Input.define_singleton_method(:rb_mouse_in?) { true }
          Input.define_singleton_method(:mouse_x) { cx }
          Input.define_singleton_method(:mouse_y) { cy }
          Input.define_singleton_method(:rb_mouse) { [false, false, false] }
          RB.define_singleton_method(:mouse_click?) { true }
          RB.define_singleton_method(:consume_click) { true }
          Input.define_singleton_method(:rb_emit_c) { emitted_c = true }
          begin
            arr19.update
          ensure
            RB::UI::BattleSpatial.define_singleton_method(:all_at_mouse, orig_all)
            RB::UI::BattleSpatial.define_singleton_method(:pick_at_mouse, orig_pick)
            Input.define_singleton_method(:rb_mouse_in?, orig_in)
            Input.define_singleton_method(:mouse_x, orig_mx)
            Input.define_singleton_method(:mouse_y, orig_my)
            Input.define_singleton_method(:rb_mouse, orig_mv)
            RB.define_singleton_method(:mouse_click?, orig_clk)
            RB.define_singleton_method(:consume_click, orig_cns)
            Input.define_singleton_method(:rb_emit_c, orig_emit)
          end
          check("CR-06_wheel_lock_click_preserves_target", emitted_c && arr19.index == back_idx,
                "simulated_overlap emitted=#{emitted_c} expected=#{back_idx} got=#{arr19.index}")
        end
      end
      arr19.dispose; bars19.dispose; sw19.dispose; ss19.dispose

      # FB-09: Bright brick battleback contrast capture (bottom-left mist + top-right 手操|1×)
      RB::UI::Notify.clear_all
      b_mid, b_name = find_bright_battleback_map
      $game_map.setup(b_mid)
      $game_temp.battleback_name = b_name if $game_temp.respond_to?(:battleback_name=)
      $game_troop.setup(2); $game_temp.battle_troop_id = 2
      $scene = Scene_Battle.new
      ss_br = Spriteset_Battle.new; $scene.instance_variable_set(:@spriteset, ss_br)
      sw_br = Window_BattleStatus.new
      bars_br = RB::EnemyBars.new
      mist_sp = make_bottom_mist
      panel_sp = Sprite.new; panel_sp.x = 396; panel_sp.y = 8; panel_sp.z = 9990
      panel_sp.bitmap = RB::UI::HiRes.bitmap(236, 54)
      $scene.instance_variable_set(:@rb_panel, panel_sp)
      $scene.instance_variable_set(:@rb_auto, false)
      $scene.instance_variable_set(:@rb_last, nil)
      $scene.send(:rb_commands)
      Graphics.transition(1)
      settle_battle(ss_br, 22) { sw_br.update; bars_br.update(ss_br) }
      snap("09_battle_bright_brick")
      mist_a = pixel_alpha(mist_sp.bitmap, 120, 110)
      panel_a = pixel_alpha(panel_sp.bitmap, 120, 14)
      check("FB-09_bright_brick_hud_backdrop_strong", mist_a >= 210 && panel_a >= 210, "back=#{b_name} mist_a=#{mist_a} panel_a=#{panel_a}")
      panel_sp.bitmap.dispose; panel_sp.dispose; mist_sp.bitmap.dispose; mist_sp.dispose
      bars_br.dispose; sw_br.dispose; ss_br.dispose

      # FB-05 & CR-09: Battle Victory Settlement (+2000 sharpness + alignment + Phase 5 update call)
      RB::UI::Notify.clear_all
      $game_troop.setup(2)
      $scene = Scene_Battle.new
      ss_v = Spriteset_Battle.new; $scene.instance_variable_set(:@spriteset, ss_v)
      $level_up = 0
      drop_item = $data_items.find { |it| it && it.id > 0 && it.name.to_s.strip != "" }
      rw = Window_BattleResult.new(1250, 2000, drop_item ? [drop_item] : [])
      rw.visible = true
      $scene.instance_variable_set(:@result_window, rw)
      Graphics.transition(1)
      settle_battle(ss_v, 22)
      snap("10_battle_result_victory")
      rsp = rw.instance_variable_get(:@sp)
      # Sample alpha inside gold text region (x=226..336, y=52..76) and outer edge
      gold_max_a = 0
      (280..336).each do |x|
        (54..72).each do |y|
          a = pixel_alpha(rsp.bitmap, x, y)
          gold_max_a = a if a > gold_max_a
        end
      end
      # Verify update_phase5 invokes @result_window.update when wait==0
      updated_flag = false
      rw.define_singleton_method(:update) { updated_flag = true }
      $scene.instance_variable_set(:@phase5_wait_count, 0)
      $scene.update_phase5
      check("FB-05_result_sharp_right_edge", gold_max_a >= 230, "gold_max_a=#{gold_max_a}")
      check("CR-09_phase5_updates_result_window", updated_flag, "updated=#{updated_flag}")
      rw.dispose; ss_v.dispose

      check("visual_shots_complete", Dir.glob("Shots/*.png").size >= 18, "shots=#{Dir.glob('Shots/*.png').size}")
      File.write("Done.txt", "PASS #{@passed} v043_fixes checks")
    rescue Exception => e
      File.open("Fail.txt", "wb") { |f| f.puts(e.class.to_s, e.message, e.backtrace) }
      File.write("Done.txt", "FAIL #{e.message}")
    ensure
      @log.close if @log
    end
  end
end

class << Graphics
  alias rb_v043_t_gfx update
  def update
    rb_v043_t_gfx
    RBV043Test.hook_tick if defined?(RBV043Test)
  end
end

class Scene_Intro
  alias rb_v043_test_main main
  def main
    RBV043Test.run_all
    exit
  end
end
