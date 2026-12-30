# frozen_string_literal: true
# 《雨血：死镇 Remastered》v0.4.3 统一剧情状态机与无剧透提示解析器
# 严格遵循：
#   1. 每条剧情提示、任务目标、人物志层级、线索均带完整可追溯数据依据；
#   2. 严禁仅凭地图编号或访问顺序推断剧情进度；
#   3. 玩家尚未获知的信息绝不提前显示；无明确已确认方向时宁可返回 nil 留白；
#   4. 切档/新游戏/战败重试时与扩展存档、通知队列同步硬重置。

module RB
  module StoryState
    # 已核查的剧情阶段提示表（可追溯至原版 Map / Event / Page / Switch / Item / Evidence）
    QUEST_RULES = [
      {
        id: 'Q_J01', text: '探访庞镇南街', stage: 'J01',
        source_map: 4, source_event: 'M004E001P02', source_page: 2,
        required_switches: [], required_vars: {}, required_self_switches: [],
        prereq_events: ['M004E001P02#6'],
        complete_cond: { switches_any: [4] },
        invalidate_cond: { switches_any: [4, 6, 11] },
        priority: 10,
        evidence: 'M004E001P02 转入 Map001(9,44) 开篇自由探索'
      },
      {
        id: 'Q_J02', text: '留意镇东与鬼差动静', stage: 'J02',
        source_map: 1, source_event: 'M001E008P01', source_page: 1,
        required_switches: [4], required_vars: {}, required_self_switches: [],
        prereq_events: ['M001E003P01#131', 'M001E008P01#9'],
        complete_cond: { switches_any: [6] },
        invalidate_cond: { switches_any: [6, 11] },
        priority: 20,
        evidence: 'S004 开启于初遇少女及鬼差伏击后'
      },
      {
        id: 'Q_J03_MED', text: '将药送往庞镇角女孩家中', stage: 'J03',
        source_map: 1, source_event: 'M001E010P03', source_page: 3,
        required_switches: [6], required_vars: {}, required_self_switches: [],
        required_items: [34],
        prereq_events: ['M004E001P03#13', 'M001E010P03#4'],
        complete_cond: { switches_any: [11] },
        invalidate_cond: { switches_any: [11] },
        priority: 35,
        evidence: '仅在持有物品34(给父亲的药)且 S011(爆炸停止) 未开启时有效'
      },
      {
        id: 'Q_J03_PHARM', text: '查探镇东药房异变', stage: 'J03',
        source_map: 4, source_event: 'M004E001P03', source_page: 3,
        required_switches: [6], required_vars: {}, required_self_switches: [],
        prereq_events: ['M004E001P03#13'],
        complete_cond: { switches_any: [12] },
        invalidate_cond: { switches_any: [12] },
        priority: 30,
        evidence: 'S006 于 M004E001P03 切图后延迟置位；若已拿到药方(S012)则失效'
      },
      {
        id: 'Q_J04', text: '循“药方”打探景炀轩与镇南', stage: 'J04',
        source_map: 9, source_event: 'M009E004P01', source_page: 1,
        required_switches: [11, 12], required_vars: {}, required_self_switches: [],
        prereq_events: ['M010E003P02#77', 'M009E004P01#36'],
        complete_cond: { switches_any: [21, 23] },
        invalidate_cond: { switches_any: [23] },
        priority: 40,
        evidence: 'S011 爆炸后与 S012 取得药方(物品35)均确认'
      },
      {
        id: 'Q_J05', text: '南下林道追查青蛇屋', stage: 'J05',
        source_map: 5, source_event: 'M005E004P04', source_page: 4,
        required_switches: [21, 23], required_vars: {}, required_self_switches: [],
        prereq_events: ['M005E004P04#56', 'M005E001P04#32'],
        complete_cond: { switches_any: [25, 29] },
        invalidate_cond: { switches_any: [29] },
        priority: 50,
        evidence: 'S021 景炀轩变故与雷当告诫完成、S023 客栈异变后'
      },
      {
        id: 'Q_J05B', text: '搜寻影魅尸身寻回密信', stage: 'J05',
        source_map: 28, source_event: 'M028E004P01', source_page: 1,
        required_switches: [29], required_vars: {}, required_self_switches: [],
        prereq_events: ['M028E004P01#707'],
        complete_cond: { items_any: [37] },
        invalidate_cond: { items_any: [37] },
        priority: 64,
        evidence: 'M028E004P01 战后置 S029，尚未取得 M028E019P02 物品37(密信)'
      },
      {
        id: 'Q_J06', text: '循林道深入青蛇屋方向', stage: 'J06',
        source_map: 28, source_event: 'M028E019P02', source_page: 2,
        required_switches: [29], required_items: [37], required_vars: {}, required_self_switches: [],
        prereq_events: ['M028E004P01#707', 'M028E019P02#7'],
        complete_cond: { switches_any: [30, 31] },
        invalidate_cond: { switches_any: [31] },
        priority: 60,
        evidence: '取得左殇密信(物品37)后方可离开树林南3前往青蛇屋'
      },
      {
        id: 'Q_J07', text: '探查青蛇屋迷宫机关', stage: 'J07',
        source_map: 31, source_event: 'M031E002P02', source_page: 2,
        required_switches: [30, 31], required_vars: {}, required_self_switches: [],
        prereq_events: ['M029E003P01#94', 'M031E002P02#29'],
        complete_cond: { switches_any: [35] },
        invalidate_cond: { switches_any: [35] },
        priority: 70,
        evidence: 'S030 青蛇屋异变与 S031 山道异变确认后'
      },
      {
        id: 'Q_J08', text: '脱离迷宫前往山道古庙', stage: 'J08',
        source_map: 34, source_event: 'M034E002P01', source_page: 1,
        required_switches: [35], required_vars: {}, required_self_switches: [],
        prereq_events: ['M034E002P01'],
        complete_cond: { switches_any: [36, 40] },
        invalidate_cond: { switches_any: [40] },
        priority: 80,
        evidence: 'S035 迷宫深处击败雷当后'
      },
      {
        id: 'Q_J09', text: '沿长山道直赴断魂崖', stage: 'J09',
        source_map: 36, source_event: 'M036', source_page: 1,
        required_switches: [36, 40], required_vars: {}, required_self_switches: [],
        prereq_events: ['M036'],
        complete_cond: { switches_any: [43, 59] },
        invalidate_cond: { switches_any: [43, 59] },
        priority: 90,
        evidence: 'S036 & S040 破庙夜色回忆结束后'
      }
    ].freeze

    class << self
      def sw?(id)
        !!($game_switches && $game_switches[id])
      end

      def var(id)
        $game_variables ? $game_variables[id].to_i : 0
      end

      def has_item?(id)
        $game_party ? $game_party.item_number(id) > 0 : false
      end

      def cutscene_or_blocked?
        return true unless $scene.is_a?(Scene_Map)
        return true unless $game_map && $game_temp && $game_system
        return true if $game_temp.in_battle
        return true if $game_temp.message_window_showing
        return true if $game_temp.choice_max.to_i > 0
        return true if $game_temp.transition_processing
        return true if $game_system.map_interpreter && $game_system.map_interpreter.running?
        return true if sw?(50) # 书籍/卷宗阅读中
        return true unless playable_map?($game_map.map_id)
        false
      end

      def playable_map?(map_id)
        defined?(RB::V04Data) && RB::V04Data::PLAYABLE_MAPS.key?(map_id.to_i)
      end

      def condition_met?(cond, explored_maps: nil)
        return false unless cond.is_a?(Hash)
        return true if cond[:always]
        has_any = false
        ok = true
        if cond[:switches_all] && !cond[:switches_all].empty?
          has_any = true
          ok &&= cond[:switches_all].all? { |s| sw?(s) }
        end
        if cond[:items_all] && !cond[:items_all].empty?
          has_any = true
          ok &&= cond[:items_all].all? { |it| has_item?(it) }
        end
        any_checks = []
        if cond[:switches_any] && !cond[:switches_any].empty?
          has_any = true
          any_checks << cond[:switches_any].any? { |s| sw?(s) }
        end
        if cond[:items_any] && !cond[:items_any].empty?
          has_any = true
          any_checks << cond[:items_any].any? { |it| has_item?(it) }
        end
        if cond[:maps_any] && !cond[:maps_any].empty?
          has_any = true
          cur = $game_map ? $game_map.map_id : 0
          exp = explored_maps || (defined?(RB::ExtState) ? RB::ExtState.explored_maps : [])
          any_checks << cond[:maps_any].any? { |m| exp.include?(m) || cur == m }
        end
        if cond[:vars_min] && !cond[:vars_min].empty?
          has_any = true
          any_checks << cond[:vars_min].any? { |vid, vmin| var(vid) >= vmin }
        end
        return false unless has_any
        ok &&= any_checks.any? unless any_checks.empty?
        ok
      end

      def debug_explain
        q = RB::QuestResolver.current_hint
        {
          map_id: $game_map ? $game_map.map_id : 0,
          playable: $game_map ? playable_map?($game_map.map_id) : false,
          blocked: cutscene_or_blocked?,
          interpreter_running: !!($game_system && $game_system.map_interpreter && $game_system.map_interpreter.running?),
          message_showing: !!($game_temp && $game_temp.message_window_showing),
          reading_book: sw?(50),
          hint_mode: RB::HintManager.mode,
          active_hint: q ? { id: q[:id], text: q[:text], stage: q[:stage], evidence: q[:evidence] } : nil,
          journal_ids: RB::StoryResolver.unlocked_journal.map { |j| j[:id] },
          characters: RB::CharacterUnlockResolver.unlocked_characters.map { |c| [c[:def][:id], c[:tier]] },
          clues: RB::StoryResolver.unlocked_clues.map { |c| c[:id] }
        }
      end
    end
  end

  module StoryResolver
    class << self
      def unlocked_journal(explored_maps: nil)
        return [] unless defined?(RB::V04Data)
        cur = $game_map ? $game_map.map_id : 0
        exp = explored_maps || (defined?(RB::ExtState) ? RB::ExtState.explored_maps : [])
        # 在 M063/M062/M060 等启动/过场图且未探索任何可玩地图时，严禁提前解锁 J01
        RB::V04Data::JOURNAL.select do |j|
          sw_ok = if j[:switches_all].empty?
                    j[:default_map].nil? || cur == j[:default_map] || exp.include?(j[:default_map])
                  else
                    j[:switches_all].all? { |s| RB::StoryState.sw?(s) }
                  end
          it_ok = j[:items_all].nil? || j[:items_all].empty? || j[:items_all].all? { |id| RB::StoryState.has_item?(id) }
          sw_ok && it_ok
        end
      end

      def unlocked_clues(explored_maps: nil)
        return [] unless defined?(RB::V04Data)
        RB::V04Data::CLUES.select { |cl| RB::StoryState.condition_met?(cl, explored_maps: explored_maps) }
      end
    end
  end

  module CharacterUnlockResolver
    class << self
      def character_tier(char_def, explored_maps: nil)
        return 0 unless char_def
        best = 0
        char_def[:tiers].each do |t|
          if RB::StoryState.condition_met?(t, explored_maps: explored_maps)
            best = t[:tier] if t[:tier] > best
          end
        end
        best = 1 if best == 0 && char_def[:always_known]
        best
      end

      def unlocked_characters(explored_maps: nil)
        return [] unless defined?(RB::V04Data)
        out = []
        RB::V04Data::CHARACTERS.each do |c|
          tier = character_tier(c, explored_maps: explored_maps)
          next if tier <= 0
          bios = c[:tiers].select { |t| t[:tier] <= tier }
          cur_name = c[:name]
          cur_title = c[:title]
          cur_portrait = c[:portrait]
          bios.each do |t|
            cur_name = t[:name] if t.key?(:name)
            cur_title = t[:title] if t.key?(:title)
            cur_portrait = t[:portrait] if t.key?(:portrait)
          end
          out << { def: c, tier: tier, bios: bios, name: cur_name, title: cur_title, portrait: cur_portrait }
        end
        out
      end

      def display_name_for(char_id, explored_maps: nil)
        return '' unless defined?(RB::V04Data)
        c = RB::V04Data::CHARACTERS.find { |x| x[:id] == char_id }
        return '' unless c
        tier = character_tier(c, explored_maps: explored_maps)
        cur_name = c[:name]
        c[:tiers].each do |t|
          break if t[:tier] > tier
          cur_name = t[:name] if t.key?(:name)
        end
        cur_name
      end

      def unlocked_relationships(explored_maps: nil)
        return [] unless defined?(RB::V04Data)
        tiers = {}
        RB::V04Data::CHARACTERS.each { |c| tiers[c[:id]] = character_tier(c, explored_maps: explored_maps) }
        out = []
        RB::V04Data::RELATIONSHIPS.each do |r|
          next unless tiers[r[:a]].to_i > 0 && tiers[r[:b]].to_i > 0
          sw_all_ok = r[:switches].nil? || r[:switches].empty? || r[:switches].all? { |s| RB::StoryState.sw?(s) }
          sw_any_ok = r[:switches_any].nil? || r[:switches_any].empty? || r[:switches_any].any? { |s| RB::StoryState.sw?(s) }
          it_all_ok = r[:items_all].nil? || r[:items_all].empty? || r[:items_all].all? { |it| RB::StoryState.has_item?(it) }
          next unless sw_all_ok && sw_any_ok && it_all_ok
          has_up_sw = r[:up_switches] && !r[:up_switches].empty?
          has_up_it = r[:up_items] && !r[:up_items].empty?
          up = (has_up_sw || has_up_it) &&
               (!has_up_sw || r[:up_switches].all? { |s| RB::StoryState.sw?(s) }) &&
               (!has_up_it || r[:up_items].all? { |it| RB::StoryState.has_item?(it) })
          out << {
            id: r[:id], a: r[:a], b: r[:b], kind: r[:kind],
            label: (up && r[:up_label]) ? r[:up_label] : r[:label],
            desc:  (up && r[:up_desc])  ? r[:up_desc]  : r[:desc]
          }
        end
        out
      end
    end
  end

  module QuestResolver
    class << self
      def rule_active?(rule)
        return false unless rule[:required_switches].all? { |s| RB::StoryState.sw?(s) }
        if rule[:required_items] && !rule[:required_items].empty?
          return false unless rule[:required_items].all? { |id| RB::StoryState.has_item?(id) }
        end
        if rule[:required_vars] && !rule[:required_vars].empty?
          return false unless rule[:required_vars].all? { |vid, vmin| RB::StoryState.var(vid) >= vmin }
        end
        if rule[:invalidate_cond] && RB::StoryState.condition_met?(rule[:invalidate_cond])
          return false
        end
        if rule[:complete_cond] && RB::StoryState.condition_met?(rule[:complete_cond])
          return false
        end
        true
      end

      # 返回当前已由游戏数据确凿证实的最高优先级调查方向；若无确凿信息则返回 nil（宁可留白也不捏造）
      def current_hint
        # 尚未踏入任何可玩地图（例如 M063/M062/M060 开场演出）时一律不返回任务提示
        exp = defined?(RB::ExtState) ? RB::ExtState.explored_maps : []
        cur = $game_map ? $game_map.map_id : 0
        return nil if exp.empty? && !RB::StoryState.playable_map?(cur)
        candidates = RB::StoryState::QUEST_RULES.select { |r| rule_active?(r) }
        return nil if candidates.empty?
        candidates.max_by { |r| r[:priority] }
      end
    end
  end

  module HintManager
    @last_hint_id = nil
    @brief_ttl = 0
    @brief_max = 180 # 约 4.5 秒 (40FPS)
    @seeded = false

    class << self
      def mode
        raw = defined?(RB) && RB.respond_to?(:setting) ? RB.setting('StoryHintMode', 'brief').to_s.downcase : 'brief'
        %w[immersion brief persistent].include?(raw) ? raw : 'brief'
      end

      def reset!
        @last_hint_id = nil
        @brief_ttl = 0
        @seeded = false
      end

      def seed_from_current!
        h = RB::QuestResolver.current_hint
        @last_hint_id = h ? h[:id] : nil
        @brief_ttl = 0
        @seeded = true
      end

      def refresh_visibility
        @brief_ttl = 0 if mode == 'immersion'
      end

      def tick
        return nil if RB::StoryState.cutscene_or_blocked?
        m = mode
        return nil if m == 'immersion'
        hint = RB::QuestResolver.current_hint
        unless hint
          @last_hint_id = nil
          @brief_ttl = 0
          return nil
        end
        if !@seeded
          @last_hint_id = hint[:id]
          @seeded = true
          @brief_ttl = 0
        elsif hint[:id] != @last_hint_id
          @last_hint_id = hint[:id]
          @brief_ttl = @brief_max
        end

        if m == 'persistent'
          { hint: hint, alpha: 215 }
        elsif @brief_ttl > 0
          @brief_ttl -= 1
          alpha = @brief_ttl < 24 ? (@brief_ttl * 235 / 24.0).round : 235
          { hint: hint, alpha: alpha.clamp(0, 235) }
        else
          nil
        end
      end

      # 供测试检查当前状态
      def state
        { mode: mode, last_hint_id: @last_hint_id, brief_ttl: @brief_ttl, blocked: RB::StoryState.cutscene_or_blocked? }
      end
    end
  end
end
