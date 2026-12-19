# frozen_string_literal: true
# 《雨血：死镇 Remastered》v0.4.2 统一 UI 音频管理器 (RB::UI::Audio)
# 职责：
#   1. 统一管理全部界面音效（immersive 沉浸拟音 / original 原版系统音 / silent 静默 UI）；
#   2. 真正独立的 UISeVol 音量控制（0 = 彻底跳过播放，绝不与战斗/环境 SE 耦合）；
#   3. 同帧幂等去重、确认/取消同帧抑制光标音、长按/悬停冷却节流、并发优先级；
#   4. 保留全部原版 System.rxdata 音效资源，剧情与战斗 SE 绝不受影响。

module RB
  module UI
    module Audio
      IMMERSIVE_FILES = {
        cursor:         'UI/ui_cursor',
        confirm:        'UI/ui_confirm',
        cancel:         'UI/ui_cancel',
        menu_open:      'UI/ui_menu_open',
        menu_close:     'UI/ui_menu_close',
        save:           'UI/ui_save',
        load:           'UI/ui_load',
        buzzer:         'UI/ui_buzzer',
        equip:          'UI/ui_equip',
        loot:           'UI/ui_loot',
        battle_cursor:  'UI/ui_battle_cursor',
        battle_confirm: 'UI/ui_battle_confirm'
      }.freeze

      PRIORITY = {
        cursor: 1, battle_cursor: 1,
        menu_open: 2, menu_close: 2, loot: 2, equip: 2,
        confirm: 3, cancel: 3, buzzer: 3, save: 3, load: 3, battle_confirm: 3
      }.freeze

      # 最小冷却间隔（毫秒）
      COOLDOWN_MS = {
        cursor: 65,
        hover: 85,
        battle_cursor: 65,
        confirm: 40,
        cancel: 40,
        menu_open: 90,
        menu_close: 90,
        save: 120,
        load: 120,
        buzzer: 140,
        equip: 80,
        loot: 120,
        battle_confirm: 60
      }.freeze

      BASE_VOL = {
        cursor: 72,
        battle_cursor: 74,
        confirm: 82,
        cancel: 78,
        menu_open: 80,
        menu_close: 76,
        save: 86,
        load: 82,
        buzzer: 76,
        equip: 80,
        loot: 78,
        battle_confirm: 84
      }.freeze

      @style = nil
      @vol = nil
      @last_time = {}
      @last_frame = -1
      @frame_prio = 0
      @frame_kinds = {}
      @history = []
      @max_history = 128

      class << self
        def reload
          raw_style = defined?(RB) && RB.respond_to?(:setting) ? RB.setting('UISeStyle', 'immersive').to_s.downcase : 'immersive'
          @style = %w[immersive original silent].include?(raw_style) ? raw_style : 'immersive'
          raw_vol = defined?(RB) && RB.respond_to?(:setting) ? RB.setting('UISeVol', '90').to_i : 90
          @vol = raw_vol.clamp(0, 100)
        end

        def style
          reload if @style.nil?
          @style
        end

        def volume
          reload if @vol.nil?
          @vol
        end

        def history
          @history
        end

        def clear_history!
          @history.clear
          @last_time.clear
          @last_frame = -1
          @frame_prio = 0
          @frame_kinds.clear
        end

        def now_ms
          (Process.clock_gettime(Process::CLOCK_MONOTONIC) * 1000.0).to_i
        rescue StandardError
          (Time.now.to_f * 1000.0).to_i
        end

        def frame_no
          defined?(Graphics) ? Graphics.frame_count : 0
        end

        # 统一播放入口；返回 true 表示实际发出声音，false 表示被静音/去重/冷却抑制
        def play(kind, source: :key)
          reload if @style.nil? || @vol.nil?
          k = kind.to_sym
          return false if @style == 'silent' || @vol <= 0

          fc = frame_no
          if fc != @last_frame
            @last_frame = fc
            @frame_prio = 0
            @frame_kinds.clear
          end

          prio = PRIORITY.fetch(k, 2)
          # 同帧幂等去重 & 高优先级抑制低优先级（例如确认同帧抑制光标/悬停音）
          return false if @frame_kinds[k]
          return false if prio < @frame_prio

          # 冷却节流（悬停使用独立更严冷却）
          cd_key = (source == :hover && (k == :cursor || k == :battle_cursor)) ? :hover : k
          min_cd = COOLDOWN_MS.fetch(cd_key, 50)
          t = now_ms
          prev_t = @last_time[cd_key]
          return false if prev_t && (t - prev_t) < min_cd

          # 解析最终音频文件与音量
          file_name = resolve_file(k)
          return false unless file_name && !file_name.empty?
          base = BASE_VOL.fetch(k, 80)
          final_vol = (base * @vol / 100.0).round.clamp(0, 100)
          return false if final_vol <= 0

          @last_time[cd_key] = t
          @last_time[k] = t
          @frame_kinds[k] = true
          @frame_prio = prio if prio > @frame_prio

          begin
            if defined?(RB::FX)
              RB::FX.push_ui_se { ::Audio.se_play("Audio/SE/#{file_name}", base, 100) }
            else
              ::Audio.se_play("Audio/SE/#{file_name}", final_vol, 100)
            end
          rescue StandardError
            return false
          end

          @history << { frame: fc, ms: t, kind: k, source: source, file: file_name, style: @style, vol: final_vol }
          @history.shift while @history.size > @max_history
          true
        end

        def classify_system_se(se)
          return nil unless se && defined?($data_system) && $data_system
          return :cursor  if se.equal?($data_system.cursor_se)
          return :confirm if se.equal?($data_system.decision_se)
          return :cancel  if se.equal?($data_system.cancel_se)
          return :buzzer  if se.equal?($data_system.buzzer_se)
          return :save    if se.equal?($data_system.save_se)
          return :load    if se.equal?($data_system.load_se)
          return :equip   if se.equal?($data_system.equip_se)
          nil
        end

        private

        def resolve_file(kind)
          if @style == 'immersive'
            rel = IMMERSIVE_FILES[kind]
            if rel && FileTest.exist?("Audio/SE/#{rel}.ogg")
              return rel
            end
          end
          # 回退原版 System.rxdata 音效
          return nil unless defined?($data_system) && $data_system
          case kind
          when :cursor, :battle_cursor then $data_system.cursor_se&.name
          when :confirm, :battle_confirm, :menu_open then $data_system.decision_se&.name
          when :cancel, :menu_close then $data_system.cancel_se&.name
          when :buzzer then $data_system.buzzer_se&.name
          when :save   then $data_system.save_se&.name
          when :load   then $data_system.load_se&.name
          when :equip  then $data_system.equip_se&.name
          when :loot   then $data_system.shop_se&.name
          else nil
          end
        end
      end
    end
  end
end

# 拦截 Game_System#se_play 对原版系统 UI SE 的散落调用，统一导入 RB::UI::Audio 去重、节流与风格化
if defined?(Game_System) && !Game_System.method_defined?(:rb_uiaudio_orig_se_play)
  class Game_System
    alias rb_uiaudio_orig_se_play se_play
    def se_play(se)
      return unless se
      if defined?(RB::UI::Audio) && (ukind = RB::UI::Audio.classify_system_se(se))
        # 若在战斗中，将 cursor/confirm 语义升级为克制的战斗反馈
        if $scene.is_a?(Scene_Battle)
          ukind = :battle_cursor  if ukind == :cursor
          ukind = :battle_confirm if ukind == :confirm
        end
        RB::UI::Audio.play(ukind, source: :system_se)
        return
      end
      rb_uiaudio_orig_se_play(se)
    end
  end
end
