# frozen_string_literal: true
# 《雨血：死镇 Remastered》v0.3 标题界面重制
module RB
  module UI
    class TitleMenu
      ITEMS = [
        ['拔剑', '新的旅程'],
        ['旅程', '继续游戏'],
        ['设置', '游戏设置'],
        ['葬剑', '退出游戏']
      ].freeze

      X = 368
      Y = 148
      W = 236
      ROW_H = 44
      AUTO_Y = 342
      AUTO_H = 44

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

        # 右侧微弱水墨压暗留白带
        @backdrop = Sprite.new
        @backdrop.z = 40
        @backdrop.x = 340
        @backdrop.y = 0
        bb = Bitmap.new(300, 480)
        8.times do |i|
          a = ((i + 1) / 8.0 * 96).round
          bb.fill_rect(i * 6, 0, 6, 480, Theme.with_alpha(Theme::INK_BLACK, a))
        end
        bb.fill_rect(48, 0, 252, 480, Theme.with_alpha(Theme::INK_BLACK, 96))
        @backdrop.bitmap = bb

        # 滑动朱砂水墨晕染选区
        @sel_sp = Sprite.new
        @sel_sp.z = 60
        @sel_sp.x = X
        @sel_sp.y = @sel_y.current.round
        sb = Bitmap.new(W, ROW_H - 4)
        Draw.selection_wash(sb, 0, 0, W, ROW_H - 4, accent: true)
        @sel_sp.bitmap = sb

        # 菜单文字与结构层
        @text_sp = Sprite.new
        @text_sp.z = 70
        @text_sp.x = 0
        @text_sp.y = 0
        @text_sp.bitmap = Bitmap.new(640, 480)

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
        if @last_font != RB.font
          @last_font = RB.font
          redraw_all
        end
      end

      def update
        refresh_theme
        if @fade < 255
          @fade = Anim.enabled? ? [@fade + 32, 255].min : 255
        end
        if @sel_y.moving?
          @sel_y.step(0.35, 0.4)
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
        if mx.between?(X, X + W) && my.between?(Y, Y + ITEMS.size * ROW_H - 1)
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
          hover = mx.between?(X, X + W) && my.between?(AUTO_Y, AUTO_Y + AUTO_H)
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
        # 左侧青灰骨线
        b.fill_rect(X - 6, Y + 4, 1, ITEMS.size * ROW_H - 12, Theme::ASH_LINE)
        b.fill_rect(X - 6, Y + 4, 1, 20, Theme::VERMILION_DARK)

        ITEMS.each_with_index do |(main_lbl, sub_lbl), i|
          ry = Y + i * ROW_H
          sel = (i == @index)
          dis = @disabled[i]
          ox = sel ? 4 : 0
          main_col = if dis
                       Theme::PAPER_DIM
                     elsif sel
                       Theme::PAPER_BRIGHT
                     else
                       Theme::PAPER_WHITE
                     end
          sub_col = if dis
                      Theme::PAPER_DIM
                    elsif sel
                      Theme::GOLD_MUTED
                    else
                      Theme::PAPER_MUTED
                    end
          Type.draw(b, X + 14 + ox, ry + 5, 84, 30, main_lbl, 0,
                    size: Type::TITLE_LG, color: main_col, bold: sel)
          b.fill_rect(X + 94 + ox, ry + 18, 12, 1, sel ? Theme::VERMILION : Theme::ASH_LINE)
          Type.draw(b, X + 114 + ox, ry + 10, 112, 22, sub_lbl, 0,
                    size: Type::SUB, color: sub_col)
        end

        if @auto_available
          bg = @auto_hover ? Theme::INK_PANEL_SOLID : Theme::INK_PANEL_SOFT
          bd = @auto_hover ? Theme::VERMILION : Theme::ASH_BORDER
          Draw.panel(b, X, AUTO_Y, W, AUTO_H, bg: bg, border: bd, corners: true, accent: :left)
          Type.draw(b, X + 14, AUTO_Y + 5, 148, 20, '续行 · 自动存档', 0,
                    size: Type::UI, color: @auto_hover ? Theme::PAPER_BRIGHT : Theme::PAPER_WHITE, bold: @auto_hover)
          Type.draw(b, X + 14, AUTO_Y + 23, 160, 16, '点击或双按 F8 快速继续', 0,
                    size: Type::MICRO, color: Theme::PAPER_MUTED)
          Draw.badge(b, X + W - 40, AUTO_Y + 13, 'F8', active: @auto_hover, color: Theme::GOLD_MUTED)
        end

        # 右下角克制版本徽标与微提示
        ver = defined?(RB::UI_VERSION) ? "v#{RB::UI_VERSION}" : 'v0.3'
        Type.draw(b, 356, 448, 268, 20, "#{ver}  ·  水墨重制版", 2, size: Type::MICRO, color: Theme::PAPER_DIM)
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

    @rain_layer = RB::UI::RainLayer.new(25, 46)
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
    RB::UI::QuickSettingsModal.new(24000).run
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
