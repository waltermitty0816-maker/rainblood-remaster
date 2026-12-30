# frozen_string_literal: true
# 《雨血：死镇 Remastered》v0.4.2 游戏内设置浮层
# 4 页签体系：画面与文字 / 对白与提示 / 音频与操作 / 按键映射；
# 移除旧字体族切换器（全游戏统一霞鹜文楷），与 Rainblood.ini 双向无损同步

module RB
  module UI
    class SettingsOverlay
      TABS = ['画面', '对白提示', '音频操作', '按键'].freeze
      SCREENS = %w[auto 1 2 3 full].freeze
      SCREEN_NAMES = { 'auto' => '自动等比', '1' => '1× (640×480)', '2' => '2× (1280×960)', '3' => '3× (1920×1440)', 'full' => '全屏等比' }.freeze
      FSIZES = %w[small standard large].freeze
      FSIZE_NAMES = { 'small' => '小 (0.90×)', 'standard' => '标准', 'large' => '大 (1.11×)' }.freeze
      DLAYOUTS = %w[smart compact bottom].freeze
      DLAYOUT_NAMES = { 'smart' => '智能气泡', 'compact' => '紧凑气泡', 'bottom' => '底部对白栏' }.freeze
      PSIZES = %w[small standard large].freeze
      PSIZE_NAMES = { 'small' => '小', 'standard' => '标准', 'large' => '大' }.freeze
      HMODES = %w[immersion brief persistent].freeze
      HMODE_NAMES = { 'immersion' => '沉浸模式', 'brief' => '简洁模式', 'persistent' => '常驻模式' }.freeze
      USTYLES = %w[immersive original silent].freeze
      USTYLE_NAMES = { 'immersive' => '沉浸音效', 'original' => '原版音效', 'silent' => '静默 UI' }.freeze
      TEXT_SPEEDS = { '0' => '瞬间显现', '1' => '疾速逐字', '2' => '缓叙逐字' }.freeze
      SHAKE_LEVELS = %w[100 50 0].freeze
      SHAKE_NAMES = { '100' => '强 (100%)', '50' => '柔 (50%)', '0' => '关闭' }.freeze
      ENV_LEVELS = %w[high low off].freeze
      ENV_NAMES = { 'high' => '完整细节', 'low' => '轻量省能', 'off' => '关闭' }.freeze

      TAB_ITEMS = [
        [
          [:screen,   '窗口 / 缩放'],
          [:fsize,    '字体大小'],
          [:anim,     'UI 动效'],
          [:shake,    '画面震动强度'],
          [:envfx,    '环境特效强度'],
          [:run,      '默认奔跑'],
          [:mouse,    '鼠标操作']
        ],
        [
          [:dlayout,  '对白布局'],
          [:psize,    '头像尺寸'],
          [:dalpha,   '对白底色透明度'],
          [:tspd,     '对白速度'],
          [:adlg,     '自动播放对白'],
          [:hmode,    '剧情提示模式']
        ],
        [
          [:bgm,      '音乐音量'],
          [:bgs,      '环境音量'],
          [:bse,      '战斗音量'],
          [:use,      'UI 音量'],
          [:ustyle,   'UI 音效风格'],
          [:bspd,     '默认战斗倍速'],
          [:dauto,    '默认自动战斗'],
          [:asave,    '切换地图自动存档']
        ],
        [
          [:key_up,    '上移按键'],
          [:key_down,  '下移按键'],
          [:key_left,  '左移按键'],
          [:key_right, '右移按键'],
          [:key_act,   '确认 / 交互键'],
          [:reset,     '恢复全部默认设置']
        ]
      ].freeze

      DEFAULTS = {
        'Screen' => 'auto', 'BattleSpeed' => '1', 'AutoSave' => '1', 'AlwaysRun' => '0',
        'MoveKeys' => 'WSAD', 'ActionKey' => 'E', 'BGM' => '80', 'SE' => '90',
        'BGSVol' => '85', 'BattleSEVol' => '100', 'UISeVol' => '90', 'UISeStyle' => 'immersive',
        'FontSize' => 'standard', 'DialogueLayout' => 'smart', 'PortraitSize' => 'standard',
        'DialogueAlpha' => '75', 'StoryHintMode' => 'brief', 'Mouse' => '1',
        'UIAnim' => '1', 'TextSpeed' => '0', 'AutoDialogue' => '0',
        'DefaultAutoBattle' => '0', 'ShakeStrength' => '100', 'EnvFx' => 'high'
      }.freeze

      KEY_BIND_MAP = { key_up: 0, key_down: 1, key_left: 2, key_right: 3, key_act: 4 }.freeze
      FORBID_KEYS = 'CXZQ'.freeze

      def initialize(z = 24000)
        @tab = 0
        @index = 0
        @pending_key = nil
        @done = false

        @dim = Sprite.new
        @dim.z = z
        @dim.bitmap = Bitmap.new(640, 480)
        @dim.bitmap.fill_rect(0, 0, 640, 480, Theme::INK_OVERLAY)

        # 右偏至 x=290（w=336）严格避让原画竖排红色“雨血之死镇”题字
        @w, @h = 336, 434
        @x, @y = 290, 23
        @sp = Sprite.new
        @sp.z = z + 1
        @sp.x, @sp.y = @x, @y
        @sp.bitmap = RB::UI::HiRes.bitmap(@w, @h)

        sync_prev_keys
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
        if @pending_key
          update_pending_key
          return
        end

        items = TAB_ITEMS[@tab]
        if Input.trigger?(Input::B)
          play_se(:cancel)
          RB.save_settings
          @done = true
          return
        elsif Input.trigger?(Input::L)
          switch_tab((@tab - 1) % TABS.size)
          return
        elsif Input.trigger?(Input::R)
          switch_tab((@tab + 1) % TABS.size)
          return
        elsif Input.repeat?(Input::DOWN)
          play_cursor(:key)
          @index = (@index + 1) % (items.size + 1)
          redraw
        elsif Input.repeat?(Input::UP)
          play_cursor(:key)
          @index = (@index - 1) % (items.size + 1)
          redraw
        elsif Input.repeat?(Input::LEFT)
          adjust(-1)
        elsif Input.repeat?(Input::RIGHT)
          adjust(1)
        elsif Input.trigger?(Input::C)
          if @index == items.size
            play_se(:confirm)
            RB.save_settings
            @done = true
          else
            activate_item(items[@index][0])
          end
          return
        end

        update_mouse
      end

      def dispose
        [@sp, @dim].each do |sp|
          next unless sp && !sp.disposed?
          sp.bitmap.dispose if sp.bitmap && !sp.bitmap.disposed?
          sp.dispose
        end
        RB.maybe_gc if defined?(RB) && RB.respond_to?(:maybe_gc)
      end

      def self.reset_defaults!
        DEFAULTS.each { |k, v| RB.set_setting(k, v) }
        RB::UI::Type.clear_cache
        RB.screen if RB.respond_to?(:screen)
        RB::FX.reload(reset_session: true) if defined?(RB::FX)
        RB::UI::Audio.reload if defined?(RB::UI::Audio)
        Graphics.show_cursor = RB.option('Mouse', true)
        RB.save_settings
      end

      private

      def play_cursor(src = :key)
        if defined?(RB::UI::Audio)
          RB::UI::Audio.play(:cursor, source: src)
        elsif $game_system && $data_system
          $game_system.se_play($data_system.cursor_se)
        end
      end

      def play_se(kind)
        if defined?(RB::UI::Audio)
          RB::UI::Audio.play(kind, source: :key)
        elsif $game_system && $data_system
          se = case kind
               when :cancel  then $data_system.cancel_se
               when :buzzer  then $data_system.buzzer_se
               else $data_system.decision_se
               end
          $game_system.se_play(se)
        end
      end

      def switch_tab(t)
        play_cursor(:key)
        @tab = t
        @index = 0
        redraw
      end

      def current_key_tuple
        mk = RB.setting('MoveKeys', 'WSAD').to_s.upcase.ljust(4, ' ')[0, 4]
        ak = RB.setting('ActionKey', 'E').to_s.upcase[0] || 'E'
        mk + ak
      end

      def sync_prev_keys
        raw = Input.respond_to?(:raw_key_states) ? Input.raw_key_states : nil
        @prev_raw = raw ? (4..29).each_with_object({}) { |sc, h| h[sc] = !!raw[sc] } : {}
      end

      def update_pending_key
        if Input.trigger?(Input::B)
          play_se(:cancel)
          @pending_key = nil
          redraw
          return
        end
        raw = Input.respond_to?(:raw_key_states) ? Input.raw_key_states : nil
        return unless raw
        (4..29).each do |sc|
          cur = !!raw[sc]
          hit = cur && !@prev_raw[sc]
          @prev_raw[sc] = cur
          next unless hit
          ch = (sc + 61).chr
          if FORBID_KEYS.include?(ch)
            play_se(:buzzer)
            RB.toast('C、X、Z、Q 为系统保留键，请择他键')
            return
          end
          letters = current_key_tuple.chars
          slot = KEY_BIND_MAP[@pending_key]
          dup = letters.each_with_index.any? { |c, idx| idx != slot && c == ch }
          if dup
            play_se(:buzzer)
            RB.toast("按键 #{ch} 已被占用")
            return
          end
          letters[slot] = ch
          RB.set_setting('MoveKeys', letters[0, 4].join)
          RB.set_setting('ActionKey', letters[4])
          RB.save_settings
          play_se(:confirm)
          @pending_key = nil
          redraw
          return
        end
      end

      def activate_item(key)
        if KEY_BIND_MAP.key?(key)
          play_se(:confirm)
          @pending_key = key
          sync_prev_keys
          redraw
        elsif key == :reset
          ok = RB::UI::ModalConfirm.new('恢复默认设置？', '将画面、音量、对白、提示、战斗与按键全部还原至推荐初始值？', ['恢复', '取消'], 25500).run
          if ok
            SettingsOverlay.reset_defaults!
            RB.toast('已恢复全部默认设置')
          end
          redraw
        else
          adjust(1)
        end
      end

      def tab_geom
        tw = (@w - 32 - 6 * (TABS.size - 1)) / TABS.size
        TABS.each_index.map { |ti| [16 + ti * (tw + 6), tw] }
      end

      def update_mouse
        return unless RB.option('Mouse', true) && Input.rb_mouse_in?
        mx, my = Input.mouse_x - @x, Input.mouse_y - @y

        if my.between?(50, 78) && RB.mouse_click?
          tab_geom.each_with_index do |(tx, tw), ti|
            if mx.between?(tx, tx + tw)
              RB.consume_click
              switch_tab(ti) if ti != @tab
              return
            end
          end
        end

        items = TAB_ITEMS[@tab]
        row_h = items.size >= 8 ? 29 : 31
        items.each_with_index do |(key, _), i|
          ry = 90 + i * row_h
          next unless mx.between?(18, @w - 18) && my.between?(ry, ry + row_h - 3)
          if @index != i && Input.rb_mouse[2]
            play_cursor(:hover)
            @index = i
            redraw
          end
          if RB.mouse_click?
            RB.consume_click
            @index = i
            if %i[bgm bgs bse use dalpha].include?(key) && mx.between?(@w - 146, @w - 62)
              if key == :dalpha
                pct = (45 + ((mx - (@w - 144)) / 80.0) * 50).round.clamp(45, 95)
                RB.set_setting('DialogueAlpha', pct.to_s)
                play_cursor(:mouse)
                redraw
              else
                pct = (((mx - (@w - 144)) / 80.0) * 100).round.clamp(0, 100)
                set_volume_pct(key, pct)
              end
            else
              activate_item(key)
            end
            return
          end
          return
        end

        close_y = @h - 68
        if mx.between?(18, 170) && my.between?(close_y, close_y + 28)
          if @index != items.size && Input.rb_mouse[2]
            play_cursor(:hover)
            @index = items.size
            redraw
          end
          if RB.mouse_click?
            RB.consume_click
            play_se(:confirm)
            RB.save_settings
            @done = true
          end
        end
      end

      def set_volume_pct(key, pct)
        ini_k = { bgm: 'BGM', bgs: 'BGSVol', bse: 'BattleSEVol', use: 'UISeVol' }[key]
        RB.set_setting(ini_k, pct.to_s)
        RB::FX.reload(reset_session: true) if defined?(RB::FX)
        RB::UI::Audio.reload if defined?(RB::UI::Audio)
        if key == :bgm && $game_system && $game_system.playing_bgm
          $game_system.bgm_play($game_system.playing_bgm)
        elsif key == :bgs && $game_system && $game_system.playing_bgs
          $game_system.bgs_play($game_system.playing_bgs)
        end
        play_cursor(:key)
        redraw
      end

      def adjust(dir)
        items = TAB_ITEMS[@tab]
        return if @index >= items.size
        key = items[@index][0]
        case key
        when :screen
          idx = SCREENS.index(RB.setting('Screen', 'auto')) || 0
          RB.set_setting('Screen', SCREENS[(idx + dir) % SCREENS.size])
          RB.screen if RB.respond_to?(:screen)
          RB.save_settings
        when :fsize
          idx = FSIZES.index(RB.setting('FontSize', 'standard')) || 1
          RB.set_setting('FontSize', FSIZES[(idx + dir) % FSIZES.size])
          Type.clear_cache
        when :dlayout
          idx = DLAYOUTS.index(RB.setting('DialogueLayout', 'smart')) || 0
          RB.set_setting('DialogueLayout', DLAYOUTS[(idx + dir) % DLAYOUTS.size])
        when :psize
          idx = PSIZES.index(RB.setting('PortraitSize', 'standard')) || 1
          RB.set_setting('PortraitSize', PSIZES[(idx + dir) % PSIZES.size])
        when :dalpha
          v = (RB.setting('DialogueAlpha', '75').to_i + dir * 5).clamp(45, 95)
          RB.set_setting('DialogueAlpha', v.to_s)
        when :hmode
          idx = HMODES.index(RB.setting('StoryHintMode', 'brief')) || 1
          RB.set_setting('StoryHintMode', HMODES[(idx + dir) % HMODES.size])
          RB::HintManager.refresh_visibility if defined?(RB::HintManager)
        when :ustyle
          idx = USTYLES.index(RB.setting('UISeStyle', 'immersive')) || 0
          RB.set_setting('UISeStyle', USTYLES[(idx + dir) % USTYLES.size])
          RB::UI::Audio.reload if defined?(RB::UI::Audio)
        when :tspd
          RB.set_setting('TextSpeed', ((RB.setting('TextSpeed', '0').to_i + dir) % 3).to_s)
        when :adlg
          RB.set_setting('AutoDialogue', RB.option('AutoDialogue', false) ? '0' : '1')
        when :anim
          RB.set_setting('UIAnim', RB.option('UIAnim', true) ? '0' : '1')
        when :shake
          idx = SHAKE_LEVELS.index(RB.setting('ShakeStrength', '100')) || 0
          RB.set_setting('ShakeStrength', SHAKE_LEVELS[(idx + dir) % SHAKE_LEVELS.size])
        when :envfx
          idx = ENV_LEVELS.index(RB.setting('EnvFx', 'high')) || 0
          RB.set_setting('EnvFx', ENV_LEVELS[(idx + dir) % ENV_LEVELS.size])
        when :bgm
          set_volume_pct(:bgm, (RB.setting('BGM', '80').to_i + dir * 5).clamp(0, 100))
          return
        when :bgs
          set_volume_pct(:bgs, (RB.setting('BGSVol', '85').to_i + dir * 5).clamp(0, 100))
          return
        when :bse
          set_volume_pct(:bse, (RB.setting('BattleSEVol', '100').to_i + dir * 5).clamp(0, 100))
          return
        when :use
          set_volume_pct(:use, (RB.setting('UISeVol', '90').to_i + dir * 5).clamp(0, 100))
          return
        when :bspd
          v = ((RB.setting('BattleSpeed', '1').to_i - 1 + dir) % 3) + 1
          RB.set_setting('BattleSpeed', v.to_s)
          if defined?(RB::FX)
            RB::FX.reset_session_speed! if RB::FX.respond_to?(:reset_session_speed!)
            RB::FX.speed = v
          end
        when :dauto
          RB.set_setting('DefaultAutoBattle', RB.option('DefaultAutoBattle', false) ? '0' : '1')
        when :asave
          RB.set_setting('AutoSave', RB.option('AutoSave', true) ? '0' : '1')
        when :run
          RB.set_setting('AlwaysRun', RB.option('AlwaysRun', false) ? '0' : '1')
          RB::FX.reload(reset_session: true) if defined?(RB::FX)
        when :mouse
          nv = RB.option('Mouse', true) ? '0' : '1'
          RB.set_setting('Mouse', nv)
          Graphics.show_cursor = (nv == '1')
        else
          return
        end
        play_cursor(:key)
        redraw
      end

      def value_label(key)
        case key
        when :screen  then SCREEN_NAMES[RB.setting('Screen', 'auto')] || '自动等比'
        when :fsize   then FSIZE_NAMES[RB.setting('FontSize', 'standard')] || '标准'
        when :dlayout then DLAYOUT_NAMES[RB.setting('DialogueLayout', 'smart')] || '智能气泡'
        when :psize   then PSIZE_NAMES[RB.setting('PortraitSize', 'standard')] || '标准'
        when :hmode   then HMODE_NAMES[RB.setting('StoryHintMode', 'brief')] || '简洁模式'
        when :ustyle  then USTYLE_NAMES[RB.setting('UISeStyle', 'immersive')] || '沉浸音效'
        when :tspd    then TEXT_SPEEDS[RB.setting('TextSpeed', '0')] || '瞬间显现'
        when :adlg    then RB.option('AutoDialogue', false) ? '开启' : '关闭'
        when :anim    then RB.option('UIAnim', true) ? '开启' : '关闭'
        when :shake   then SHAKE_NAMES[RB.setting('ShakeStrength', '100')] || '强 (100%)'
        when :envfx   then ENV_NAMES[RB.setting('EnvFx', 'high')] || '完整细节'
        when :bspd    then "#{RB.setting('BattleSpeed', '1').to_i}×"
        when :dauto   then RB.option('DefaultAutoBattle', false) ? '开启' : '关闭'
        when :asave   then RB.option('AutoSave', true) ? '开启' : '关闭'
        when :run     then RB.option('AlwaysRun', false) ? '开启' : '关闭'
        when :mouse   then RB.option('Mouse', true) ? '开启' : '关闭'
        when :key_up, :key_down, :key_left, :key_right, :key_act
          return '请按 A–Z (Esc 取消)' if @pending_key == key
          "#{current_key_tuple[KEY_BIND_MAP[key]]} (点击改键)"
        when :reset   then '重置为初始配置'
        else ''
        end
      end

      def redraw
        b = @sp.bitmap
        b.clear
        t = RB::UI::Theme
        Draw.ink_wash(b, 0, 0, @w, @h, alpha: 216, accent: :top, torn: true)
        Type.draw(b, 20, 16, 176, 30, '卷宗 · 游戏设置', 0, size: 21, role: :title, color: t::PAPER_BRIGHT)
        Type.draw(b, 196, 22, @w - 214, 20, '与启动器同步', 2, size: 12, role: :caption, color: t::PAPER_DIM)

        # 四页签
        tab_geom.each_with_index do |(tx, tw), ti|
          sel = (ti == @tab)
          if sel
            Assets.blit_fit(b, tx - 2, 50, tw + 4, 26, 'brushes/focus_ink_sweep.png', 185)
            # 页签选中采用克制枯金细线，朱砂红严格保留给唯一当前行焦点
            b.fill_rect(tx + 8, 72, tw - 16, 2, t::GOLD_MUTED)
            b.fill_rect(tx + 12, 72, tw - 24, 1, t::GOLD_TEXT)
          end
          Type.draw(b, tx, 52, tw, 22, TABS[ti], 1, size: sel ? 14 : 13,
                    role: sel ? :heading : :body,
                    color: sel ? t::PAPER_BRIGHT : t::PAPER_MUTED)
        end
        Draw.ink_divider(b, 16, 78, @w - 32)

        items = TAB_ITEMS[@tab]
        row_h = items.size >= 8 ? 29 : 31
        items.each_with_index do |(key, label), i|
          ry = 90 + i * row_h
          sel = (@index == i)
          Draw.brush_focus(b, 14, ry - 1, @w - 28, row_h - 3, danger: (key == :reset), scar_w: 68) if sel

          # 左移至 x=38 避开朱砂小印，与主菜单间距统一
          Type.draw(b, 38, ry + 3, 128, 22, label, 0, size: 14, role: :body,
                    color: sel ? t::PAPER_BRIGHT : t::PAPER_WHITE)

          if %i[bgm bgs bse use dalpha].include?(key)
            if key == :dalpha
              raw = RB.setting('DialogueAlpha', '75').to_i.clamp(45, 95)
              frac = (raw - 45) / 50.0
              disp = "#{raw}%"
            else
              ini_k, dflt = { bgm: ['BGM', '80'], bgs: ['BGSVol', '85'], bse: ['BattleSEVol', '100'], use: ['UISeVol', '90'] }[key]
              raw = RB.setting(ini_k, dflt).to_i.clamp(0, 100)
              frac = raw / 100.0
              disp = "#{raw}%"
            end
            sx = @w - 144
            b.fill_rect(sx, ry + 12, 80, 4, t::INK_DEEP)
            b.fill_rect(sx + 1, ry + 13, (78 * frac).round, 2, sel ? t::GOLD_TEXT : t::ASH_MIST)
            Type.draw(b, sx + 82, ry + 3, 44, 22, disp, 2, size: 13, role: :number,
                      color: sel ? t::GOLD_TEXT : t::PAPER_MUTED)
          else
            val = value_label(key)
            val_text = (sel && !KEY_BIND_MAP.key?(key) && key != :reset) ? "< #{val} >" : val
            vcol = if @pending_key == key || (key == :reset && sel)
                     t::VERMILION_TEXT
                   elsif sel
                     t::GOLD_TEXT
                   else
                     t::PAPER_MUTED
                   end
            Type.draw(b, 152, ry + 3, @w - 170, 22, val_text, 2, size: 13, role: :caption, color: vcol)
          end
        end

        close_y = @h - 68
        Draw.ink_divider(b, 16, close_y - 8, @w - 32)
        csel = (@index == items.size)
        Draw.brush_focus(b, 14, close_y - 1, 156, 28, scar_w: 62) if csel
        Type.draw(b, 30, close_y + 2, 132, 24, '合卷保存并返回', 0, size: csel ? 17 : 15,
                  role: csel ? :title : :heading,
                  color: csel ? t::PAPER_BRIGHT : t::GOLD_MUTED)

        Draw.ink_divider(b, 16, @h - 36, @w - 32)
        x = 18
        x += Draw.key_hint(b, x, @h - 26, 'Q/W', '换页') + 8
        x += Draw.key_hint(b, x, @h - 26, '↑↓', '择项') + 8
        x += Draw.key_hint(b, x, @h - 26, '←→', '调校') + 8
        Draw.key_hint(b, x, @h - 26, 'Esc', '合卷')
      end
    end
  end
end
