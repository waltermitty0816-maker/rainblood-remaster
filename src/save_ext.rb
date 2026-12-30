# frozen_string_literal: true
# 《雨血：死镇 Remastered》v0.4 扩展存档与防剧透状态引擎 (Task 19)
# 严格遵循 docs/technical/v0.4-扩展存档与剧情数据架构.md：
#   1. 原版 12 段 Marshal 4.8 .rxdata 零改动；
#   2. 同槽 .rbext.json 附属文件 + .bak 备份 + 原子落盘；
#   3. 读档硬重置 + binding 指纹校验 + 基于实时开关/变量/背包的确定性裁剪（零未来剧透）。

module RB
  # 零外部依赖轻量 UTF-8 JSON 编解码器（适配 mkxp-z Ruby 3.x）
  module MiniJSON
    def self.dump(obj)
      case obj
      when nil then 'null'
      when true then 'true'
      when false then 'false'
      when Integer, Float then obj.to_s
      when String, Symbol
        s = obj.to_s.gsub('\\', '\\\\').gsub('"', '\\"').gsub("\n", '\\n').gsub("\r", '\\r').gsub("\t", '\\t')
        "\"#{s}\""
      when Array
        '[' + obj.map { |v| dump(v) }.join(',') + ']'
      when Hash
        '{' + obj.map { |k, v| "#{dump(k.to_s)}:#{dump(v)}" }.join(',') + '}'
      else
        dump(obj.to_s)
      end
    end

    class Parser
      def initialize(str)
        @s = str.to_s
        @i = 0
        @len = @s.length
      end

      def parse
        skip_ws
        val = parse_val
        skip_ws
        val
      end

      private

      def skip_ws
        @i += 1 while @i < @len && @s[@i] =~ /\s/
      end

      def parse_val
        skip_ws
        raise 'EOF' if @i >= @len
        case @s[@i]
        when '{' then parse_obj
        when '[' then parse_arr
        when '"' then parse_str
        when 't' then expect('true', true)
        when 'f' then expect('false', false)
        when 'n' then expect('null', nil)
        else parse_num
        end
      end

      def expect(lit, val)
        raise "Expected #{lit}" unless @s[@i, lit.length] == lit
        @i += lit.length
        val
      end

      def parse_str
        @i += 1
        out = +''
        while @i < @len
          ch = @s[@i]
          @i += 1
          return out if ch == '"'
          if ch == '\\'
            esc = @s[@i]
            @i += 1
            case esc
            when '"', '\\', '/' then out << esc
            when 'n' then out << "\n"
            when 'r' then out << "\r"
            when 't' then out << "\t"
            when 'u'
              hex = @s[@i, 4]
              @i += 4
              out << hex.to_i(16).chr(Encoding::UTF_8)
            else out << esc.to_s
            end
          else
            out << ch
          end
        end
        raise 'Unterminated string'
      end

      def parse_num
        m = /\A-?\d+(?:\.\d+)?(?:[eE][+-]?\d+)?/.match(@s[@i..-1])
        raise 'Bad number' unless m
        @i += m[0].length
        m[0].include?('.') || m[0].include?('e') || m[0].include?('E') ? m[0].to_f : m[0].to_i
      end

      def parse_arr
        @i += 1
        arr = []
        skip_ws
        if @s[@i] == ']'
          @i += 1
          return arr
        end
        loop do
          arr << parse_val
          skip_ws
          if @s[@i] == ','
            @i += 1
          elsif @s[@i] == ']'
            @i += 1
            return arr
          else
            raise 'Bad array'
          end
        end
      end

      def parse_obj
        @i += 1
        h = {}
        skip_ws
        if @s[@i] == '}'
          @i += 1
          return h
        end
        loop do
          skip_ws
          k = parse_str
          skip_ws
          raise 'Expected :' unless @s[@i] == ':'
          @i += 1
          h[k] = parse_val
          skip_ws
          if @s[@i] == ','
            @i += 1
          elsif @s[@i] == '}'
            @i += 1
            return h
          else
            raise 'Bad object'
          end
        end
      end
    end

    def self.parse(str)
      Parser.new(str).parse
    end
  end

  module ExtState
    SCHEMA_VERSION = 1
    MAX_MARKERS = 64

    @explored_maps = []
    @investigated_events = []
    @custom_markers = []
    @seen_journal = {}
    @seen_clues = {}
    @seen_char_tiers = {}

    class << self
      attr_reader :explored_maps, :investigated_events, :custom_markers

      def reset!
        @explored_maps = []
        @investigated_events = []
        @custom_markers = []
        @seen_journal = {}
        @seen_clues = {}
        @seen_char_tiers = {}
      end

      def snapshot_mem
        {
          explored_maps: @explored_maps.dup,
          investigated_events: @investigated_events.dup,
          custom_markers: @custom_markers.map(&:dup),
          seen_journal: @seen_journal.dup,
          seen_clues: @seen_clues.dup,
          seen_char_tiers: @seen_char_tiers.dup
        }
      end

      def restore_mem(snap)
        return reset! unless snap.is_a?(Hash)
        @explored_maps = snap[:explored_maps].dup
        @investigated_events = snap[:investigated_events].dup
        @custom_markers = snap[:custom_markers].map(&:dup)
        @seen_journal = snap[:seen_journal].dup
        @seen_clues = snap[:seen_clues].dup
        @seen_char_tiers = snap[:seen_char_tiers].dup
      end

      def playable_map?(map_id)
        defined?(RB::V04Data) && RB::V04Data::PLAYABLE_MAPS.key?(map_id.to_i)
      end

      def record_map(map_id, notify: false)
        mid = map_id.to_i
        return false unless playable_map?(mid)
        added = false
        unless @explored_maps.include?(mid)
          @explored_maps << mid
          @explored_maps.sort!
          added = true
        end
        can_notify = notify && $scene.is_a?(Scene_Map) && defined?(RB::UI::Notify) &&
                     (!defined?(RB::StoryState) || !RB::StoryState.cutscene_or_blocked?) &&
                     (!defined?(RB::HintManager) || RB::HintManager.mode != 'immersion')
        if added && can_notify
          m = RB::V04Data::PLAYABLE_MAPS[mid]
          RB::UI::Notify.push("踏入新境 · #{m[:name]}", kind: :story, merge_key: [:map, mid]) if m
        end
        sync_notifications if can_notify
        added
      end

      def record_event(map_id, event_id)
        mid = map_id.to_i
        eid = event_id.to_i
        return unless playable_map?(mid) && eid > 0
        key = format('M%03dE%03d', mid, eid)
        @investigated_events << key unless @investigated_events.include?(key)
      end

      def investigated?(map_id, event_id)
        @investigated_events.include?(format('M%03dE%03d', map_id.to_i, event_id.to_i))
      end

      def add_marker(map_id, label, icon: 'note', x: 0, y: 0)
        mid = map_id.to_i
        return nil unless playable_map?(mid)
        @custom_markers.shift while @custom_markers.size >= MAX_MARKERS
        mk = {
          'id' => format('mk_%03d_%d', mid, @custom_markers.size + 1),
          'map_id' => mid,
          'x' => x.to_i,
          'y' => y.to_i,
          'icon' => icon.to_s,
          'label' => label.to_s[0, 24],
          'created_frame' => Graphics.frame_count
        }
        @custom_markers << mk
        mk
      end

      def remove_markers_for_map(map_id)
        @custom_markers.reject! { |m| m['map_id'].to_i == map_id.to_i }
      end

      def markers_for_map(map_id)
        @custom_markers.select { |m| m['map_id'].to_i == map_id.to_i }
      end

      # ── 防剧透确定性判定（严格依赖当前存档实时开关/变量/背包/探索图）──
      def sw?(id)
        !!($game_switches && $game_switches[id])
      end

      def var(id)
        $game_variables ? $game_variables[id].to_i : 0
      end

      def has_item?(id)
        $game_party ? $game_party.item_number(id) > 0 : false
      end

      def condition_met?(cond)
        return RB::StoryState.condition_met?(cond, explored_maps: @explored_maps) if defined?(RB::StoryState)
        false
      end

      def unlocked_journal
        return RB::StoryResolver.unlocked_journal(explored_maps: @explored_maps) if defined?(RB::StoryResolver)
        []
      end

      def character_tier(char_def)
        return RB::CharacterUnlockResolver.character_tier(char_def, explored_maps: @explored_maps) if defined?(RB::CharacterUnlockResolver)
        0
      end

      def unlocked_characters
        return RB::CharacterUnlockResolver.unlocked_characters(explored_maps: @explored_maps) if defined?(RB::CharacterUnlockResolver)
        []
      end

      def unlocked_relationships
        return RB::CharacterUnlockResolver.unlocked_relationships(explored_maps: @explored_maps) if defined?(RB::CharacterUnlockResolver)
        []
      end

      def unlocked_clues
        return RB::StoryResolver.unlocked_clues(explored_maps: @explored_maps) if defined?(RB::StoryResolver)
        []
      end

      def seed_seen_from_current!
        @seen_journal = unlocked_journal.each_with_object({}) { |j, h| h[j[:id]] = true }
        @seen_clues = unlocked_clues.each_with_object({}) { |c, h| h[c[:id]] = true }
        @seen_char_tiers = unlocked_characters.each_with_object({}) { |c, h| h[c[:def][:id]] = c[:tier] }
        RB::HintManager.seed_from_current! if defined?(RB::HintManager)
      end

      def sync_notifications
        return unless $scene.is_a?(Scene_Map) && defined?(RB::UI::Notify)
        # 严格禁止在对白、过场、战斗、阅读书籍、切换画面或沉浸模式下弹出剧情提示
        return if defined?(RB::StoryState) && RB::StoryState.cutscene_or_blocked?
        immersion = defined?(RB::HintManager) && RB::HintManager.mode == 'immersion'
        unlocked_journal.each do |j|
          unless @seen_journal[j[:id]]
            @seen_journal[j[:id]] = true
            RB::UI::Notify.push("江湖手记更新 · #{j[:title]}", kind: :story, merge_key: [:journal, j[:id]]) unless immersion
          end
        end
        unlocked_clues.each do |cl|
          unless @seen_clues[cl[:id]]
            @seen_clues[cl[:id]] = true
            RB::UI::Notify.push("收录线索 · #{cl[:title]}", kind: :story, merge_key: [:clue, cl[:id]]) unless immersion
          end
        end
        unlocked_characters.each do |ce|
          cid = ce[:def][:id]
          prev = @seen_char_tiers[cid].to_i
          if ce[:tier] > prev
            @seen_char_tiers[cid] = ce[:tier]
            cname = ce[:name] || ce[:def][:name]
            msg = prev == 0 ? "人物志收录 · #{cname}" : "人物档案更新 · #{cname}"
            RB::UI::Notify.push(msg, kind: :story, merge_key: [:char, cid]) unless immersion
          end
        end
      end

      # ── 主副指纹校验与旧档安全重建 ──
      def current_binding
        actor1 = ($game_actors && $game_actors[1]) || ($game_party && $game_party.actors && $game_party.actors[0])
        {
          'save_count'   => $game_system ? $game_system.save_count.to_i : 0,
          'magic_number' => $game_system ? $game_system.magic_number.to_i : 0,
          'frame_count'  => Graphics.frame_count.to_i,
          'map_id'       => $game_map ? $game_map.map_id.to_i : 0,
          'actor1_level' => actor1 ? actor1.level.to_i : 0
        }
      end

      # CR-02：正确处理 .new / .bak 尾缀，绝不把二进制 .rxdata.bak 或打开中的 .rxdata.new 当成 JSON 路径！
      def sidecar_path(rx_path)
        s = rx_path.to_s
        suffix = ''
        if s =~ /(\.(?:bak|new))\z/i
          suffix = $1
          s = s[0, s.length - suffix.length]
        end
        base = if s =~ /\.rxdata\z/i
                 s.sub(/\.rxdata\z/i, '.rbext.json')
               else
                 s + '.rbext.json'
               end
        base + suffix
      end

      def infer_kind_slot(rx_path)
        base = File.basename(rx_path.to_s).sub(/\.(?:bak|new)\z/i, '')
        if base.casecmp('Auto.rxdata') == 0
          ['auto', nil]
        elsif base.casecmp('Quick.rxdata') == 0
          ['quick', nil]
        elsif base =~ /\AYuxue1_(\d+)\.rxdata\z/i
          ['manual', $1.to_i]
        else
          ['manual', nil]
        end
      end

      def sidecar_suppressed?
        @suppress_sidecar_depth.to_i > 0
      end

      def with_suppressed_sidecar
        @suppress_sidecar_depth = @suppress_sidecar_depth.to_i + 1
        yield
      ensure
        @suppress_sidecar_depth = [@suppress_sidecar_depth.to_i - 1, 0].max
      end

      def build_payload(rx_path)
        kind, slot = infer_kind_slot(rx_path)
        record_map($game_map.map_id, notify: false) if $game_map
        {
          'schema_version' => SCHEMA_VERSION,
          'save_kind' => kind,
          'slot_index' => slot,
          'binding' => current_binding,
          'explored_maps' => @explored_maps.select { |m| playable_map?(m) }.uniq.sort,
          'investigated_events' => @investigated_events.uniq,
          'unlocked_journal_ids' => unlocked_journal.map { |j| j[:id] },
          'unlocked_character_tiers' => unlocked_characters.each_with_object({}) { |c, h| h[c[:def][:id]] = c[:tier] },
          'unlocked_clue_ids' => unlocked_clues.map { |c| c[:id] },
          'custom_map_markers' => @custom_markers.select { |m| playable_map?(m['map_id']) }.first(MAX_MARKERS),
          'updated_at_utc' => Time.now.utc.strftime('%Y-%m-%dT%H:%M:%SZ')
        }
      end

      def stage_sidecar(rx_path)
        return nil unless rx_path && !rx_path.to_s.empty?
        sp = sidecar_path(rx_path)
        tmp = sp + '.new'
        raw = RB::MiniJSON.dump(build_payload(rx_path))
        File.open(tmp, 'wb') { |f| f.write(raw); f.flush }
        parsed = RB::MiniJSON.parse(File.read(tmp, encoding: 'UTF-8'))
        raise IOError, 'sidecar verify failed' unless parsed.is_a?(Hash) && parsed['schema_version'].to_i == SCHEMA_VERSION
        tmp
      rescue StandardError
        cleanup_stage_sidecar(tmp)
        nil
      end

      def commit_sidecar(rx_path, tmp_path, rotate_bak: true)
        return false unless tmp_path && File.file?(tmp_path)
        sp = sidecar_path(rx_path)
        bak = sp + '.bak'
        if rotate_bak && File.file?(sp)
          File.delete(bak) if File.file?(bak)
          File.rename(sp, bak)
        end
        File.delete(sp) if File.file?(sp) && !rotate_bak
        File.rename(tmp_path, sp)
        true
      rescue StandardError
        cleanup_stage_sidecar(tmp_path)
        false
      end

      def cleanup_stage_sidecar(tmp_path)
        File.delete(tmp_path) if tmp_path && File.file?(tmp_path)
      rescue StandardError
        nil
      end

      def rebuild_from_globals!
        reset!
        cur = $game_map ? $game_map.map_id.to_i : 0
        record_map(cur, notify: false) if playable_map?(cur)
        # 仅根据当前已开启的绝对前置开关安全回填必然经过的前序可玩枢纽图
        record_map(1, notify: false) if cur > 0 && (playable_map?(cur) || sw?(1))
        record_map(2, notify: false) if sw?(4) || sw?(6) || sw?(11)
        record_map(3, notify: false) if sw?(11)
        record_map(5, notify: false) if sw?(15) || sw?(18) || sw?(21)
        record_map(26, notify: false) if sw?(25)
        record_map(28, notify: false) if sw?(29)
        record_map(29, notify: false) if sw?(30)
        record_map(33, notify: false) if sw?(31) || sw?(32)
        seed_seen_from_current!
      end

      def save_for(rx_path)
        return false unless rx_path && !rx_path.to_s.empty?
        tmp = stage_sidecar(rx_path)
        return false unless tmp
        commit_sidecar(rx_path, tmp, rotate_bak: true)
      end

      def load_for(rx_path)
        reset!
        kind, slot = infer_kind_slot(rx_path)
        sp = sidecar_path(rx_path)
        cands = if sp =~ /\.bak\z/i
                  [sp]
                else
                  [sp, sp + '.bak']
                end
        raw_obj = nil
        cands.each do |cand|
          next unless File.file?(cand)
          begin
            parsed = RB::MiniJSON.parse(File.read(cand, encoding: 'UTF-8'))
            if valid_sidecar?(parsed, kind, slot)
              raw_obj = parsed
              break
            end
          rescue StandardError
            next
          end
        end

        if raw_obj
          @explored_maps = Array(raw_obj['explored_maps']).map(&:to_i).select { |m| playable_map?(m) }.uniq.sort
          @investigated_events = Array(raw_obj['investigated_events']).map(&:to_s).uniq
          @custom_markers = Array(raw_obj['custom_map_markers']).select { |m| m.is_a?(Hash) && playable_map?(m['map_id']) }.first(MAX_MARKERS)
          record_map($game_map.map_id, notify: false) if $game_map
          seed_seen_from_current!
          true
        else
          rebuild_from_globals!
          false
        end
      end

      def valid_sidecar?(obj, kind, slot)
        return false unless obj.is_a?(Hash)
        return false unless obj['schema_version'].to_i == SCHEMA_VERSION
        return false unless obj['save_kind'].to_s == kind
        return false unless obj['slot_index'] == slot
        b = obj['binding']
        return false unless b.is_a?(Hash)
        cur = current_binding
        cur.all? { |k, v| b[k].to_i == v.to_i }
      end
    end
  end
end

# ── 生命周期与主副档同步钩子 ──
class Scene_Title
  unless method_defined?(:rb_ext_title_main)
    alias rb_ext_title_main main
    def main
      RB::ExtState.reset!
      RB::HintManager.reset! if defined?(RB::HintManager)
      RB::UI::Notify.clear_all if defined?(RB::UI::Notify)
      rb_ext_title_main
    end

    alias rb_ext_title_new command_new_game
    def command_new_game
      RB::ExtState.reset!
      RB::HintManager.reset! if defined?(RB::HintManager)
      RB::UI::Notify.clear_all if defined?(RB::UI::Notify)
      rb_ext_title_new
      RB::ExtState.record_map($game_map.map_id, notify: false) if $game_map
      RB::ExtState.seed_seen_from_current!
    end
  end
end

class Scene_Save
  unless method_defined?(:rb_ext_write_save_data)
    alias rb_ext_write_save_data write_save_data
    def write_save_data(file)
      rb_ext_write_save_data(file)
      return if RB::ExtState.sidecar_suppressed?
      if file && file.respond_to?(:path)
        fpath = file.path.to_s
        return if fpath =~ /\.(?:new|bak)\z/i
        RB::ExtState.save_for(fpath)
      end
    end
  end
end

class Scene_Load
  unless method_defined?(:rb_ext_read_save_data)
    alias rb_ext_read_save_data read_save_data
    def read_save_data(file)
      RB::ExtState.reset!
      RB::HintManager.reset! if defined?(RB::HintManager)
      if defined?(RB::UI::Notify)
        RB::UI::Notify.respond_to?(:clear_deferred) ? RB::UI::Notify.clear_deferred : RB::UI::Notify.clear_all
      end
      rb_ext_read_save_data(file)
      if file && file.respond_to?(:path)
        RB::ExtState.load_for(file.path)
      else
        RB::ExtState.rebuild_from_globals!
      end
    end
  end
end

if defined?(RB::Saves)
  class << RB::Saves
    unless method_defined?(:rb_ext_saves_write)
      alias rb_ext_saves_write write
      def write(path)
        # CR-02：抑制内层 write_save_data 的即时 sidecar 写入，由 RB::Saves.write 主从协同原子提交
        RB::ExtState.with_suppressed_sidecar do
          rb_ext_saves_write(path)
        end
      end

      alias rb_ext_saves_restore restore
      def restore(path)
        old_ext = RB::ExtState.snapshot_mem
        ok = rb_ext_saves_restore(path)
        if ok
          RB::HintManager.reset! if defined?(RB::HintManager)
          if defined?(RB::UI::Notify)
            RB::UI::Notify.respond_to?(:clear_deferred) ? RB::UI::Notify.clear_deferred : RB::UI::Notify.clear_all
          end
        else
          RB::ExtState.restore_mem(old_ext)
        end
        ok
      end
    end
  end
end

class Game_Map
  unless method_defined?(:rb_ext_map_setup)
    alias rb_ext_map_setup setup
    def setup(map_id)
      rb_ext_map_setup(map_id)
      RB::ExtState.record_map(map_id, notify: $scene.is_a?(Scene_Map))
    end
  end
end

class Game_Event
  unless method_defined?(:rb_ext_event_start)
    alias rb_ext_event_start start
    def start
      if @trigger == 0 && $game_map
        RB::ExtState.record_event($game_map.map_id, @id)
      end
      rb_ext_event_start
    end
  end
end

class Scene_Map
  unless method_defined?(:rb_ext_map_update)
    alias rb_ext_map_update update
    def update
      rb_ext_map_update
      return unless $scene == self
      @rb_ext_tick = @rb_ext_tick.to_i + 1
      if @rb_ext_tick >= 20
        @rb_ext_tick = 0
        RB::ExtState.sync_notifications
      end
    end
  end
end
