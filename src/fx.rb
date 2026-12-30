# 增强调音 / 奔跑 / 倍速 / F12暂停 (mkxp-z Ruby 3.x RGSS1)
module RB::FX
  SC_TAB, SC_LSHIFT, SC_RSHIFT, SC_F12 = 43, 225, 229, 69
  @sid, @bgm, @bgs, @se, @bse, @use, @shake, @run, @bspd = :init, 80, 85, 90, 100, 90, 100, false, 1
  @skip, @paused, @f12, @patched, @ui_se_depth = 0, false, false, {}, 0
  class << self
    def patched?(k); @patched[k] ? true : (@patched[k] = true; false); end
    def paused?; @paused; end
    def keys; Input.respond_to?(:raw_key_states) ? Input.raw_key_states : nil; end
    def key?(c, s = keys); v = s && s[c]; v ? v != 0 : false; end
    def int_cfg(k, d, lo, hi); (RB.setting(k, d.to_s).to_s.strip =~ /\A-?\d+/ ? $&.to_i : d).clamp(lo, hi); end
    # 仅首次与场景切换同步配置，避免热循环读文件（外部改配置可调 RB::FX.reload）
    def reset_session_speed!
      @session_speed = nil
    end
    def reload(reset_session: false)
      @session_speed = nil if reset_session
      @bgm   = int_cfg('BGM', 80, 0, 100)
      @bgs   = int_cfg('BGSVol', 85, 0, 100)
      @se    = int_cfg('SE', 90, 0, 100)
      @bse   = int_cfg('BattleSEVol', 100, 0, 100)
      @use   = int_cfg('UISeVol', 90, 0, 100)
      @shake = int_cfg('ShakeStrength', 100, 0, 100)
      @run, @bspd = !!RB.option('AlwaysRun', false), @session_speed || int_cfg('BattleSpeed', 1, 1, 3)
    end
    def sync; sid = $scene.object_id; return if @sid == sid; @sid = sid; reload; end
    def shake_scale; sync; @shake / 100.0; end
    def push_ui_se; @ui_se_depth += 1; yield; ensure; @ui_se_depth -= 1; end
    def speed
      sync
      @bspd
    end
    def speed=(value)
      sync
      @bspd=value.to_i.clamp(1,3)
      @session_speed=@bspd
    end
    def vol(v, k)
      sync
      base = (v.nil? ? 100 : v).to_f
      case k
      when :bgm       then (base * @bgm / 100.0).round.clamp(0, 100)
      when :bgs       then (base * @bgs / 100.0).round.clamp(0, 100)
      # UI 音量完全独立，不再受战斗/全局 SE 缩放耦合；0 = 真静音
      when :ui_se     then (base * @use / 100.0).round.clamp(0, 100)
      # CR-10：仅战斗内非 UI 音效受 BattleSEVol 衰减，地图事件 SE 仅受全局 SE 控制
      when :battle_se then (base * (@se / 100.0) * (@bse / 100.0)).round.clamp(0, 100)
      else (base * (@se / 100.0)).round.clamp(0, 100)
      end
    end
    def dash?
      sync; return false if $game_system&.map_interpreter&.running? || $game_temp&.message_window_showing
      s = keys; (key?(SC_LSHIFT, s) || key?(SC_RSHIFT, s)) ^ @run
    end
    def pause_edge?; cur = key?(SC_F12); trig = cur && !@f12; @f12 = cur; trig; end
    # F12暂停：z=30000 显示 pause，等释放再按恢复，防重入不消耗多余输入
    def pause
      return if @paused
      @paused, @skip, sp, fc = true, 0, nil, Graphics.frame_count
      begin
        sp = Sprite.new; sp.z = 30000
        begin
          bmp = sp.bitmap = RPG::Cache.picture('pause')
          sp.x = ((Graphics.respond_to?(:width) ? Graphics.width : 640) - bmp.width) / 2
          sp.y = ((Graphics.respond_to?(:height) ? Graphics.height : 480) - bmp.height) / 2
        rescue StandardError
          RB.toast('已暂停') if defined?(RB) && RB.respond_to?(:toast)
        end
        rel = false
        loop do
          yield; Input.update; cur = key?(SC_F12)
          break if rel && cur
          rel = true unless cur
        end
      ensure
        sp.dispose if sp && !sp.disposed?
        Graphics.frame_count = fc if fc
        @f12, @paused = key?(SC_F12), false
      end
    end
    # 倍速跳帧判定：仅跳过渲染，保留全部逻辑帧、40FPS与主循环Input.update
    def skip?; m = mult; if m > 1 && @skip + 1 < m; @skip += 1; true; else; @skip = 0; false; end; end
    def mult
      sync; sc = $scene
      return battle_ok?(sc) ? (key?(SC_TAB) ? 3 : @bspd) : 1 if defined?(Scene_Battle) && sc.is_a?(Scene_Battle)
      defined?(Scene_Map) && sc.is_a?(Scene_Map) && map_ok?(sc) ? 3 : 1
    end
    def live?(o, act); o && !(o.respond_to?(:disposed?) && o.disposed?) && (!o.respond_to?(:visible) || o.visible) && (!act || (o.respond_to?(:active) && o.active)); end
    def msg_busy?(sc); t = $game_temp; (t && (t.message_window_showing || t.choice_max.to_i > 0 || t.num_input_digits_max.to_i > 0)) || live?(sc.instance_variable_get(:@message_window), false); end
    def battle_ok?(sc)
      return false unless sc.instance_variable_get(:@phase) == 4 && !msg_busy?(sc)
      %i[@enemy_arrow @actor_arrow].none? { |iv| live?(sc.instance_variable_get(iv), false) } &&
        %i[@party_command_window @actor_command_window @skill_window @item_window].none? { |iv| live?(sc.instance_variable_get(iv), true) }
    end
    def map_ok?(sc); key?(SC_TAB) && !msg_busy?(sc) && !!($game_system&.map_interpreter&.running? || $game_player&.move_route_forcing || $game_map&.scrolling?); end
  end
end
# 增强调音：BGM控制BGM/ME，BGSVol控制BGS，BattleSEVol/UISeVol分级控制SE
class << Audio
  unless method_defined?(:rb_fx_bgm_play)
    alias rb_fx_bgm_play bgm_play; alias rb_fx_bgs_play bgs_play; alias rb_fx_me_play me_play; alias rb_fx_se_play se_play
    def bgm_play(f, volume = 100, pitch = 100, *r); rb_fx_bgm_play(f, RB::FX.vol(volume, :bgm), pitch, *r); end
    def bgs_play(f, volume = 100, pitch = 100, *r); rb_fx_bgs_play(f, RB::FX.vol(volume, :bgs), pitch, *r); end
    def me_play(f, volume = 100, pitch = 100, *r);  rb_fx_me_play(f,  RB::FX.vol(volume, :bgm), pitch, *r); end
    def se_play(f, volume = 100, pitch = 100, *r)
      ch = if RB::FX.instance_variable_get(:@ui_se_depth).to_i > 0
             :ui_se
           elsif (defined?(Scene_Battle) && $scene.is_a?(Scene_Battle)) || ($game_temp && $game_temp.in_battle)
             :battle_se
           else
             :map_se
           end
      v = RB::FX.vol(volume, ch)
      return if v <= 0
      rb_fx_se_play(f, v, pitch, *r)
    end
  end
end
if defined?(Game_System) && !RB::FX.patched?(:sys_se)
  class Game_System
    alias rb_fx_sys_se_play se_play
    def se_play(se)
      return unless se
      is_ui = !($scene.is_a?(Scene_Map) || $scene.is_a?(Scene_Battle)) ||
              ($data_system && [
                $data_system.cursor_se, $data_system.decision_se, $data_system.cancel_se,
                $data_system.buzzer_se, $data_system.save_se, $data_system.load_se, $data_system.equip_se
              ].any? { |s| s.equal?(se) })
      if is_ui
        RB::FX.push_ui_se { rb_fx_sys_se_play(se) }
      else
        rb_fx_sys_se_play(se)
      end
    end
  end
end
if defined?(Game_Screen) && !RB::FX.patched?(:shake)
  class Game_Screen
    alias rb_fx_start_shake start_shake
    def start_shake(power, speed, duration)
      sc = RB::FX.shake_scale
      return if sc <= 0.0
      rb_fx_start_shake((power * sc).round.clamp(1, 9), speed, duration)
    end
  end
end
# 暂停与倍速渲染跳过（渲染跳过用 Graphics.frame_count += 1）
class << Graphics
  unless method_defined?(:rb_fx_graphics_update)
    alias rb_fx_graphics_update update
    def update
      return rb_fx_graphics_update if RB::FX.paused?
      if RB::FX.pause_edge?
        RB::FX.pause { rb_fx_graphics_update }
        return rb_fx_graphics_update
      end
      if RB::FX.skip?
        Graphics.frame_count += 1
        return
      end
      rb_fx_graphics_update
    end
  end
end
# 奔跑：Game_Player 继承 Game_Character，临时移速+1并 ensure 恢复，无对象附加数据
if defined?(Game_Player) && !RB::FX.patched?(:player)
  class Game_Player
    alias rb_fx_update_move update_move if instance_methods(false).include?(:update_move)
    def update_move
      if !@move_route_forcing && RB::FX.dash?
        orig = @move_speed; @move_speed = orig + 1
      end
      defined?(rb_fx_update_move) ? rb_fx_update_move : super
    ensure
      @move_speed = orig if orig
    end
  end
end
