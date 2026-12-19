# frozen_string_literal: true
# 《雨血：死镇 Remastered》v0.4.2 右上角剧情提示微标 (StoryHintOverlay)
# 三模式：immersion（沉浸隐藏） / brief（默认：变化时短显后淡出） / persistent（常驻已确认方向）
# 剧情对白 / 过场演出 / 战斗 / 阅读书籍 / 菜单 / 存档读档 / 画面切换 自动隐藏

module RB
  module UI
    class StoryHintOverlay
      def initialize
        @sp = Sprite.new
        @sp.z = 2400
        @sp.visible = false
        @last_sig = nil
      end

      def dispose
        return unless @sp && !@sp.disposed?
        @sp.bitmap.dispose if @sp.bitmap && !@sp.bitmap.disposed?
        @sp.dispose
        @sp = nil
      end

      def update
        return unless @sp && !@sp.disposed?
        res = defined?(RB::HintManager) ? RB::HintManager.tick : nil
        unless res && res[:hint] && res[:alpha] > 0
          @sp.visible = false
          return
        end

        # 若右上角当前有更紧要的 Notify 飘字，自动下移避让（绝不重叠！）
        top_offset = 0
        if defined?(RB::UI::Notify)
          act = RB::UI::Notify.snapshot[:active]
          top_offset = act.size * 38 if act && !act.empty?
        end

        text = res[:hint][:text].to_s
        sig = [text, RB.font, Type.font_size_mode]
        if @last_sig != sig || !@sp.bitmap || @sp.bitmap.disposed?
          @last_sig = sig
          probe = Bitmap.new(8, 8)
          tw = Type.measure(probe, text, size: 13, role: :hint).width
          probe.dispose
          w = [tw + 30, 260].min.clamp(92, 260)
          h = 26
          @sp.bitmap.dispose if @sp.bitmap && !@sp.bitmap.disposed?
          @sp.bitmap = RB::UI::HiRes.bitmap(w, h)
          b = @sp.bitmap
          t = Theme
          Draw.ink_wash(b, 0, 0, w, h, alpha: 210, accent: :none, torn: true)
          Draw.fade_edges(b, 8, 4)
          b.fill_rect(10, 9, 4, 8, t::GOLD_MUTED)
          Type.draw(b, 20, 4, w - 28, 18, text, 0, size: 13, role: :hint, color: t::PAPER_WHITE)
        end

        @sp.x = 640 - @sp.bitmap.width - 12
        @sp.y = 12 + top_offset
        @sp.opacity = res[:alpha]
        @sp.visible = true
      end
    end
  end
end

class Scene_Map
  unless method_defined?(:rb_story_hint_main)
    alias rb_story_hint_main main
    def main
      @rb_story_hint = RB::UI::StoryHintOverlay.new
      rb_story_hint_main
    ensure
      @rb_story_hint.dispose if @rb_story_hint
      @rb_story_hint = nil
    end

    alias rb_story_hint_update update
    def update
      rb_story_hint_update
      @rb_story_hint.update if @rb_story_hint && $scene == self
    end
  end
end
