# frozen_string_literal: true
# 《雨血：死镇 Remastered》通用水墨 UI 组件库与主题窗口接管
module RB
  module UI
    module Draw
      # 绘制水墨面板：外影 + 微渐变墨底 + 青灰细框 + 内暗线 + 克制暗金角标 + 可选朱砂点缀
      def self.panel(bmp, x, y, w, h, bg: Theme::INK_PANEL, border: Theme::ASH_BORDER,
                     corners: true, accent: :none, shadow: true)
        return if w < 4 || h < 4
        if shadow
          bmp.fill_rect(x + 1, y + h, w, 1, Theme::SHADOW)
          bmp.fill_rect(x + w, y + 1, 1, h, Theme::SHADOW)
        end
        # 微纵深墨底：上半略透，下半略沉
        top_bg = Theme.with_alpha(bg, [bg.alpha - 8, 120].max)
        mid = h / 2
        bmp.fill_rect(x + 1, y + 1, w - 2, mid, top_bg)
        bmp.fill_rect(x + 1, y + 1 + mid, w - 2, h - 2 - mid, bg)
        # 内收细墨线，增强宣纸/木框层次
        if w > 8 && h > 8
          bmp.fill_rect(x + 2, y + 2, w - 4, 1, Theme::INK_INNER)
          bmp.fill_rect(x + 2, y + h - 3, w - 4, 1, Theme::INK_INNER)
        end
        # 1px 青灰外框
        bmp.fill_rect(x, y, w, 1, border)
        bmp.fill_rect(x, y + h - 1, w, 1, border)
        bmp.fill_rect(x, y, 1, h, border)
        bmp.fill_rect(x + w - 1, y, 1, h, border)
        # 克制 5px 暗金角标
        if corners && w >= 16 && h >= 16
          c = Theme::GOLD_CORNER
          l = Theme::CORNER_L
          bmp.fill_rect(x, y, l, 1, c); bmp.fill_rect(x, y, 1, l, c)
          bmp.fill_rect(x + w - l, y, l, 1, c); bmp.fill_rect(x + w - 1, y, 1, l, c)
          bmp.fill_rect(x, y + h - 1, l, 1, c); bmp.fill_rect(x, y + h - l, 1, l, c)
          bmp.fill_rect(x + w - l, y + h - 1, l, 1, c); bmp.fill_rect(x + w - 1, y + h - l, 1, l, c)
        end
        case accent
        when :left
          bmp.fill_rect(x, y + 4, 2, [h - 8, 2].max, Theme::VERMILION_DARK)
        when :top
          bmp.fill_rect(x + 4, y, [w - 8, 2].max, 2, Theme::VERMILION_DARK)
        end
      end

      def self.divider(bmp, x, y, w, accent_w: 28)
        return if w <= 0
        bmp.fill_rect(x, y, w, 1, Theme::ASH_LINE)
        aw = [accent_w, w].min
        bmp.fill_rect(x, y, aw, 1, Theme::VERMILION_DARK) if aw > 0
      end

      # 朱砂水墨晕染选中背景：左实体印记条 + 自左向右 24 段丝滑渐隐水墨晕染
      def self.selection_wash(bmp, x, y, w, h, accent: true)
        return if w < 8 || h < 4
        steps = 24
        sw = [(w * 0.90 / steps).ceil, 1].max
        steps.times do |i|
          sx = x + i * sw
          break if sx >= x + w
          cw = [sw, x + w - sx].min
          alpha = (96 * (1.0 - i.to_f / steps) ** 1.35).round
          bmp.fill_rect(sx, y, cw, h, Theme.with_alpha(Theme::VERMILION_DARK, alpha))
        end
        bmp.fill_rect(x, y, [w * 3 / 4, 8].max, 1, Theme::GOLD_LINE)
        bmp.fill_rect(x, y + h - 1, [w * 3 / 4, 8].max, 1, Theme::GOLD_LINE)
        if accent
          bmp.fill_rect(x, y + 2, 3, [h - 4, 2].max, Theme::VERMILION)
          bmp.fill_rect(x + 3, y + 2, 1, [h - 4, 2].max, Theme::VERMILION_BRIGHT)
        end
      end

      # 生命条 / 杀气条：墨黑凹槽 + 受击残影 + 三段垂直明暗渐变 + 亮端线
      def self.bar(bmp, x, y, w, h, ratio, trail_ratio: nil, style: :hp)
        return if w < 8 || h < 5
        r = ratio.to_f.clamp(0.0, 1.0)
        bmp.fill_rect(x + 1, y + h, w - 1, 1, Theme::SHADOW)
        bmp.fill_rect(x, y, w, h, Theme::ASH_BORDER)
        bmp.fill_rect(x + 1, y + 1, w - 2, h - 2, Theme::INK_GROOVE)
        iw = w - 4
        ih = h - 4
        return if iw <= 0 || ih <= 0
        if trail_ratio && trail_ratio > r
          tw = (iw * trail_ratio.to_f.clamp(0.0, 1.0)).round.clamp(0, iw)
          tc = (style == :sp ? Theme::SP_TRAIL : Theme::HP_TRAIL)
          bmp.fill_rect(x + 2, y + 2, tw, ih, tc) if tw > 0
        end
        fw = r > 0 ? (iw * r).round.clamp(1, iw) : 0
        fw = iw - 1 if r < 1.0 && fw == iw && iw > 1
        return if fw <= 0
        hi, mid, lo = if style == :sp
                        [Theme::SP_HI, Theme::SP_MID, Theme::SP_LO]
                      else
                        [Theme::HP_HI, Theme::HP_MID, Theme::HP_LO]
                      end
        bmp.fill_rect(x + 2, y + 2, fw, 1, hi)
        mid_h = [ih / 2, 1].max
        bmp.fill_rect(x + 2, y + 3, fw, mid_h, mid) if ih >= 2
        lo_y = y + 3 + mid_h
        lo_h = (y + 2 + ih) - lo_y
        bmp.fill_rect(x + 2, lo_y, fw, lo_h, lo) if lo_h > 0
        if fw > 1 && fw < iw
          tip = style == :sp ? Theme::PAPER_BRIGHT : Theme::VERMILION_BRIGHT
          bmp.fill_rect(x + 1 + fw, y + 2, 1, ih, tip)
        end
      end

      # 统一人物头像框
      def self.portrait_frame(bmp, x, y, w, h, head_bmp, src_rect: nil)
        panel(bmp, x, y, w, h, bg: Theme::INK_DARK, border: Theme::ASH_BORDER, corners: true, shadow: true)
        if head_bmp && !head_bmp.disposed?
          sr = src_rect || Rect.new(0, 0, head_bmp.width, head_bmp.height)
          dst = Rect.new(x + 2, y + 2, w - 4, h - 4)
          bmp.stretch_blt(dst, head_bmp, sr)
        end
        bmp.fill_rect(x + 2, y + h - 3, w - 4, 2, Theme::VERMILION_DARK)
      end

      # 按键徽标 + 说明，返回总占用宽度
      def self.key_hint(bmp, x, y, key, label, size: Type::SUB)
        kw = [Type.measure(bmp, key, size: Type::MICRO).width + 10, 22].max
        kh = 18
        bmp.fill_rect(x, y, kw, kh, Theme::ASH_BORDER)
        bmp.fill_rect(x + 1, y + 1, kw - 2, kh - 2, Theme::INK_DARK)
        Type.draw(bmp, x, y, kw, kh, key, 1, size: Type::MICRO, color: Theme::GOLD_MUTED, shadow: false)
        lw = Type.measure(bmp, label, size: size).width + 6
        Type.draw(bmp, x + kw + 5, y - 1, lw, 20, label, 0, size: size, color: Theme::PAPER_MUTED)
        kw + 5 + lw
      end

      def self.badge(bmp, x, y, text, active: false, color: nil)
        tw = Type.measure(bmp, text, size: Type::MICRO).width + 12
        bh = 18
        bg = active ? Theme::VERMILION_DARK : Theme::INK_DARK
        bd = active ? Theme::VERMILION : Theme::ASH_BORDER
        fg = color || (active ? Theme::PAPER_BRIGHT : Theme::PAPER_MUTED)
        bmp.fill_rect(x, y, tw, bh, bd)
        bmp.fill_rect(x + 1, y + 1, tw - 2, bh - 2, bg)
        Type.draw(bmp, x, y, tw, bh, text, 1, size: Type::MICRO, color: fg)
        tw
      end
    end

    # 按需缓存面板精灵：仅在几何或样式键变更时重绘，销毁时自动释放 Bitmap
    class PanelSprite
      attr_reader :sprite

      def initialize(z = 2000, viewport = nil)
        @sprite = viewport ? Sprite.new(viewport) : Sprite.new
        @sprite.z = z
        @sprite.visible = false
        @key = nil
      end

      def set(x, y, w, h, bg: Theme::INK_PANEL, border: Theme::ASH_BORDER,
              corners: true, accent: :none, shadow: true)
        @sprite.x = x
        @sprite.y = y
        key = [w, h, bg.red, bg.green, bg.blue, bg.alpha, border.red, border.alpha, corners, accent, shadow]
        if @key != key || !@sprite.bitmap || @sprite.bitmap.disposed?
          @key = key
          bw = w + (shadow ? 1 : 0)
          bh = h + (shadow ? 1 : 0)
          if !@sprite.bitmap || @sprite.bitmap.disposed? || @sprite.bitmap.width != bw || @sprite.bitmap.height != bh
            @sprite.bitmap.dispose if @sprite.bitmap && !@sprite.bitmap.disposed?
            @sprite.bitmap = Bitmap.new([bw, 4].max, [bh, 4].max)
          else
            @sprite.bitmap.clear
          end
          Draw.panel(@sprite.bitmap, 0, 0, w, h, bg: bg, border: border,
                     corners: corners, accent: accent, shadow: shadow)
        end
        @sprite.visible = true
      end

      def opacity=(v)
        @sprite.opacity = v unless @sprite.disposed?
      end

      def opacity
        @sprite.disposed? ? 0 : @sprite.opacity
      end

      def visible=(v)
        @sprite.visible = v unless @sprite.disposed?
      end

      def visible
        !@sprite.disposed? && @sprite.visible
      end

      def z=(v)
        @sprite.z = v unless @sprite.disposed?
      end

      def dispose
        return if !@sprite || @sprite.disposed?
        @sprite.bitmap.dispose if @sprite.bitmap && !@sprite.bitmap.disposed?
        @sprite.dispose
      end

      def disposed?
        !@sprite || @sprite.disposed?
      end
    end

    # 克制斜雨丝动态层（仅共享一张 3x26 位图，每帧零重绘）
    class RainLayer
      COUNT = 16

      def initialize(z = 25, max_opacity = 58)
        @max_op = max_opacity
        @bmp = Bitmap.new(3, 28)
        28.times do |i|
          dx = 2 - (i * 2 / 27.0).round
          a = (Math.sin(i * Math::PI / 27.0) * 195).round
          @bmp.fill_rect(dx, i, 1, 1, Color.new(196, 206, 208, a))
        end
        @drops = Array.new(COUNT) do |i|
          sp = Sprite.new
          sp.bitmap = @bmp
          sp.z = z
          sp.x = (i * 43 + 17) % 640
          sp.y = (i * 67 + 29) % 480
          sp.opacity = (max_opacity * (0.45 + 0.55 * ((i % 4) / 3.0))).round
          [sp, 5.5 + (i % 3) * 1.4, (i % 4)]
        end
      end

      def update(alpha_scale = 1.0)
        anim = Anim.enabled?
        @drops.each do |entry|
          sp, vy, tier = entry
          next if sp.disposed?
          if anim
            sp.y += vy
            sp.x -= vy * 0.14
            if sp.y > 480
              sp.y = -30 - rand(40)
              sp.x = rand(660)
            end
            sp.x += 660 if sp.x < -10
          end
          base = @max_op * (0.45 + 0.55 * (tier / 3.0))
          sp.opacity = (base * alpha_scale).round.clamp(0, 255)
        end
      end

      def dispose
        @drops.each { |sp, *| sp.dispose if sp && !sp.disposed? }
        @drops.clear
        @bmp.dispose if @bmp && !@bmp.disposed?
        @bmp = nil
      end
    end

    # 通用确认/取消水墨弹窗
    class ModalConfirm
      def initialize(title, message, confirm_label = "确认", cancel_label = "取消", z = 26000)
        @title = title
        @message = message
        @labels = [confirm_label, cancel_label]
        @index = 1
        @result = nil
        @dim = Sprite.new
        @dim.z = z
        @dim.bitmap = Bitmap.new(640, 480)
        @dim.bitmap.fill_rect(0, 0, 640, 480, Theme::INK_OVERLAY)

        @w = 340
        @h = 154
        @x = (640 - @w) / 2
        @y = (480 - @h) / 2
        @box = Sprite.new
        @box.z = z + 1
        @box.x = @x
        @box.y = @y
        @box.bitmap = Bitmap.new(@w, @h)
        redraw
      end

      def run
        loop do
          Graphics.update
          Input.update
          update
          return @result unless @result.nil?
        end
      ensure
        dispose
      end

      def update
        if Input.trigger?(Input::LEFT) || Input.trigger?(Input::UP)
          play_cursor; @index = 0; redraw
        elsif Input.trigger?(Input::RIGHT) || Input.trigger?(Input::DOWN)
          play_cursor; @index = 1; redraw
        elsif Input.trigger?(Input::B)
          $game_system.se_play($data_system.cancel_se) if $game_system && $data_system
          @result = false
        elsif Input.trigger?(Input::C)
          decide(@index == 0)
        elsif RB.option('Mouse', true) && Input.rb_mouse_in?
          mx, my = Input.mouse_x - @x, Input.mouse_y - @y
          2.times do |i|
            bx = 44 + i * 136
            by = @h - 46
            if mx.between?(bx, bx + 116) && my.between?(by, by + 30)
              if @index != i && Input.rb_mouse[2]
                play_cursor; @index = i; redraw
              end
              if RB.mouse_click?
                RB.consume_click
                decide(i == 0)
              end
            end
          end
        end
      end

      def dispose
        [@box, @dim].each do |sp|
          next unless sp && !sp.disposed?
          sp.bitmap.dispose if sp.bitmap && !sp.bitmap.disposed?
          sp.dispose
        end
      end

      private

      def play_cursor
        $game_system.se_play($data_system.cursor_se) if $game_system && $data_system
      end

      def decide(ok)
        if ok
          $game_system.se_play($data_system.decision_se) if $game_system && $data_system
        else
          $game_system.se_play($data_system.cancel_se) if $game_system && $data_system
        end
        @result = ok
      end

      def redraw
        b = @box.bitmap
        b.clear
        Draw.panel(b, 0, 0, @w, @h, bg: Theme::INK_PANEL_SOLID, border: Theme::ASH_BORDER, corners: true, accent: :top)
        Type.draw(b, 20, 14, @w - 40, 26, @title, 0, size: Type::TITLE, color: Theme::PAPER_BRIGHT, bold: true)
        Draw.divider(b, 20, 44, @w - 40, accent_w: 36)
        Type.draw(b, 22, 56, @w - 44, 42, @message, 0, size: Type::UI, color: Theme::PAPER_WHITE)
        2.times do |i|
          bx = 44 + i * 136
          by = @h - 46
          sel = (@index == i)
          Draw.panel(b, bx, by, 116, 30,
                     bg: sel ? Theme::VERMILION_DARK : Theme::INK_DARK,
                     border: sel ? Theme::VERMILION : Theme::ASH_BORDER,
                     corners: false, shadow: false)
          Type.draw(b, bx, by, 116, 30, @labels[i], 1,
                    size: Type::UI, color: sel ? Theme::PAPER_BRIGHT : Theme::PAPER_MUTED)
        end
      end
    end

    # 标题入口与游戏内复用的精简水墨设置面板（即时生效并写回 Rainblood.ini）
    class QuickSettingsModal
      SCREENS = %w[auto 1 2 3 full].freeze
      SCREEN_NAMES = { 'auto' => '自动等比', '1' => '1× (640×480)', '2' => '2× (1280×960)', '3' => '3× (1920×1440)', 'full' => '全屏等比' }.freeze
      TEXT_SPEEDS = { '0' => '瞬间显现', '1' => '疾速逐字', '2' => '缓叙逐字' }.freeze

      ITEMS = [
        [:screen, '显示模式'],
        [:font,   '界面字体'],
        [:bgm,    '音乐音量'],
        [:se,     '音效音量'],
        [:bspd,   '战斗倍速'],
        [:tspd,   '对白速度'],
        [:auto,   '切换地图自动存档'],
        [:run,    '默认奔跑'],
        [:mouse,  '鼠标操作'],
        [:anim,   '界面动效'],
        [:close,  '保存并关闭']
      ].freeze

      def initialize(z = 24000)
        @index = 0
        @done = false
        @dim = Sprite.new
        @dim.z = z
        @dim.bitmap = Bitmap.new(640, 480)
        @dim.bitmap.fill_rect(0, 0, 640, 480, Theme::INK_OVERLAY)
        @w, @h = 468, 392
        @x, @y = (640 - @w) / 2, (480 - @h) / 2
        @sp = Sprite.new
        @sp.z = z + 1
        @sp.x, @sp.y = @x, @y
        @sp.bitmap = Bitmap.new(@w, @h)
        redraw
      end

      def run
        loop do
          Graphics.update
          Input.update
          update
          break if @done
        end
      ensure
        dispose
      end

      def update
        if Input.repeat?(Input::UP)
          play_cursor; @index = (@index - 1) % ITEMS.size; redraw
        elsif Input.repeat?(Input::DOWN)
          play_cursor; @index = (@index + 1) % ITEMS.size; redraw
        elsif Input.repeat?(Input::LEFT)
          adjust(@index, -1)
        elsif Input.repeat?(Input::RIGHT)
          adjust(@index, 1)
        elsif Input.trigger?(Input::C)
          if ITEMS[@index][0] == :close
            close_modal
          else
            adjust(@index, 1)
          end
        elsif Input.trigger?(Input::B)
          close_modal
        elsif RB.option('Mouse', true) && Input.rb_mouse_in?
          mx, my = Input.mouse_x - @x, Input.mouse_y - @y
          row = (my - 58) / 26
          if mx.between?(20, @w - 20) && row.between?(0, ITEMS.size - 1)
            if @index != row && Input.rb_mouse[2]
              play_cursor; @index = row; redraw
            end
            if RB.mouse_click?
              RB.consume_click
              if ITEMS[row][0] == :close
                close_modal
              else
                dir = mx < @w - 110 ? -1 : 1
                dir = 1 if mx < 220
                @index = row
                adjust(row, dir)
              end
            end
          elsif RB.mouse_click? && (!mx.between?(0, @w) || !my.between?(0, @h))
            RB.consume_click
            close_modal
          end
        end
      end

      def dispose
        [@sp, @dim].each do |sp|
          next unless sp && !sp.disposed?
          sp.bitmap.dispose if sp.bitmap && !sp.bitmap.disposed?
          sp.dispose
        end
      end

      private

      def play_cursor
        $game_system.se_play($data_system.cursor_se) if $game_system && $data_system
      end

      def close_modal
        RB.save_settings
        RB::FX.reload if defined?(RB::FX) && RB::FX.respond_to?(:reload)
        $game_system.se_play($data_system.decision_se) if $game_system && $data_system
        @done = true
      end

      def adjust(idx, dir)
        key = ITEMS[idx][0]
        case key
        when :screen
          cur = RB.setting('Screen', 'auto')
          pos = SCREENS.index(cur) || 0
          nxt = SCREENS[(pos + dir) % SCREENS.size]
          RB.set_setting('Screen', nxt)
          RB.screen if RB.respond_to?(:screen)
        when :font
          nxt = RB.setting('Font', 'kaiti') == 'kaiti' ? 'hei' : 'kaiti'
          RB.set_setting('Font', nxt)
        when :bgm
          v = (RB.setting('BGM', '80').to_i + dir * 10).clamp(0, 100)
          RB.set_setting('BGM', v.to_s)
          RB::FX.reload if defined?(RB::FX)
          $game_system.bgm_play($game_system.playing_bgm) if $game_system && $game_system.playing_bgm
        when :se
          v = (RB.setting('SE', '90').to_i + dir * 10).clamp(0, 100)
          RB.set_setting('SE', v.to_s)
          RB::FX.reload if defined?(RB::FX)
        when :bspd
          v = ((RB.setting('BattleSpeed', '1').to_i - 1 + dir) % 3) + 1
          RB.set_setting('BattleSpeed', v.to_s)
          RB::FX.speed = v if defined?(RB::FX)
        when :tspd
          v = (RB.setting('TextSpeed', '0').to_i + dir) % 3
          RB.set_setting('TextSpeed', v.to_s)
        when :auto
          RB.set_setting('AutoSave', RB.option('AutoSave', true) ? '0' : '1')
        when :run
          RB.set_setting('AlwaysRun', RB.option('AlwaysRun', false) ? '0' : '1')
        when :mouse
          nv = RB.option('Mouse', true) ? '0' : '1'
          RB.set_setting('Mouse', nv)
          Graphics.show_cursor = (nv == '1')
        when :anim
          RB.set_setting('UIAnim', RB.option('UIAnim', true) ? '0' : '1')
        end
        play_cursor
        redraw
      end

      def value_label(key)
        case key
        when :screen then SCREEN_NAMES[RB.setting('Screen', 'auto')] || '自动等比'
        when :font   then RB.setting('Font', 'kaiti') == 'hei' ? '黑体' : '楷体'
        when :bgm    then "#{RB.setting('BGM', '80').to_i}%"
        when :se     then "#{RB.setting('SE', '90').to_i}%"
        when :bspd   then "#{RB.setting('BattleSpeed', '1').to_i}×"
        when :tspd   then TEXT_SPEEDS[RB.setting('TextSpeed', '0')] || '瞬间显现'
        when :auto   then RB.option('AutoSave', true) ? '开启' : '关闭'
        when :run    then RB.option('AlwaysRun', false) ? '开启' : '关闭'
        when :mouse  then RB.option('Mouse', true) ? '开启' : '关闭'
        when :anim   then RB.option('UIAnim', true) ? '开启' : '关闭'
        else ''
        end
      end

      def redraw
        b = @sp.bitmap
        b.clear
        Draw.panel(b, 0, 0, @w, @h, bg: Theme::INK_PANEL_SOLID, border: Theme::ASH_BORDER, corners: true, accent: :top)
        Type.draw(b, 24, 14, 240, 26, '游戏设置', 0, size: Type::TITLE, color: Theme::PAPER_BRIGHT, bold: true)
        Type.draw(b, 240, 18, @w - 264, 20, '与启动器共用配置', 2, size: Type::MICRO, color: Theme::PAPER_DIM)
        Draw.divider(b, 24, 46, @w - 48, accent_w: 36)
        ITEMS.each_with_index do |(key, label), i|
          ry = 58 + i * 26
          sel = (@index == i)
          Draw.selection_wash(b, 22, ry, @w - 44, 24) if sel
          if key == :close
            Draw.divider(b, 24, ry - 4, @w - 48, accent_w: 0)
            Type.draw(b, 24, ry + 2, @w - 48, 22, label, 1, size: Type::UI,
                      color: sel ? Theme::PAPER_BRIGHT : Theme::GOLD_MUTED, bold: sel)
          else
            Type.draw(b, 34, ry + 1, 210, 22, label, 0, size: Type::UI,
                      color: sel ? Theme::PAPER_BRIGHT : Theme::PAPER_WHITE)
            val = value_label(key)
            val_text = sel ? "<  #{val}  >" : val
            Type.draw(b, 250, ry + 1, @w - 280, 22, val_text, 2, size: Type::UI,
                      color: sel ? Theme::GOLD_MUTED : Theme::PAPER_MUTED)
          end
        end
        Draw.divider(b, 24, @h - 36, @w - 48, accent_w: 24)
        x = 24
        x += Draw.key_hint(b, x, @h - 27, '↑↓', '选择') + 12
        x += Draw.key_hint(b, x, @h - 27, '←→', '调整') + 12
        Draw.key_hint(b, x, @h - 27, 'Esc', '保存返回')
      end
    end
  end
end

# 统一所有原生 Window 派生类的主题色系，避免旧版高饱和蓝/黄/红残留
class Window_Base
  def normal_color; RB::UI::Theme::PAPER_WHITE; end
  def disabled_color; RB::UI::Theme::PAPER_DIM; end
  def system_color; RB::UI::Theme::GOLD_MUTED; end
  def crisis_color; RB::UI::Theme::CRISIS_AMBER; end
  def knockout_color; RB::UI::Theme::VERMILION_BRIGHT; end
  def text_color(n); RB::UI::Theme.text_color(n); end
end
