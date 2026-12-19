# frozen_string_literal: true
# 《雨血：死镇 Remastered》v0.3.1 标题界面二次艺术重制
# 方案 A（极简东方留白 + 红丝牵引）与方案 C（非对称暗墨与锐利血痕）融合定案
module RB
  module UI
    class TitleMenu
      ITEMS = %w[拔剑 旅程 设置 葬剑].freeze

      X = 434
      Y = 162
      W = 164
      ROW_H = 46
      AUTO_Y = 368
      AUTO_H = 34

      attr_reader :index
      attr_accessor :active, :visible

      def initialize(continue_enabled, auto_available)
        @continue_enabled = !!continue_enabled
        @auto_available = !!auto_available
        @disabled = {}
        @disabled[1] = true unless @continue_enabled
        @index = @continue_enabled ? 1 : 0
        @active = true
        @visible = true
        @auto_hover = false
        @auto_clicked = false
        @last_font = RB.font
        @fade = Anim.enabled? ? 0 : 255

        @sel_y = Anim::SmoothValue.new(Y + @index * ROW_H)

        # 右侧极柔和的非对称水墨烟雾托底（无硬边、无矩形块）
        @backdrop = Sprite.new
        @backdrop.z = 40
        @backdrop.x = 340
        @backdrop.y = 0
        bb = RB::UI::HiRes.bitmap(300, 480)
        unless Assets.blit_fit(bb, 0, 0, 300, 480, "textures/ink_vignette_side.png", 118)
          12.times do |i|
            a = ((i + 1) / 12.0 * 78).round
            bb.fill_rect(i * 8, 0, 8, 480, Theme.with_alpha(Theme::INK_DEEP, a))
          end
          bb.fill_rect(96, 0, 204, 480, Theme.with_alpha(Theme::INK_DEEP, 78))
        end
        @backdrop.bitmap = bb

        # 滑动聚焦层：红丝剑痕牵引（起点 x=306 避让题字，丝滑衔接微印）+ 淡枯笔扫痕
        @sel_sp = Sprite.new
        @sel_sp.z = 60
        @sel_sp.x = 306
        @sel_sp.y = @sel_y.current.round
        sb = RB::UI::HiRes.bitmap(280, 36)
        Assets.blit_fit(sb, 108, 2, 168, 32, "brushes/focus_ink_sweep.png", 142)
        Draw.sword_scar(sb, 0, 17, 114, 3, 228)
        Draw.seal(sb, 110, 11, 14, 235)
        @sel_sp.bitmap = sb

        # 菜单题字与低权重落款层
        @text_sp = Sprite.new
        @text_sp.z = 70
        @text_sp.x = 0
        @text_sp.y = 0
        @text_sp.bitmap = RB::UI::HiRes.bitmap(640, 480)

        redraw_all
        apply_opacity
      end

      def index=(val)
        v = val.to_i % ITEMS.size
        if @index != v
          @index = v
          @sel_y.target = Y + @index * ROW_H
          redraw_all
        end
      end

      def visible=(val)
        @visible = !!val
        apply_opacity
      end

      def disable_item(idx)
        @disabled[idx] = true
        redraw_all
      end

      def auto_clicked?
        res = @auto_clicked
        @auto_clicked = false
        res
      end

      def refresh_theme
        Type.clear_cache
        if @last_font != RB.font
          @last_font = RB.font
        end
        redraw_all
      end

      def update
        if @fade < 255
          @fade = Anim.enabled? ? [@fade + 32, 255].min : 255
        end
        if @sel_y.moving?
          @sel_y.step(0.34, 0.4)
          @sel_sp.y = @sel_y.current.round unless @sel_sp.disposed?
        end

        if @active && @visible
          if Input.repeat?(Input::DOWN)
            play_cursor
            self.index = (@index + 1) % ITEMS.size
          elsif Input.repeat?(Input::UP)
            play_cursor
            self.index = (@index - 1) % ITEMS.size
          end
          update_mouse
        end
        apply_opacity
      end

      def dispose
        [@backdrop, @sel_sp, @text_sp].each do |sp|
          next unless sp && !sp.disposed?
          sp.bitmap.dispose if sp.bitmap && !sp.bitmap.disposed?
          sp.dispose
        end
      end

      private

      def play_cursor
        $game_system.se_play($data_system.cursor_se) if $game_system && $data_system
      end

      def apply_opacity
        v = @visible
        [@backdrop, @sel_sp, @text_sp].each do |sp|
          next if !sp || sp.disposed?
          sp.visible = v
          sp.opacity = @fade
        end
      end

      def update_mouse
        return unless RB.option('Mouse', true) && Input.rb_mouse_in?
        mx, my = Input.mouse_x, Input.mouse_y
        if mx.between?(X - 24, X + W) && my.between?(Y, Y + ITEMS.size * ROW_H - 1)
          row = (my - Y) / ROW_H
          if row.between?(0, ITEMS.size - 1)
            if Input.rb_mouse[2] && row != @index
              play_cursor
              self.index = row
            end
            if RB.mouse_click?
              RB.consume_click
              self.index = row
              Input.rb_emit_c
            end
          end
        end

        if @auto_available
          hover = mx.between?(X - 10, X + W) && my.between?(AUTO_Y, AUTO_Y + AUTO_H)
          if hover != @auto_hover
            @auto_hover = hover
            play_cursor if hover && Input.rb_mouse[2]
            redraw_all
          end
          if hover && RB.mouse_click?
            RB.consume_click
            @auto_clicked = true
          end
        end
      end

      def redraw_all
        b = @text_sp.bitmap
        b.clear

        ITEMS.each_with_index do |main_lbl, i|
          ry = Y + i * ROW_H
          sel = (i == @index)
          dis = @disabled[i]
          ox = sel ? 5 : 0
          main_col = if dis
                       Theme::PAPER_DIM
                     elsif sel && i == 3
                       Theme::VERMILION_TEXT
                     elsif sel
                       Theme::PAPER_BRIGHT
                     else
                       Theme::PAPER_MUTED
                     end
          Type.draw(b, X + ox, ry + 2, 130, 36, main_lbl, 0,
                    size: sel ? 29 : 25, role: :inscription, color: main_col)
        end

        if @auto_available
          Draw.ink_divider(b, X - 4, AUTO_Y - 4, 152, 195)
          lbl_col = @auto_hover ? Theme::PAPER_BRIGHT : Theme::PAPER_MUTED
          key_col = @auto_hover ? Theme::GOLD_TEXT : Theme::GOLD_MUTED
          if @auto_hover
            Assets.blit_fit(b, X - 12, AUTO_Y + 2, 168, 28, "brushes/focus_ink_sweep.png", 145)
          end
          Type.draw(b, X, AUTO_Y + 6, 114, 22, '续行 · 自动存档', 0,
                    size: 14, role: :body, color: lbl_col)
          Type.draw(b, X + 114, AUTO_Y + 7, 36, 20, 'F8', 2,
                    size: 12, role: :num, color: key_col)
        end

        # 右下角极低权重版本落款
        ver = defined?(RB::UI_VERSION) ? "v#{RB::UI_VERSION}" : 'v0.3.1'
        Type.draw(b, 480, 446, 144, 20, ver, 2, size: 11, role: :num, color: Theme.with_alpha(Theme::PAPER_WHITE, 215))
      end
    end
  end
end

class Scene_Title
  def main
    if $BTEST
      battle_test
      return
    end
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

    $game_system = Game_System.new
    @sprite = Sprite.new
    @sprite.z = 10
    @sprite.bitmap = RPG::Cache.title($data_system.title_name)

    @continue_enabled = (0..11).any? { |i| FileTest.exist?("Save/Yuxue1_#{i}.rxdata") }
    auto_ok = defined?(RB::Saves) && RB::Saves.valid?(RB::Saves::AUTO)

    @rain_layer = RB::UI::RainLayer.new(25, 44)
    @command_window = RB::UI::TitleMenu.new(@continue_enabled, auto_ok)

    $game_system.bgm_play($data_system.title_bgm)
    Audio.me_stop
    Audio.bgs_stop
    Graphics.transition(18)

    loop do
      Graphics.update
      Input.update
      update
      break if $scene != self
    end

    Graphics.freeze
    @command_window.dispose if @command_window
    @rain_layer.dispose if @rain_layer
    @sprite.bitmap.dispose if @sprite && @sprite.bitmap && !@sprite.bitmap.disposed?
    @sprite.dispose if @sprite
  end

  def update
    return if defined?(RB::Saves) && RB::Saves.keys(true)
    return unless @command_window
    @rain_layer.update(1.0) if @rain_layer
    @command_window.update
    if @command_window.auto_clicked?
      command_continue_auto
      return
    end
    if Input.trigger?(Input::C)
      case @command_window.index
      when 0 then command_new_game
      when 1 then command_continue
      when 2 then command_settings
      when 3 then command_shutdown
      end
    end
  end

  def command_settings
    $game_system.se_play($data_system.decision_se)
    @command_window.active = false
    @command_window.visible = false
    if defined?(RB::UI::SettingsOverlay)
      RB::UI::SettingsOverlay.new(24000).run
    else
      RB::UI::QuickSettingsModal.new(24000).run
    end
    @command_window.visible = true
    @command_window.refresh_theme
    @command_window.active = true
  end

  def command_continue_auto
    unless defined?(RB::Saves) && RB::Saves.valid?(RB::Saves::AUTO)
      $game_system.se_play($data_system.buzzer_se)
      return
    end
    $game_system.se_play($data_system.decision_se)
    if RB::Saves.restore(RB::Saves::AUTO)
      RB.toast("已读取自动存档")
    else
      $game_system.se_play($data_system.buzzer_se)
      RB.toast("自动存档读取失败")
    end
  end
end
