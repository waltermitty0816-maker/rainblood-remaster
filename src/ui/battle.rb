# frozen_string_literal: true
# 《雨血：死镇 Remastered》v0.3.1 战斗 HUD 二次艺术重制
# 方案 C（暗黑电影化武侠）：底部无框墨雾 + 羽化头像 + 残剑杀气槽 + 开放指令轨 + 极简控速徽标
# 严格保留 012.rb 真实机制说明、5->7->6 幻杀反击、@actor_command_window 索引与 RB::EnemyBars#debug_bars 契约

module RB
  module UI
    class BattleCommandBar
      COMMANDS = [
        ['攻击', '挥剑斩击单个敌人（几率触发会心）'],
        ['技能', '消耗杀气施展黑伤武学'],
        ['防御', '凝神架势，本回合受击伤害减半'],
        ['物品', '取用随身伤药与器物'],
        ['撤退', '暂避锋芒，尝试脱离当前战局']
      ].freeze

      X = 342
      Y = 396
      W = 290
      H = 78
      SLOT_W = 54
      PAD_X = 10

      attr_reader :index
      attr_accessor :active, :visible

      def initialize
        @index = 0
        @active = false
        @visible = false
        @can_escape = $game_temp ? !!$game_temp.battle_can_escape : true
        @sp = Sprite.new
        @sp.x = X
        @sp.y = Y
        @sp.z = 9999
        @sp.visible = false
        @sp.bitmap = RB::UI::HiRes.bitmap(W, H)
        @sel_x = Anim::SmoothValue.new(PAD_X)
        @last_key = nil
        @fade = 0
        redraw
      end

      def x=(_); end
      def y=(_); end
      def z=(v); @sp.z = v if @sp && !@sp.disposed?; end
      def x; X; end
      def y; Y; end

      def index=(val)
        v = val.to_i % COMMANDS.size
        if @index != v
          @index = v
          @sel_x.target = PAD_X + @index * SLOT_W
          redraw
        end
      end

      def update
        return unless @sp && !@sp.disposed?
        @can_escape = $game_temp ? !!$game_temp.battle_can_escape : true
        if @visible
          if @fade == 0
            @fade = RB::UI::Anim.enabled? ? 210 : 255
          else
            @fade = RB::UI::Anim.enabled? ? [@fade + 32, 255].min : 255
          end
        else
          @fade = 0
        end
        @sp.visible = @visible
        @sp.opacity = @fade

        if @sel_x.moving?
          @sel_x.step(0.38, 0.4)
          redraw(force: true)
        else
          redraw
        end

        return unless @active && @visible
        if Input.repeat?(Input::RIGHT) || Input.repeat?(Input::DOWN)
          play_cursor
          self.index = (@index + 1) % COMMANDS.size
        elsif Input.repeat?(Input::LEFT) || Input.repeat?(Input::UP)
          play_cursor
          self.index = (@index - 1) % COMMANDS.size
        end
        update_mouse
      end

      def dispose
        return unless @sp && !@sp.disposed?
        @sp.bitmap.dispose if @sp.bitmap && !@sp.bitmap.disposed?
        @sp.dispose
      end

      def disposed?
        !@sp || @sp.disposed?
      end

      private

      def play_cursor
        $game_system.se_play($data_system.cursor_se) if $game_system && $data_system
      end

      def update_mouse
        return unless RB.option('Mouse', true) && Input.rb_mouse_in?
        mx, my = Input.mouse_x - X, Input.mouse_y - Y
        return unless mx.between?(PAD_X, PAD_X + COMMANDS.size * SLOT_W - 1) && my.between?(2, 46)
        slot = (mx - PAD_X) / SLOT_W
        return unless slot.between?(0, COMMANDS.size - 1)
        if Input.rb_mouse[2] && slot != @index
          play_cursor
          self.index = slot
        end
        if RB.mouse_click?
          RB.consume_click
          self.index = slot
          Input.rb_emit_c
        end
      end

      def redraw(force: false)
        sub_open = nil
        if $scene.is_a?(Scene_Battle)
          sw = $scene.instance_variable_get(:@skill_window)
          iw = $scene.instance_variable_get(:@item_window)
          sub_open = :skill if sw && !sw.disposed? && sw.visible
          sub_open = :item if iw && !iw.disposed? && iw.visible
        end
        key = [@index, @can_escape, sub_open, RB.font, @sel_x.current.round]
        return if !force && @last_key == key
        @last_key = key
        b = @sp.bitmap
        b.clear

        active_slot = case sub_open
                      when :skill then 1
                      when :item  then 3
                      else @index
                      end
        sx = sub_open ? (PAD_X + active_slot * SLOT_W) : @sel_x.current.round
        Assets.blit_fit(b, sx - 8, 4, SLOT_W + 18, 34, "brushes/focus_ink_sweep.png", sub_open ? 150 : 175)
        unless sub_open
          Draw.sword_scar(b, sx + 1, 37, SLOT_W + 4, 5, 240)
          Draw.seal(b, sx - 9, 16, 11, 225)
        end

        COMMANDS.each_with_index do |(lbl, _), i|
          cx = PAD_X + i * SLOT_W
          sel = (i == active_slot)
          dis = (i == 4 && !@can_escape)
          col = if dis
                  Theme::PAPER_DIM
                elsif sub_open && sel
                  Theme::GOLD_TEXT
                elsif sel && i == 4
                  Theme::VERMILION_TEXT
                elsif sel
                  Theme::PAPER_BRIGHT
                else
                  Theme::PAPER_WHITE
                end
          Type.draw(b, cx, sel ? 4 : 9, SLOT_W, 32, lbl, 1,
                    size: sel ? 24 : 18,
                    role: sel ? :inscription : :heading,
                    color: col)
        end

        Draw.ink_divider(b, 10, 45, W - 26, 185)
        no_esc = (@index == 4 && !@can_escape)
        hint = no_esc ? '此战不可撤退' : COMMANDS[@index][1]
        Type.draw(b, 12, 52, W - 46, 20, hint, 0, size: 13, role: :body,
                  color: no_esc ? Theme::VERMILION_TEXT : Theme::GOLD_MUTED)
        Type.draw(b, W - 38, 53, 30, 18, '←→', 2, size: 11, role: :num, color: Theme::PAPER_DIM)
      end
    end
  end
end

# ─────────────────────────────────────────────────────────────
# 战斗左下角魂状态区（无硬框，羽化融边头像 + 手绘墨血/残剑杀气槽）
# ─────────────────────────────────────────────────────────────
class Window_BattleStatus < Window_Base
  X = 12
  Y = 384
  W = 322
  H = 92

  def initialize
    super(X, Y, W, H)
    self.contents = Bitmap.new(1, 1)
    self.opacity = 0
    self.back_opacity = 0
    self.visible = false
    @level_up_flags = [false, false, false, false]
    @card = Sprite.new
    @card.x = X
    @card.y = Y
    @card.z = 3500
    @card.bitmap = RB::UI::HiRes.bitmap(W, H)
    @hp_smooth = nil
    @hp_trail = nil
    @sp_smooth = nil
    @sp_trail = nil
    @last_sig = nil
    refresh
  end

  def dispose
    if @card && !@card.disposed?
      @card.bitmap.dispose if @card.bitmap && !@card.bitmap.disposed?
      @card.dispose
    end
    super
  end

  def level_up(actor_index)
    @level_up_flags[actor_index] = true
  end

  def refresh
    actor = $game_party && $game_party.actors ? $game_party.actors[0] : nil
    return unless actor && @card && !@card.disposed?
    hp_r = actor.maxhp > 0 ? actor.hp.to_f / actor.maxhp : 0.0
    sp_r = actor.maxsp > 0 ? actor.sp.to_f / actor.maxsp : 0.0
    if @hp_smooth.nil?
      @hp_smooth = RB::UI::Anim::SmoothValue.new(hp_r)
      @hp_trail  = RB::UI::Anim::SmoothValue.new(hp_r)
      @sp_smooth = RB::UI::Anim::SmoothValue.new(sp_r)
      @sp_trail  = RB::UI::Anim::SmoothValue.new(sp_r)
    else
      @hp_smooth.target = hp_r
      @sp_smooth.target = sp_r
      if hp_r >= @hp_trail.current
        @hp_trail.snap(hp_r)
      else
        @hp_trail.target = hp_r
      end
      if sp_r >= @sp_trail.current
        @sp_trail.snap(sp_r)
      else
        @sp_trail.target = sp_r
      end
    end
    redraw_card(actor)
  end

  def update
    super
    return unless @card && !@card.disposed?
    actor = $game_party && $game_party.actors ? $game_party.actors[0] : nil
    if actor && @hp_smooth
      @hp_smooth.step(0.32, 0.002)
      @hp_trail.step(0.10, 0.002)
      @sp_smooth.step(0.32, 0.002)
      @sp_trail.step(0.10, 0.002)
      redraw_card(actor)
    end
    target_op = ($game_temp && $game_temp.battle_main_phase) ? 225 : 255
    if @card.opacity != target_op
      step = RB::UI::Anim.enabled? ? 12 : 255
      if @card.opacity > target_op
        @card.opacity = [@card.opacity - step, target_op].max
      else
        @card.opacity = [@card.opacity + step, target_op].min
      end
    end
    @card.visible = !($scene.is_a?(Scene_Battle) && $scene.instance_variable_get(:@phase) == 5)
  end

  private

  def redraw_card(actor)
    states = actor.states.select { |sid| $data_states[sid] && $data_states[sid].rating >= 1 }
    sig = [actor.name, actor.level, actor.hp, actor.maxhp, actor.sp, actor.maxsp,
           states, @level_up_flags[0], (@hp_smooth.current * 400).round, (@hp_trail.current * 400).round,
           (@sp_smooth.current * 400).round, (@sp_trail.current * 400).round, RB.font]
    return if @last_sig == sig
    @last_sig = sig

    b = @card.bitmap
    b.clear
    t = RB::UI::Theme

    # 羽化融合头像（零硬矩形框）
    head_path = "Graphics/Battlers/#{actor.name}_head.png"
    head_path = "Graphics/Battlers/#{actor.name}_Head.png" unless FileTest.exist?(head_path)
    if FileTest.exist?(head_path)
      raw = Bitmap.new(head_path)
      sr = raw.height >= 100 ? Rect.new(2, 16, raw.width - 4, raw.height - 18) : nil
      raw.dispose
      RB::UI::Draw.masked_portrait(b, 2, 2, 68, 86, head_path, crop_rect: sr)
    end

    # 题字姓名、等级、关键状态微印
    RB::UI::Type.draw(b, 78, 3, 54, 28, actor.name, 0, size: 23, role: :inscription, color: t::PAPER_BRIGHT)
    RB::UI::Type.draw(b, 110, 10, 50, 18, "Lv.#{actor.level}", 0, size: 12, role: :num, color: t::GOLD_MUTED)
    bx = 160
    if @level_up_flags[0]
      bx += RB::UI::Draw.badge(b, bx, 8, '升级', active: true, color: t::GOLD_TEXT) + 4
    else
      states.first(2).each do |sid|
        st = $data_states[sid]
        next unless st
        is_counter = (sid == 20 || sid == 26)
        bx += RB::UI::Draw.badge(b, bx, 8, st.name, active: is_counter,
                                 color: is_counter ? t::GOLD_TEXT : t::PAPER_WHITE) + 4
      end
    end

    RB::UI::Draw.ink_divider(b, 78, 30, 198, 175)

    # 生命血槽
    hp_col = actor.hp == 0 ? t::VERMILION_TEXT : (actor.hp <= actor.maxhp / 4 ? t::CRISIS_AMBER : t::PAPER_BRIGHT)
    RB::UI::Draw.bar(b, 78, 39, 160, 10, @hp_smooth.current, trail_ratio: @hp_trail.current, style: :hp)
    RB::UI::Type.draw(b, 242, 36, 76, 18, "#{actor.hp}/#{actor.maxhp}", 2, size: 12, role: :num, color: hp_col)

    # 残剑杀气槽
    sp_col = actor.sp <= actor.maxsp / 4 ? t::CRISIS_AMBER : t::PAPER_MUTED
    RB::UI::Draw.bar(b, 78, 62, 160, 10, @sp_smooth.current, trail_ratio: @sp_trail.current, style: :sp)
    RB::UI::Type.draw(b, 242, 60, 76, 18, "#{actor.sp}/#{actor.maxsp}", 2, size: 12, role: :num, color: sp_col)
  end
end

# ─────────────────────────────────────────────────────────────
# 敌人轻盈血条：常态细血线，选中锁定目标时展开敌名与精确数值，100% 保留 debug_bars 契约
# ─────────────────────────────────────────────────────────────
class RB::EnemyBars
  %i[W H MIN_X MAX_X MIN_Y MAX_Y SX SY DXS].each { |c| remove_const(c) if const_defined?(c, false) }
  W = 124; H = 26; MIN_X = 6; MAX_X = 634 - W; MIN_Y = 42; MAX_Y = 368 - H
  SX = W + 4; SY = H + 4
  DXS = [0, -24, 24, -48, 48, -76, 76].freeze

  def update(spriteset)
    return if @disposed
    sprites = spriteset && spriteset.instance_variable_get(:@enemy_sprites)
    return @bars.each_value { |e| e[0].visible = false if e[0] && !e[0].disposed? } unless sprites.is_a?(Array)
    focused = $scene.is_a?(Scene_Battle) && $scene.respond_to?(:rb_focused_enemy) ? $scene.rb_focused_enemy : nil
    active = []
    sprites.each_with_index do |sp, idx|
      next unless sp && !sp.disposed? && sp.visible && sp.opacity > 0 && sp.bitmap && !sp.bitmap.disposed?
      b = sp.battler; next unless b && b.exist? && !b.hidden && b.hp > 0 && b.maxhp > 0
      sr = sp.src_rect; fw = sr.width.to_i; fh = sr.height.to_i; next if fw <= 0 || fh <= 0
      left = (sp.x - sp.ox).to_i; top = (sp.y - sp.oy).to_i; bottom = [sp.y.to_i, top + fh].max
      next if left + fw <= 0 || left >= 640 || bottom <= 0 || top >= 480
      active << [b, b.hp.to_i, b.maxhp.to_i, sp.opacity, left + fw / 2, top, bottom, left, left + fw, idx]
    end
    active.sort_by! { |e| [-e[5], e[9]] }
    layout = active.map { |e| [e[0], e[4], e[5], e[6], e[7], e[8]] }
    refresh = @layout != layout
    @layout = layout
    boxes = active.map { |e| [e[7], e[5], e[8], e[6]] }
    placed = []; seen = {}
    active.each do |b, hp, maxhp, op, cx, top, bottom, *|
      seen[b] = true
      if refresh
        bx, by = place(cx, top, bottom, placed, boxes)
        placed << [bx, by]
      end
      e = @bars[b]
      if !e || e[0].disposed? || !e[0].bitmap || e[0].bitmap.disposed?
        e[0].dispose if e && e[0] && !e[0].disposed?
        e = @bars[b] = [make_bar_sprite, nil, nil, hp.to_f, nil, nil]
      end
      is_focus = b.equal?(focused)
      trail = e[3] || hp.to_f
      trail = (hp >= trail) ? hp.to_f : RB::UI::Anim.approach(trail, hp.to_f, 0.16, 0.5)
      t_key = trail.round
      if e[1] != hp || e[2] != maxhp || e[4] != t_key || e[5] != is_focus
        e[1] = hp; e[2] = maxhp; e[3] = trail; e[4] = t_key; e[5] = is_focus
        redraw(e[0].bitmap, b, hp, maxhp, trail, is_focus)
      else
        e[3] = trail
      end
      sp = e[0]; sp.x = bx if refresh; sp.y = by if refresh
      sp.opacity = is_focus ? op : (op * 0.85).round
      sp.visible = true
    end
    @bars.each { |b, e| e[0].visible = false if !seen[b] && e[0] && !e[0].disposed? }
  end

  private

  def make_bar_sprite
    sp = Sprite.new; sp.z = 2500; sp.visible = false
    sp.bitmap = RB::UI::HiRes.bitmap(W, H)
    sp
  end

  def place(cx, top, bottom, placed, boxes)
    ix = (cx - W / 2).clamp(MIN_X, MAX_X); iy = (top - H - 4).clamp(MIN_Y, MAX_Y); fy = (bottom + 4).clamp(MIN_Y, MAX_Y)
    xs = DXS.map { |d| ix + d }
    ys = [iy, iy - SY, iy - SY * 2, iy - SY * 3, iy + SY, fy, fy + SY, MIN_Y]
    placed.each { |px, py| xs.push(px - SX, px + SX); ys.push(py - SY, py + SY) }
    xs = xs.map { |v| v.clamp(MIN_X, MAX_X) }.uniq; ys = ys.map { |v| v.clamp(MIN_Y, MAX_Y) }.uniq
    bx = ix; by = iy; best = Float::INFINITY
    ys.each do |y|
      xs.each do |x|
        next if placed.any? { |px, py| x < px + SX && x + SX > px && y < py + SY && y + SY > py }
        s = (x - ix).abs * 1.4 + (y - iy).abs + (y > iy ? 12 : 0)
        boxes.each { |l, t, r, f| s += 26 if x < r && x + W > l && y < f && y + H > t }
        best, bx, by = s, x, y if s < best
      end
    end
    [bx, by]
  end

  def redraw(bmp, battler, hp, maxhp, trail, focused)
    bmp.clear
    t = RB::UI::Theme
    ratio = maxhp > 0 ? hp.to_f / maxhp : 0.0
    t_ratio = maxhp > 0 ? trail.to_f / maxhp : ratio

    if focused
      num = maxhp >= 100_000 ? "#{[hp * 100 / maxhp, 1].max}%" : "#{hp} / #{maxhp}"
      RB::UI::Draw.ink_wash(bmp, 8, 0, W - 16, 16, alpha: 222, accent: :none)
      RB::UI::Type.draw(bmp, 4, 0, W - 8, 15, num, 1, size: 12, role: :num, color: t::PAPER_BRIGHT)
      bw = W - 16
      bx = 8; by = 18
      bmp.fill_rect(bx, by, bw, 6, t::INK_DEEP)
      if t_ratio > ratio
        tw = ((bw - 2) * t_ratio.clamp(0.0, 1.0)).round
        bmp.fill_rect(bx + 1, by + 1, tw, 4, t::HP_TRAIL) if tw > 0
      end
      fw = ratio > 0 ? ((bw - 2) * ratio).round.clamp(1, bw - 2) : 0
      fw = bw - 3 if ratio < 1.0 && fw == bw - 2 && bw > 3
      bmp.fill_rect(bx + 1, by + 1, fw, 4, t::VERMILION_CORE) if fw > 0
      bmp.fill_rect(bx + 1, by + 1, fw, 1, t::VERMILION_BRIGHT) if fw > 0
    else
      # 未选中敌人：轻盈低干扰细血线（无冗余黑底框），保留变化可感性
      bw = 68
      bx = (W - bw) / 2
      by = 19
      bmp.fill_rect(bx, by, bw, 5, t.with_alpha(t::INK_DEEP, 200))
      if t_ratio > ratio
        tw = ((bw - 2) * t_ratio.clamp(0.0, 1.0)).round
        bmp.fill_rect(bx + 1, by + 1, tw, 3, t::HP_TRAIL) if tw > 0
      end
      fw = ratio > 0 ? ((bw - 2) * ratio).round.clamp(1, bw - 2) : 0
      fw = bw - 3 if ratio < 1.0 && fw == bw - 2 && bw > 3
      bmp.fill_rect(bx + 1, by + 1, fw, 3, t::VERMILION_DARK) if fw > 0
      bmp.fill_rect(bx + 1, by + 1, fw, 1, t::VERMILION_CORE) if fw > 0
    end
  end
end

# ─────────────────────────────────────────────────────────────
# 战斗内 Help / Skill / Item 轻透水墨卷选单（保留上方战场视野）
# ─────────────────────────────────────────────────────────────
class Window_Help < Window_Base
  alias rb_ui_help_init initialize
  def initialize
    rb_ui_help_init
    if ($game_temp && $game_temp.in_battle) || $scene.is_a?(Scene_Battle)
      self.x = 12; self.y = 132; self.width = 616; self.height = 38
      self.contents.dispose if self.contents && !self.contents.disposed?
      self.contents = Bitmap.new(1, 1)
      self.contents_opacity = 0
      self.opacity = 0; self.back_opacity = 0; self.z = 9998
      @rb_battle_sp = Sprite.new
      @rb_battle_sp.x = 12; @rb_battle_sp.y = 132; @rb_battle_sp.z = 9999
      @rb_battle_sp.visible = false
      @rb_battle_sp.bitmap = RB::UI::HiRes.bitmap(616, 38)
      @rb_compact_mode = nil
    end
  end

  def rb_compact_target_bar?
    return false unless $scene.is_a?(Scene_Battle)
    sw = $scene.instance_variable_get(:@skill_window)
    iw = $scene.instance_variable_get(:@item_window)
    !(sw && !sw.disposed? && sw.visible) && !(iw && !iw.disposed? && iw.visible)
  end

  def rb_sync_help_geom
    return unless @rb_battle_sp && !@rb_battle_sp.disposed?
    compact = rb_compact_target_bar?
    if @rb_compact_mode != compact
      @rb_compact_mode = compact
      @text = nil
      @actor = nil
      w = compact ? 340 : 456
      h = compact ? 34 : 38
      self.x = compact ? 130 : 12
      self.y = compact ? 40 : 132
      self.width = w
      self.height = h
      @rb_battle_sp.x = self.x
      @rb_battle_sp.y = self.y
      @rb_battle_sp.bitmap.dispose if @rb_battle_sp.bitmap && !@rb_battle_sp.bitmap.disposed?
      @rb_battle_sp.bitmap = RB::UI::HiRes.bitmap(w, h)
    end
  end

  alias rb_ui_help_disp dispose
  def dispose
    if @rb_battle_sp && !@rb_battle_sp.disposed?
      @rb_battle_sp.bitmap.dispose if @rb_battle_sp.bitmap && !@rb_battle_sp.bitmap.disposed?
      @rb_battle_sp.dispose
    end
    rb_ui_help_disp
  end

  alias rb_ui_help_set_text set_text
  def set_text(text, align = 0)
    if @rb_battle_sp && !@rb_battle_sp.disposed?
      rb_sync_help_geom
      if text != @text || align != @align
        b = @rb_battle_sp.bitmap
        b.clear
        w, h = b.width, b.height
        RB::UI::Draw.ink_wash(b, 0, 0, w, h, alpha: 215, accent: :top)
        eff_align = @rb_compact_mode ? 1 : align
        RB::UI::Type.draw(b, 16, (h - 22) / 2, w - 32, 22, text.to_s, eff_align,
                          size: 15, role: :body, color: RB::UI::Theme::PAPER_WHITE)
        @text = text; @align = align; @actor = nil
      end
      self.visible = true
      @rb_battle_sp.visible = true
    else
      rb_ui_help_set_text(text, align)
    end
  end

  alias rb_ui_help_set_actor set_actor
  def set_actor(actor)
    if @rb_battle_sp && !@rb_battle_sp.disposed?
      rb_sync_help_geom
      if actor != @actor
        b = @rb_battle_sp.bitmap
        b.clear
        t = RB::UI::Theme
        w, h = b.width, b.height
        RB::UI::Draw.ink_wash(b, 0, 0, w, h, alpha: 215, accent: :top)
        st = make_battler_state_text(actor, 140, true)
        txt = "#{actor.name}   #{st}   生命 #{actor.hp}/#{actor.maxhp}   杀气 #{actor.sp}/#{actor.maxsp}"
        RB::UI::Type.draw(b, 16, (h - 22) / 2, w - 32, 22, txt, 1,
                          size: 15, role: :body, color: t::PAPER_WHITE)
        @actor = actor; @text = nil
      end
      self.visible = true
      @rb_battle_sp.visible = true
    else
      rb_ui_help_set_actor(actor)
    end
  end

  alias rb_ui_help_update update
  def update
    rb_ui_help_update
    @rb_battle_sp.visible = self.visible if @rb_battle_sp && !@rb_battle_sp.disposed?
  end
end

class Window_Skill < Window_Selectable
  alias rb_ui_skill_init initialize
  def initialize(actor)
    rb_ui_skill_init(actor)
    if $game_temp && $game_temp.in_battle
      self.x = 12; self.y = 176; self.width = 456; self.height = 196
      self.opacity = 0; self.back_opacity = 0; self.z = 9999
      @rb_bg = RB::UI::PanelSprite.new(self.z - 2)
      @rb_bg.set(self.x, self.y, self.width, self.height,
                 bg: RB::UI::Theme.with_alpha(RB::UI::Theme::INK_BASE, 236), corners: true, accent: :top)
      @rb_hl = Sprite.new; @rb_hl.z = self.z - 1
      @rb_hl.bitmap = RB::UI::HiRes.bitmap(210, 30)
      RB::UI::Draw.brush_focus(@rb_hl.bitmap, 0, 0, 210, 30, scar_w: 64)
      refresh
      self.index = 0
    end
  end

  alias rb_ui_skill_disp dispose
  def dispose
    @rb_bg.dispose if @rb_bg && !@rb_bg.disposed?
    if @rb_hl && !@rb_hl.disposed?
      @rb_hl.bitmap.dispose if @rb_hl.bitmap && !@rb_hl.bitmap.disposed?
      @rb_hl.dispose
    end
    rb_ui_skill_disp
  end

  alias rb_ui_skill_draw draw_item
  def draw_item(index)
    unless $game_temp && $game_temp.in_battle && @rb_bg
      return rb_ui_skill_draw(index)
    end
    skill = @data[index]
    usable = @actor.skill_can_use?(skill.id)
    col = usable ? RB::UI::Theme::PAPER_WHITE : RB::UI::Theme::PAPER_DIM
    sp_col = usable ? RB::UI::Theme::GOLD_MUTED : RB::UI::Theme::PAPER_DIM
    x = 2 + index % 2 * 212
    y = index / 2 * 32
    bitmap = RPG::Cache.icon(skill.icon_name)
    self.contents.blt(x + 20, y + 4, bitmap, Rect.new(0, 0, 24, 24), usable ? 255 : 115)
    RB::UI::Type.draw(self.contents, x + 48, y + 2, 102, 28, skill.name, 0, size: 15, role: :heading, color: col)
    RB::UI::Type.draw(self.contents, x + 150, y + 2, 52, 28, "#{skill.sp_cost}气", 2, size: 12, role: :num, color: sp_col)
  end

  alias rb_ui_skill_cursor update_cursor_rect
  def update_cursor_rect
    return rb_ui_skill_cursor unless @rb_hl && !@rb_hl.disposed?
    self.cursor_rect.empty
    if @index >= 0 && @item_max > 0
      row = @index / @column_max
      self.top_row = row if row < self.top_row
      self.top_row = row - (self.page_row_max - 1) if row > self.top_row + (self.page_row_max - 1)
      @rb_hl.x = self.x + 14 + (@index % 2) * 212
      @rb_hl.y = self.y + 16 + row * 32 - self.oy + 1
      @rb_hl.visible = self.visible
    else
      @rb_hl.visible = false
    end
  end

  alias rb_ui_skill_update update
  def update
    rb_ui_skill_update
    @rb_bg.visible = self.visible if @rb_bg && !@rb_bg.disposed?
    @rb_hl.visible = (self.visible && @index >= 0 && @item_max > 0) if @rb_hl && !@rb_hl.disposed?
  end
end

class Window_Item < Window_Selectable
  alias rb_ui_item_init initialize
  def initialize
    rb_ui_item_init
    if $game_temp && $game_temp.in_battle
      self.x = 12; self.y = 176; self.width = 456; self.height = 196
      self.opacity = 0; self.back_opacity = 0; self.z = 9999
      @rb_bg = RB::UI::PanelSprite.new(self.z - 2)
      @rb_bg.set(self.x, self.y, self.width, self.height,
                 bg: RB::UI::Theme.with_alpha(RB::UI::Theme::INK_BASE, 236), corners: true, accent: :top)
      @rb_hl = Sprite.new; @rb_hl.z = self.z - 1
      @rb_hl.bitmap = RB::UI::HiRes.bitmap(210, 30)
      RB::UI::Draw.brush_focus(@rb_hl.bitmap, 0, 0, 210, 30, scar_w: 64)
      refresh
      self.index = 0
    end
  end

  alias rb_ui_item_disp dispose
  def dispose
    @rb_bg.dispose if @rb_bg && !@rb_bg.disposed?
    if @rb_hl && !@rb_hl.disposed?
      @rb_hl.bitmap.dispose if @rb_hl.bitmap && !@rb_hl.bitmap.disposed?
      @rb_hl.dispose
    end
    rb_ui_item_disp
  end

  alias rb_ui_item_draw draw_item
  def draw_item(index)
    unless $game_temp && $game_temp.in_battle && @rb_bg
      return rb_ui_item_draw(index)
    end
    item = @data[index]
    number = case item
             when RPG::Item then $game_party.item_number(item.id)
             when RPG::Weapon then $game_party.weapon_number(item.id)
             when RPG::Armor then $game_party.armor_number(item.id)
             else 0
             end
    usable = item.is_a?(RPG::Item) && $game_party.item_can_use?(item.id)
    col = usable ? RB::UI::Theme::PAPER_WHITE : RB::UI::Theme::PAPER_DIM
    x = 2 + index % 2 * 212
    y = index / 2 * 32
    bitmap = RPG::Cache.icon(item.icon_name)
    self.contents.blt(x + 20, y + 4, bitmap, Rect.new(0, 0, 24, 24), usable ? 255 : 115)
    RB::UI::Type.draw(self.contents, x + 48, y + 2, 114, 28, item.name, 0, size: 15, role: :heading, color: col)
    RB::UI::Type.draw(self.contents, x + 162, y + 2, 40, 28, "×#{number}", 2, size: 12, role: :num, color: RB::UI::Theme::GOLD_MUTED)
  end

  alias rb_ui_item_cursor update_cursor_rect
  def update_cursor_rect
    return rb_ui_item_cursor unless @rb_hl && !@rb_hl.disposed?
    self.cursor_rect.empty
    if @index >= 0 && @item_max > 0
      row = @index / @column_max
      self.top_row = row if row < self.top_row
      self.top_row = row - (self.page_row_max - 1) if row > self.top_row + (self.page_row_max - 1)
      @rb_hl.x = self.x + 14 + (@index % 2) * 212
      @rb_hl.y = self.y + 16 + row * 32 - self.oy + 1
      @rb_hl.visible = self.visible
    else
      @rb_hl.visible = false
    end
  end

  alias rb_ui_item_update update
  def update
    rb_ui_item_update
    @rb_bg.visible = self.visible if @rb_bg && !@rb_bg.disposed?
    @rb_hl.visible = (self.visible && @index >= 0 && @item_max > 0) if @rb_hl && !@rb_hl.disposed?
  end
end

# ─────────────────────────────────────────────────────────────
# 手绘剑意准星（symbols/target_brush_mark.png）
# ─────────────────────────────────────────────────────────────
class Arrow_Base < Sprite
  def initialize(viewport)
    super(viewport)
    self.bitmap = make_reticle_bitmap
    self.ox = self.bitmap.width / 2
    self.oy = self.bitmap.height / 2
    self.z = 9999
    @blink_count = 0
    @index = 0
    @help_window = nil
    update
  end

  def dispose
    self.bitmap.dispose if self.bitmap && !self.bitmap.disposed?
    super
  end

  def update
    @blink_count = (@blink_count + 1) % 32
    @bob_y = RB::UI::Anim.enabled? ? (Math.sin(@blink_count * Math::PI / 16.0) * 2.5).round : 0
    update_help if @help_window != nil
  end

  private

  def make_reticle_bitmap
    src = RB::UI::Assets.get("symbols/target_brush_mark.png")
    if src && !src.disposed?
      b = RB::UI::HiRes.bitmap(src.width, src.height)
      b.blt(0, 0, src, Rect.new(0, 0, src.width, src.height))
      return b
    end
    b = RB::UI::HiRes.bitmap(28, 28)
    t = RB::UI::Theme
    cx = 14
    10.times do |y|
      hw = y <= 4 ? y + 1 : 10 - y
      b.fill_rect(cx - hw, 3 + y, hw * 2, 1, t::VERMILION_CORE)
    end
    b
  end
end

class Arrow_Enemy < Arrow_Base
  def update
    super
    $game_troop.enemies.size.times do
      break if self.enemy && self.enemy.exist?
      @index = (@index + 1) % $game_troop.enemies.size
    end
    if Input.repeat?(Input::RIGHT) || Input.repeat?(Input::DOWN)
      $game_system.se_play($data_system.cursor_se)
      $game_troop.enemies.size.times do
        @index = (@index + 1) % $game_troop.enemies.size
        break if self.enemy && self.enemy.exist?
      end
    end
    if Input.repeat?(Input::LEFT) || Input.repeat?(Input::UP)
      $game_system.se_play($data_system.cursor_se)
      $game_troop.enemies.size.times do
        @index = (@index + $game_troop.enemies.size - 1) % $game_troop.enemies.size
        break if self.enemy && self.enemy.exist?
      end
    end
    if RB.option('Mouse', true) && Input.rb_mouse_in? && $scene.is_a?(Scene_Battle)
      ss = $scene.instance_variable_get(:@spriteset)
      es = ss && ss.instance_variable_get(:@enemy_sprites)
      if es.is_a?(Array)
        mx, my = Input.mouse_x, Input.mouse_y
        es.each_with_index do |sp, i|
          next unless sp && !sp.disposed? && sp.visible && sp.battler && sp.battler.exist?
          sr = sp.src_rect
          l = sp.x - sp.ox; t_y = sp.y - sp.oy
          if mx.between?(l, l + sr.width) && my.between?(t_y, t_y + sr.height)
            if @index != i && Input.rb_mouse[2]
              $game_system.se_play($data_system.cursor_se)
              @index = i
            end
            if RB.mouse_click?
              RB.consume_click
              @index = i
              Input.rb_emit_c
            end
            break
          end
        end
      end
    end
    if self.enemy != nil
      tx = self.enemy.screen_x
      ty = self.enemy.screen_y - 70
      if $scene.is_a?(Scene_Battle)
        ss = $scene.instance_variable_get(:@spriteset)
        es = ss && ss.instance_variable_get(:@enemy_sprites)
        sp = es.is_a?(Array) && es.find { |s| s && !s.disposed? && s.battler.equal?(self.enemy) }
        if sp && sp.bitmap && !sp.bitmap.disposed?
          fw = sp.src_rect.width.to_i
          fh = sp.src_rect.height.to_i
          tx = (sp.x - sp.ox + fw / 2).to_i if fw > 0
          ty = (sp.y - sp.oy + fh * 0.45).to_i if fh > 0
        end
      end
      self.x = tx.clamp(24, 616)
      self.y = (ty + (@bob_y || 0)).clamp(62, 368)
      self.z = self.enemy.screen_z + 150
    end
  end
end

class Arrow_Actor < Arrow_Base
  def update
    super
    if Input.repeat?(Input::RIGHT) || Input.repeat?(Input::DOWN)
      $game_system.se_play($data_system.cursor_se)
      @index = (@index + 1) % $game_party.actors.size
    end
    if Input.repeat?(Input::LEFT) || Input.repeat?(Input::UP)
      $game_system.se_play($data_system.cursor_se)
      @index = (@index + $game_party.actors.size - 1) % $game_party.actors.size
    end
    if self.actor != nil
      tx = self.actor.screen_x
      ty = self.actor.screen_y - 70
      if $scene.is_a?(Scene_Battle)
        ss = $scene.instance_variable_get(:@spriteset)
        as = ss && ss.instance_variable_get(:@actor_sprites)
        sp = as.is_a?(Array) && as.find { |s| s && !s.disposed? && s.battler.equal?(self.actor) }
        if sp && sp.bitmap && !sp.bitmap.disposed?
          fw = sp.src_rect.width.to_i
          fh = sp.src_rect.height.to_i
          tx = (sp.x - sp.ox + fw / 2).to_i if fw > 0
          ty = (sp.y - sp.oy + fh * 0.42).to_i if fh > 0
        end
      end
      self.x = tx.clamp(24, 616)
      self.y = (ty + (@bob_y || 0)).clamp(62, 368)
      self.z = 9999
    end
  end
end

# ─────────────────────────────────────────────────────────────
# 战斗伤害数字与会心一击样式统一（数值用黑体，会心用行楷）
# ─────────────────────────────────────────────────────────────
module RPG
  class Sprite < ::Sprite
    def damage(value, critical)
      dispose_damage
      damage_string = value.is_a?(Numeric) ? value.abs.to_s : value.to_s
      bitmap = RB::UI::HiRes.bitmap(172, 56)
      bitmap.font.name = RB::UI::Type.font_name(:num)
      bitmap.font.size = critical ? 30 : 27
      bitmap.font.bold = true
      t = RB::UI::Theme
      [[-1, 0], [1, 0], [0, -1], [0, 1], [1, 1]].each do |ox, oy|
        bitmap.font.color = t::INK_DEEP
        bitmap.draw_text(ox, 18 + oy, 172, 36, damage_string, 1)
      end
      bitmap.font.color = if value.is_a?(Numeric) && value < 0
                            t::HEAL_JADE
                          elsif value.is_a?(Numeric) && critical
                            t::VERMILION_BRIGHT
                          elsif !value.is_a?(Numeric)
                            t::PAPER_MUTED
                          else
                            t::PAPER_BRIGHT
                          end
      bitmap.draw_text(0, 18, 172, 36, damage_string, 1)

      if critical
        bitmap.font.name = RB::UI::Type.font_name(:inscription)
        bitmap.font.size = 20
        bitmap.font.bold = false
        [[-1, 0], [1, 0], [0, -1], [0, 1]].each do |ox, oy|
          bitmap.font.color = t::INK_DEEP
          bitmap.draw_text(ox, oy, 172, 24, "会心一击", 1)
        end
        bitmap.font.color = t::GOLD_TEXT
        bitmap.draw_text(0, 0, 172, 24, "会心一击", 1)
      end

      @_damage_sprite = ::Sprite.new(self.viewport)
      @_damage_sprite.bitmap = bitmap
      @_damage_sprite.ox = 86
      @_damage_sprite.oy = 26
      @_damage_sprite.x = self.x
      @_damage_sprite.x -= self.bitmap.width / 2 - 60 if @battler.is_a?(Game_Actor)
      @_damage_sprite.x -= self.bitmap.width / 2 - 100 if @battler.is_a?(Game_Enemy)
      @_damage_sprite.y = self.y - self.oy / 2 - 46
      @_damage_sprite.y = self.y - self.oy / 2 if @battler.is_a?(Game_Actor)
      @_damage_sprite.z = 5000
      @_damage_duration = 40
    end
  end
end

# ─────────────────────────────────────────────────────────────
# Scene_Battle 接管：底部墨雾 + 无框开放指令 + 右上极简徽标与悬停说明
# ─────────────────────────────────────────────────────────────
class Scene_Battle
  def rb_focused_enemy
    return @enemy_arrow.enemy if @enemy_arrow && !@enemy_arrow.disposed? && @enemy_arrow.visible
    nil
  end

  alias rb_ui_start_phase1 start_phase1
  def start_phase1
    if @actor_command_window && !@actor_command_window.is_a?(RB::UI::BattleCommandBar)
      @actor_command_window.dispose unless @actor_command_window.disposed?
      @actor_command_window = RB::UI::BattleCommandBar.new
    end
    if !@rb_bottom_mist || @rb_bottom_mist.disposed?
      @rb_bottom_mist = Sprite.new
      @rb_bottom_mist.x = 0
      @rb_bottom_mist.y = 354
      @rb_bottom_mist.z = 3200
      @rb_bottom_mist.bitmap = RB::UI::HiRes.bitmap(640, 126)
      RB::UI::Draw.bottom_mist(@rb_bottom_mist.bitmap, 0, 0, 640, 126, max_alpha: 234)
    end
    if @rb_panel && !@rb_panel.disposed?
      @rb_panel.bitmap.dispose if @rb_panel.bitmap && !@rb_panel.bitmap.disposed?
      @rb_panel.bitmap = RB::UI::HiRes.bitmap(236, 54)
      @rb_panel.x = 396
      @rb_panel.y = 8
      @rb_last = nil
    end
    rb_ui_start_phase1
  end

  alias rb_ui_battle_main main
  def main
    @rb_retry_snapshot, @rb_retry_meta = Scene_Battle.capture_prebattle_snapshot unless $BTEST
    rb_ui_battle_main
  ensure
    if @rb_bottom_mist && !@rb_bottom_mist.disposed?
      @rb_bottom_mist.bitmap.dispose if @rb_bottom_mist.bitmap && !@rb_bottom_mist.bitmap.disposed?
      @rb_bottom_mist.dispose
    end
  end

  def self.capture_prebattle_snapshot
    return [nil, nil] unless $game_system && $game_party && $game_temp
    snap = Marshal.dump([
      $game_system, $game_switches, $game_variables, $game_self_switches,
      $game_screen, $game_actors, $game_party, $game_map, $game_player,
      Graphics.frame_count
    ])
    meta = {
      troop_id:    $game_temp.battle_troop_id,
      can_escape:  $game_temp.battle_can_escape,
      can_lose:    $game_temp.battle_can_lose,
      map_bgm:     $game_temp.map_bgm,
      battle_proc: $game_temp.battle_proc
    }
    [snap, meta]
  rescue StandardError
    [nil, nil]
  end

  def self.restore_prebattle_snapshot(snap, meta)
    return false unless snap && meta
    objs = Marshal.load(snap)
    $game_system, $game_switches, $game_variables, $game_self_switches,
      $game_screen, $game_actors, $game_party, $game_map, $game_player,
      fc = objs
    Graphics.frame_count = fc.to_i
    $game_temp = Game_Temp.new
    $game_temp.battle_troop_id   = meta[:troop_id]
    $game_temp.battle_can_escape = meta[:can_escape]
    $game_temp.battle_can_lose   = meta[:can_lose]
    $game_temp.map_bgm           = meta[:map_bgm]
    $game_temp.battle_proc       = meta[:battle_proc]
    $game_temp.gameover          = false
    $game_temp.in_battle         = false
    $game_party.refresh if $game_party.respond_to?(:refresh)
    $game_system.bgm_play($game_system.battle_bgm) if $game_system.respond_to?(:battle_bgm) && $game_system.battle_bgm
    true
  rescue StandardError
    false
  end

  def self.latest_valid_save_path
    cands = []
    if defined?(RB::Saves)
      cands << RB::Saves::AUTO if RB::Saves.valid?(RB::Saves::AUTO)
      cands << RB::Saves::QUICK if RB::Saves.valid?(RB::Saves::QUICK)
    end
    12.times do |i|
      p = "Save/Yuxue1_#{i}.rxdata"
      if FileTest.exist?(p) && (!defined?(RB::Saves) || RB::Saves.valid?(p))
        cands << p
      end
    end
    cands.max_by { |p| File.mtime(p) rescue Time.at(0) }
  end

  def rb_commands
    return if !@rb_panel || @rb_panel.disposed?
    x, y = Input.mouse_x - 396, Input.mouse_y - 8
    in_row = RB.option('Mouse', true) && Input.rb_mouse_in? && y.between?(0, 30) && x.between?(92, 235)
    hover = if in_row
              x < 164 ? :auto : :speed
            else
              nil
            end
    clicked = RB.mouse_click? && in_row
    RB.consume_click if clicked
    if RB.hit?(0x75) || (clicked && hover == :auto)
      @rb_auto = !@rb_auto
      @rb_wait = 15
    end
    pick = (1..3).find { |i| RB.edge?(29 + i) || RB.edge?(88 + i) }
    if pick
      RB::FX.speed = pick
    elsif RB.hit?(0x76) || (clicked && hover == :speed)
      RB::FX.speed = RB::FX.speed % 3 + 1
    end
    speed = RB::FX.mult == 3 ? 3 : RB::FX.speed
    return if @rb_last == [@rb_auto, speed, hover, RB.font]
    @rb_last = [@rb_auto, speed, hover, RB.font]

    b = @rb_panel.bitmap
    b.clear
    t = RB::UI::Theme

    # 柔和墨云底（仅承托右上图标，确保亮色石墙背景上清晰可读，无硬矩形边框）
    RB::UI::Draw.ink_wash(b, 86, 1, 148, 28, alpha: 205, accent: :none)
    RB::UI::Assets.blit_fit(b, 84, 0, 152, 30, "brushes/focus_ink_sweep.png", 160)

    # F6 自动战斗图标（以旧金选中态区分，严禁叠加红色方印）
    RB::UI::Assets.blit_fit(b, 98, 6, 18, 18, "symbols/battle_auto_glyph.png", @rb_auto ? 255 : 165)
    RB::UI::Type.draw(b, 120, 6, 40, 18, @rb_auto ? '自动' : '手操', 0, size: 13, role: :body,
                      color: @rb_auto ? t::GOLD_TEXT : t::PAPER_MUTED)

    # F7 倍速图标与数字（无红底块）
    RB::UI::Assets.blit_fit(b, 168, 6, 18, 18, "symbols/battle_speed_glyph.png", speed > 1 ? 255 : 185)
    RB::UI::Type.draw(b, 190, 6, 40, 18, "#{speed}×", 0, size: 14, role: :num,
                      color: speed > 1 ? t::GOLD_TEXT : t::PAPER_BRIGHT)

    # 鼠标悬停时展开克制单行提示
    if hover
      tip = hover == :auto ? '[F6] 切换自动出招' : "[F7] 切换战斗倍速 (#{speed}×)"
      RB::UI::Draw.ink_wash(b, 36, 32, 198, 22, alpha: 205, accent: :none)
      RB::UI::Type.draw(b, 40, 34, 190, 18, tip, 2, size: 12, role: :body, color: t::PAPER_WHITE)
    end
  end

  alias rb_ui_battle_update update
  def update
    rb_ui_battle_update
    if !$BTEST && $scene.is_a?(Scene_Gameover) && @rb_retry_snapshot && @rb_retry_meta && !@rb_retry_meta[:can_lose]
      handle_battle_defeat_modal
      return
    end
    hide = (@phase == 5) || ($game_temp && $game_temp.message_window_showing)
    if @rb_panel && !@rb_panel.disposed?
      @rb_panel.visible = !hide
    end
    if @rb_bottom_mist && !@rb_bottom_mist.disposed?
      @rb_bottom_mist.visible = (@phase != 5)
    end
  end

  def handle_battle_defeat_modal
    save_path = Scene_Battle.latest_valid_save_path
    choice = RB::UI::BattleDefeatModal.new(save_available: !save_path.nil?, z: 26000).run
    case choice
    when :retry
      if Scene_Battle.restore_prebattle_snapshot(@rb_retry_snapshot, @rb_retry_meta)
        RB.toast('已还原战前契机，再战此局')
        $scene = Scene_Battle.new
      else
        $game_temp.gameover = true
        $scene = Scene_Gameover.new
      end
    when :load
      if save_path && defined?(RB::Saves) && RB::Saves.restore(save_path)
        RB.toast('已读回最近可用存档')
      elsif save_path
        $scene = Scene_Load.new
      else
        $scene = Scene_Title.new
      end
    else
      $game_temp.gameover = false
      $game_temp.in_battle = false
      Audio.bgm_fade(800)
      Audio.bgs_fade(800)
      Audio.me_fade(800)
      $scene = Scene_Title.new
    end
  end
end

# ─────────────────────────────────────────────────────────────
# Task 11：水墨胜战结算横卷 Window_BattleResult 与 战败重挑战浮层
# ─────────────────────────────────────────────────────────────
class Window_BattleResult < Window_Base
  def initialize(exp, gold, treasures)
    @exp = exp.to_i
    @gold = gold.to_i
    @grouped_drops = []
    (treasures || []).each do |it|
      next unless it
      found = @grouped_drops.find { |g| g[0].class == it.class && g[0].id == it.id }
      if found
        found[1] += 1
      else
        @grouped_drops << [it, 1]
      end
    end
    rows = [@grouped_drops.size, 0].max
    @h_box = 124 + (rows > 0 ? rows * 28 + 14 : 0) + ($level_up == 1 ? 26 : 0)
    @w_box = 360
    # 右偏避让左侧怪物立绘，同时不越界覆盖右侧魂本体
    @x_box = 212
    @y_box = 24
    super(@x_box, @y_box, @w_box, @h_box)
    self.contents = Bitmap.new(1, 1)
    self.opacity = 0
    self.back_opacity = 0
    self.visible = false
    @sp = Sprite.new
    @sp.x = @x_box
    @sp.y = @y_box
    @sp.z = 9998
    @sp.visible = false
    @sp.bitmap = RB::UI::HiRes.bitmap(@w_box, @h_box)
    refresh
  end

  def dispose
    if @sp && !@sp.disposed?
      @sp.bitmap.dispose if @sp.bitmap && !@sp.bitmap.disposed?
      @sp.dispose
    end
    super
  end

  def update
    super
    if @sp && !@sp.disposed?
      @sp.visible = self.visible
      if self.visible && RB.option('Mouse', true) && RB.mouse_click?
        RB.consume_click
        Input.rb_emit_c
      end
    end
  end

  def visible=(v)
    super
    @sp.visible = v if @sp && !@sp.disposed?
  end

  def refresh
    return unless @sp && !@sp.disposed?
    b = @sp.bitmap
    b.clear
    t = RB::UI::Theme
    w, h = @w_box, @h_box
    RB::UI::Draw.ink_wash(b, 0, 0, w, h, alpha: 236, accent: :top, torn: true)
    RB::UI::Draw.seal(b, 22, 17, 13, 235)
    RB::UI::Type.draw(b, 42, 12, 180, 28, '胜负已分 · 战果', 0, size: 20, role: :inscription, color: t::PAPER_BRIGHT)
    RB::UI::Type.draw(b, w - 150, 16, 130, 20, '空格/点击 继行', 2, size: 11, role: :body, color: t::PAPER_MUTED)
    RB::UI::Draw.ink_divider(b, 20, 44, w - 40)

    RB::UI::Type.draw(b, 26, 54, 60, 22, '经验', 0, size: 14, role: :body, color: t::PAPER_MUTED)
    RB::UI::Type.draw(b, 86, 52, 86, 24, "+#{@exp}", 0, size: 17, role: :num, color: t::PAPER_BRIGHT)
    gold_lbl = ($data_system && $data_system.words && !$data_system.words.gold.empty?) ? $data_system.words.gold : '银两'
    RB::UI::Type.draw(b, 196, 54, 64, 22, gold_lbl, 0, size: 14, role: :body, color: t::PAPER_MUTED)
    RB::UI::Type.draw(b, 260, 52, 96, 24, "+#{@gold}", 2, size: 17, role: :num, color: t::GOLD_TEXT)

    cy = 84
    if $level_up == 1
      RB::UI::Draw.badge(b, 26, cy, '境界精进 · 修为晋升', active: true, color: t::GOLD_TEXT)
      cy += 26
    end

    if !@grouped_drops.empty?
      RB::UI::Draw.ink_divider(b, 20, cy + 2, w - 40, 175)
      cy += 12
      @grouped_drops.each do |item, count|
        RB::UI::Draw.item_icon(b, 26, cy + 2, item.icon_name, size: 24, fallback_color: t::HEAL_JADE)
        RB::UI::Type.draw(b, 58, cy + 2, w - 126, 24, item.name, 0, size: 14, role: :heading, color: t::PAPER_WHITE)
        RB::UI::Type.draw(b, w - 68, cy + 3, 44, 22, "×#{count}", 2, size: 13, role: :num, color: t::GOLD_TEXT)
        cy += 28
      end
    else
      RB::UI::Type.draw(b, 26, cy + 2, w - 52, 22, '此战未获额外器物', 0, size: 12, role: :body, color: t::PAPER_DIM)
    end
    RB::UI::Draw.fade_edges(b, 14, 10)
  end
end

module RB
  module UI
    class BattleDefeatModal
      OPTIONS = [
        [:retry, '再 战', '回溯至开战刹那，重定胜负（不重计掉落与剧情变量）'],
        [:load,  '读 档', '启封最近一次已保存之有效档案'],
        [:title, '归 返', '退回标题雨夜界面']
      ].freeze

      attr_reader :result

      def initialize(save_available: true, z: 26000)
        @save_available = save_available
        @index = 0
        @result = nil
        @dim = Sprite.new; @dim.z = z; @dim.bitmap = Bitmap.new(640, 480)
        @dim.bitmap.fill_rect(0, 0, 640, 480, Color.new(12, 10, 12, 224))
        @w, @h = 448, 236
        @x, @y = (640 - @w) / 2, (480 - @h) / 2
        @box = Sprite.new; @box.z = z + 1; @box.x = @x; @box.y = @y; @box.bitmap = RB::UI::HiRes.bitmap(@w, @h)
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
        if Input.repeat?(Input::DOWN)
          play_cursor
          @index = (@index + 1) % OPTIONS.size
          redraw
        elsif Input.repeat?(Input::UP)
          play_cursor
          @index = (@index - 1) % OPTIONS.size
          redraw
        elsif Input.trigger?(Input::B)
          $game_system.se_play($data_system.cursor_se) if $game_system && $data_system
          @index = 0
          confirm_current
        elsif Input.trigger?(Input::C)
          confirm_current
        elsif RB.option('Mouse', true) && Input.rb_mouse_in?
          mx, my = Input.mouse_x - @x, Input.mouse_y - @y
          OPTIONS.each_with_index do |_, i|
            ry = 98 + i * 38
            next unless mx.between?(26, @w - 26) && my.between?(ry, ry + 34)
            if @index != i && Input.rb_mouse[2]
              play_cursor; @index = i; redraw
            end
            if RB.mouse_click?
              RB.consume_click
              @index = i
              confirm_current
            end
            break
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

      def disabled?(i)
        i == 1 && !@save_available
      end

      def confirm_current
        if disabled?(@index)
          $game_system.se_play($data_system.buzzer_se) if $game_system && $data_system
          return
        end
        $game_system.se_play($data_system.decision_se) if $game_system && $data_system
        @result = OPTIONS[@index][0]
      end

      def redraw
        b = @box.bitmap
        b.clear
        t = Theme
        Draw.ink_wash(b, 0, 0, @w, @h, alpha: 242, accent: :top, torn: true)
        Draw.seal(b, 26, 21, 14, 240)
        Type.draw(b, 48, 16, 220, 30, '残 剑 断 魂', 0, size: 24, role: :inscription, color: t::VERMILION_TEXT)
        Type.draw(b, 26, 54, @w - 52, 22, '胜负未止于此，可重定战机或启封旧卷。', 0, size: 13, role: :body, color: t::PAPER_MUTED)
        Draw.ink_divider(b, 22, 82, @w - 44)

        OPTIONS.each_with_index do |(key, lbl, desc), i|
          ry = 96 + i * 38
          sel = (@index == i)
          dis = disabled?(i)
          Draw.brush_focus(b, 22, ry, @w - 44, 34, danger: (key == :retry), scar_w: 76) if sel
          col = dis ? t::PAPER_DIM : (sel ? t::PAPER_BRIGHT : t::PAPER_WHITE)
          Type.draw(b, 38, ry + 5, 84, 24, lbl, 0, size: sel ? 18 : 16, role: sel ? :inscription : :heading, color: col)
          Type.draw(b, 124, ry + 7, @w - 154, 20, dis ? '尚无可用存档' : desc, 2, size: 11, role: :body,
                    color: sel ? t::GOLD_MUTED : t::PAPER_DIM)
        end
        Draw.fade_edges(b, 14, 10)
      end
    end
  end
end
