# frozen_string_literal: true
# 《雨血：死镇 Remastered》v0.4 探索交互体验优化 (Task 18)
# 仅在自由探索时对邻近可交互事件与出口提供克制水墨微标（已查验态自动降权），对话/过场/战斗中彻底隐退

module RB
  module UI
    class ExploreHintsOverlay
      def initialize
        @sp = Sprite.new
        @sp.z = 2200
        @sp.bitmap = RB::UI::HiRes.bitmap(172, 28)
        @sp.visible = false
        @last_sig = nil
      end

      def dispose
        return unless @sp && !@sp.disposed?
        @sp.bitmap.dispose if @sp.bitmap && !@sp.bitmap.disposed?
        @sp.dispose
      end

      def update
        return unless @sp && !@sp.disposed?
        unless show_allowed?
          @sp.visible = false
          return
        end

        hint = find_nearby_hint
        unless hint
          @sp.visible = false
          return
        end

        sx, sy, text, inspected = hint
        @sp.x = (sx - 86).clamp(8, 640 - 180)
        # 抬升至头顶上方安全区，避免覆盖原版门框 ▽ 提示三角
        @sp.y = (sy - 62).clamp(8, 440)
        @sp.visible = true

        sig = [text, inspected, RB.font]
        return if @last_sig == sig
        @last_sig = sig

        b = @sp.bitmap
        b.clear
        t = Theme
        tw = [Type.measure(b, text, size: 12, role: :body).width + 24, 170].min
        ox = (172 - tw) / 2
        Draw.ink_wash(b, ox, 2, tw, 24, alpha: inspected ? 168 : 212, accent: :none)
        col = inspected ? t::PAPER_DIM : t::GOLD_TEXT
        Type.draw(b, ox, 4, tw, 20, text, 1, size: 12, role: :body, color: col)
      end

      private

      def show_allowed?
        return false unless RB.option('ExploreHints', true)
        return false unless $scene.is_a?(Scene_Map) && $game_map && $game_player && $game_temp
        return false if $game_temp.message_window_showing || $game_temp.in_battle
        return false if $game_system && $game_system.map_interpreter && $game_system.map_interpreter.running?
        return false unless RB::ExtState.playable_map?($game_map.map_id)
        true
      end

      def find_nearby_hint
        px, py = $game_player.x, $game_player.y
        dx, dy = case $game_player.direction
                 when 2 then [0, 1]
                 when 4 then [-1, 0]
                 when 6 then [1, 0]
                 when 8 then [0, -1]
                 else [0, 0]
                 end
        fx, fy = px + dx, py + dy
        mid = $game_map.map_id

        # 1. 优先检查正前方或脚下可按确认键交互的事件
        if $game_map.events
          $game_map.events.each_value do |ev|
            next unless ev && !ev.instance_variable_get(:@erased)
            next unless ev.trigger == 0
            list = ev.list
            next unless list && list.size > 1
            if (ev.x == fx && ev.y == fy) || (ev.x == px && ev.y == py)
              done = RB::ExtState.investigated?(mid, ev.id)
              ak = RB.setting('ActionKey', 'E')
              lbl = done ? "#{ak} 已查" : "#{ak} 探查"
              return [ev.screen_x, ev.screen_y, lbl, done]
            end
          end
        end

        # 2. 次选：邻近 2 格内当前真正可触发的可玩地图出口微提示（FB-04 精确页条件与页内门控过滤）
        m = defined?(RB::V04Data) ? RB::V04Data::PLAYABLE_MAPS[mid] : nil
        if m && m[:exits]
          m[:exits].each do |ex|
            dist = (ex[:x] - px).abs + (ex[:y] - py).abs
            next unless dist <= 2
            next unless exit_active_now?(mid, ex)
            known = RB::ExtState.explored_maps.include?(ex[:to])
            ev = ex[:event_id] && $game_map.events ? $game_map.events[ex[:event_id]] : nil
            prefix = (ev && ev.trigger == 0) ? '调查通往' : '通往'
            lbl = known ? "#{prefix} · #{ex[:name]}" : "#{prefix} · 未知去路"
            return [$game_player.screen_x, $game_player.screen_y, lbl, !known]
          end
        end
        nil
      end

      def exit_active_now?(mid, ex)
        # a) 验证实时事件存在、未抹除、当前激活页 trigger ∈ 0..2 且列表含指向 ex[:to] 的 201 传送指令
        if ex[:event_id]
          ev = $game_map.events ? $game_map.events[ex[:event_id]] : nil
          return false unless ev && !ev.instance_variable_get(:@erased)
          trig = ev.trigger
          return false unless trig && trig >= 0 && trig <= 2
          list = ev.list
          return false unless list && list.any? { |cmd| cmd && cmd.code == 201 && cmd.parameters && cmd.parameters[1] == ex[:to] }
        end

        # b) 针对 3 个页内 code==111 门控出口的精确运行时校验
        case ex[:gate]
        when :m028_e001
          # P01 需 Item 37; P02 (S030) 需 S031; P03 (S035) 无 201 已在上方过滤
          return (!$game_switches[30] && $game_party.item_number(37) > 0) ||
                 ($game_switches[30] && $game_switches[31] && !$game_switches[35])
        when :m028_e002
          return $game_party.item_number(37) > 0
        when :m001_e030
          if $game_switches[44]
            a1 = $game_actors ? $game_actors[1] : nil
            return !!(a1 && a1.maxsp < 9000)
          end
        end
        true
      end
    end
  end
end

class Scene_Map
  unless method_defined?(:rb_hints_main)
    alias rb_hints_main main
    def main
      @rb_explore_hints = RB::UI::ExploreHintsOverlay.new
      rb_hints_main
    ensure
      @rb_explore_hints.dispose if @rb_explore_hints
      @rb_explore_hints = nil
    end

    alias rb_hints_update update
    def update
      rb_hints_update
      @rb_explore_hints.update if @rb_explore_hints && $scene == self
    end
  end
end
