# frozen_string_literal: true
# 《雨血：死镇 Remastered》v0.3 战斗主界面重制
# 扩大战场可视区域（顶部紧凑控制条 + 底部双浮窗 + 水墨血条/准星/伤害数字）

module RB
  module UI
    class BattleCommandBar
      COMMANDS = [
        ['攻击', '剑刃直击，积蓄杀气'],
        ['技能', '消耗杀气施展招式'],
        ['防御', '凝神架势，减免伤害'],
        ['物品', '取用随身伤药器物'],
        ['撤退', '暂避锋芒，脱离战局']
      ].freeze

      X = 348
      Y = 396
      W = 280
      H = 76
      SLOT_W = 52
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
        @sp.bitmap = Bitmap.new(W + 1, H + 1)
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
        return if !@sp || @sp.disposed?
        @can_escape = $game_temp ? !!$game_temp.battle_can_escape : true
        if @visible
          if @fade == 0
            @fade = RB::UI::Anim.enabled? ? 205 : 255
          else
            @fade = RB::UI::Anim.enabled? ? [@fade + 30, 255].min : 255
          end
        else
          @fade = 0
        end
        @sp.visible = @visible
        @sp.opacity = @fade

        if @sel_x.moving?
          @sel_x.step(0.38, 0.4)
          redraw(force: true)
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
        return unless mx.between?(PAD_X, PAD_X + COMMANDS.size * SLOT_W - 1) && my.between?(4, 48)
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
        key = [@index, @can_escape, RB.font, @sel_x.current.round]
        return if !force && @last_key == key
        @last_key = key
        b = @sp.bitmap
        b.clear
        Draw.panel(b, 0, 0, W, H, bg: Theme::INK_PANEL, border: Theme::ASH_BORDER, corners: true, accent: :top)

        # 滑动朱砂选区底衬
        sx = @sel_x.current.round
        b.fill_rect(sx + 2, 7, SLOT_W - 4, 38, Theme.with_alpha(Theme::VERMILION_DARK, 115))
        b.fill_rect(sx + 2, 7, SLOT_W - 4, 1, Theme::GOLD_LINE)
        b.fill_rect(sx + 2, 43, SLOT_W - 4, 2, Theme::VERMILION)

        COMMANDS.each_with_index do |(lbl, _), i|
          cx = PAD_X + i * SLOT_W
          sel = (i == @index)
          dis = (i == 4 && !@can_escape)
          col = dis ? Theme::PAPER_DIM : (sel ? Theme::PAPER_BRIGHT : Theme::PAPER_MUTED)
          Type.draw(b, cx, 13, SLOT_W, 26, lbl, 1, size: Type::UI, color: col, bold: sel)
          if i < COMMANDS.size - 1
            b.fill_rect(cx + SLOT_W, 13, 1, 24, Theme::ASH_LINE)
          end
        end

        Draw.divider(b, 10, 48, W - 20, accent_w: 24)
        hint = ( @index == 4 && !@can_escape ) ? '此战不可撤退' : COMMANDS[@index][1]
        Type.draw(b, 12, 52, W - 64, 20, hint, 0, size: Type::MICRO, color: Theme::GOLD_MUTED)
        Type.draw(b, W - 56, 52, 44, 20, '← →', 2, size: Type::MICRO, color: Theme::PAPER_DIM)
      end
    end
  end
end

# ─────────────────────────────────────────────────────────────
# 战斗左下角主角状态牌（Window_BattleStatus）
# ─────────────────────────────────────────────────────────────
class Window_BattleStatus < Window_Base
  X = 12
  Y = 396
  W = 326
  H = 76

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
    @card.bitmap = Bitmap.new(W + 1, H + 1)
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
    target_op = ($game_temp && $game_temp.battle_main_phase) ? 215 : 255
    if @card.opacity != target_op
      step = RB::UI::Anim.enabled? ? 10 : 255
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
    RB::UI::Draw.panel(b, 0, 0, W, H, bg: t::INK_PANEL, border: t::ASH_BORDER, corners: true, accent: :left)

    # 头像（精准裁切 魂_head.png 顶部黑条）
    head_path = "Graphics/Battlers/#{actor.name}_head.png"
    head_path = "Graphics/Battlers/#{actor.name}_Head.png" unless FileTest.exist?(head_path)
    if FileTest.exist?(head_path)
      hb = Bitmap.new(head_path)
      begin
        sr = hb.height >= 100 ? Rect.new(2, 16, hb.width - 4, hb.height - 18) : nil
        RB::UI::Draw.portrait_frame(b, 8, 6, 58, 64, hb, src_rect: sr)
      ensure
        hb.dispose
      end
    else
      RB::UI::Draw.portrait_frame(b, 8, 6, 58, 64, nil)
    end

    # 名称、等级、状态徽标
    RB::UI::Type.draw(b, 76, 5, 64, 22, actor.name, 0, size: 17, color: t::PAPER_BRIGHT, bold: true)
    RB::UI::Type.draw(b, 108, 7, 56, 18, "Lv.#{actor.level}", 0, size: 12, color: t::GOLD_MUTED)
    bx = 166
    if @level_up_flags[0]
      bx += RB::UI::Draw.badge(b, bx, 6, '升级', active: true, color: t::GOLD_TEXT) + 4
    else
      states.first(2).each do |sid|
        st = $data_states[sid]
        next unless st
        is_counter = (sid == 20 || sid == 26)
        bx += RB::UI::Draw.badge(b, bx, 6, st.name, active: is_counter,
                                 color: is_counter ? t::GOLD_TEXT : t::PAPER_WHITE) + 4
      end
    end

    # 生命条
    hp_col = actor.hp == 0 ? t::VERMILION_BRIGHT : (actor.hp <= actor.maxhp / 4 ? t::CRISIS_AMBER : t::PAPER_BRIGHT)
    RB::UI::Type.draw(b, 76, 28, 34, 18, '生命', 0, size: 13, color: t::PAPER_MUTED)
    RB::UI::Draw.bar(b, 112, 32, 130, 9, @hp_smooth.current, trail_ratio: @hp_trail.current, style: :hp)
    RB::UI::Type.draw(b, 246, 28, 72, 18, "#{actor.hp}/#{actor.maxhp}", 2, size: 13, color: hp_col)

    # 杀气条
    sp_col = actor.sp <= actor.maxsp / 4 ? t::CRISIS_AMBER : t::PAPER_WHITE
    RB::UI::Type.draw(b, 76, 50, 34, 18, '杀气', 0, size: 13, color: t::PAPER_MUTED)
    RB::UI::Draw.bar(b, 112, 54, 130, 9, @sp_smooth.current, trail_ratio: @sp_trail.current, style: :sp)
    RB::UI::Type.draw(b, 246, 50, 72, 18, "#{actor.sp}/#{actor.maxsp}", 2, size: 13, color: sp_col)
  end
end

# ─────────────────────────────────────────────────────────────
# 敌人独立血条（视觉统一为水墨朱砂风格，保留 debug_bars 与测试契约）
# ─────────────────────────────────────────────────────────────
class RB::EnemyBars
  %i[W H MIN_X MAX_X MIN_Y MAX_Y SX SY DXS].each { |c| remove_const(c) if const_defined?(c, false) }
  W = 86; H = 26; MIN_X = 6; MAX_X = 634 - W; MIN_Y = 44; MAX_Y = 384 - H
  SX = W + 4; SY = H + 4
  DXS = [0, -24, 24, -48, 48, -76, 76].freeze

  def update(spriteset)
    return if @disposed
    sprites = spriteset && spriteset.instance_variable_get(:@enemy_sprites)
    return @bars.each_value { |e| e[0].visible = false if e[0] && !e[0].disposed? } unless sprites.is_a?(Array)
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
        e = @bars[b] = [make_bar_sprite, nil, nil, hp.to_f]
      end
      trail = e[3] || hp.to_f
      if hp >= trail
        trail = hp.to_f
      else
        trail = RB::UI::Anim.approach(trail, hp.to_f, 0.16, 0.5)
      end
      t_key = trail.round
      if e[1] != hp || e[2] != maxhp || e[4] != t_key
        e[1] = hp; e[2] = maxhp; e[3] = trail; e[4] = t_key
        redraw(e[0].bitmap, hp, maxhp, trail)
      else
        e[3] = trail
      end
      sp = e[0]; sp.x = bx if refresh; sp.y = by if refresh; sp.opacity = op; sp.visible = true
    end
    @bars.each { |b, e| e[0].visible = false if !seen[b] && e[0] && !e[0].disposed? }
  end

  private

  def make_bar_sprite
    sp = Sprite.new; sp.z = 2500; sp.visible = false
    sp.bitmap = Bitmap.new(W, H)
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

  def redraw(bmp, hp, maxhp, trail)
    bmp.clear
    txt = maxhp >= 100_000 ? "#{[hp * 100 / maxhp, 1].max}%" : "#{hp}/#{maxhp}"
    # 半透明深墨底衬 + 1px 描边确保浅色石砖背景上数字清晰
    tw = [RB::UI::Type.measure(bmp, txt, size: 12).width + 10, W - 4].min
    tx = (W - tw) / 2
    bmp.fill_rect(tx, 1, tw, 13, RB::UI::Theme.with_alpha(RB::UI::Theme::INK_BLACK, 180))
    RB::UI::Type.draw(bmp, 0, 0, W, 14, txt, 1, size: 12, color: RB::UI::Theme::PAPER_BRIGHT)
    ratio = maxhp > 0 ? hp.to_f / maxhp : 0.0
    t_ratio = maxhp > 0 ? trail.to_f / maxhp : ratio
    RB::UI::Draw.bar(bmp, 2, 16, W - 4, 8, ratio, trail_ratio: t_ratio, style: :hp)
  end
end

# ─────────────────────────────────────────────────────────────
# 战斗内 Help / Skill / Item 水墨面板适配
# ─────────────────────────────────────────────────────────────
class Window_Help < Window_Base
  alias rb_ui_help_init initialize
  def initialize
    rb_ui_help_init
    if ($game_temp && $game_temp.in_battle) || $scene.is_a?(Scene_Battle)
      self.x = 12; self.y = 46; self.width = 616; self.height = 38
      self.contents.dispose if self.contents && !self.contents.disposed?
      self.contents = Bitmap.new(1, 1)
      self.contents_opacity = 0
      self.opacity = 0; self.back_opacity = 0; self.z = 9998
      @rb_battle_sp = Sprite.new
      @rb_battle_sp.x = 12; @rb_battle_sp.y = 46; @rb_battle_sp.z = 9999
      @rb_battle_sp.visible = false
      @rb_battle_sp.bitmap = Bitmap.new(617, 39)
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
      if text != @text || align != @align
        b = @rb_battle_sp.bitmap
        b.clear
        RB::UI::Draw.panel(b, 0, 0, 616, 38, bg: RB::UI::Theme::INK_PANEL, border: RB::UI::Theme::ASH_BORDER, corners: true, accent: :left)
        RB::UI::Type.draw(b, 14, 7, 588, 24, text.to_s, align, size: RB::UI::Type::UI, color: RB::UI::Theme::PAPER_WHITE)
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
      if actor != @actor
        b = @rb_battle_sp.bitmap
        b.clear
        t = RB::UI::Theme
        RB::UI::Draw.panel(b, 0, 0, 616, 38, bg: t::INK_PANEL, border: t::ASH_BORDER, corners: true, accent: :left)
        st = make_battler_state_text(actor, 140, true)
        txt = "#{actor.name}   #{st}   生命 #{actor.hp}/#{actor.maxhp}   杀气 #{actor.sp}/#{actor.maxsp}"
        RB::UI::Type.draw(b, 14, 7, 588, 24, txt, 1, size: RB::UI::Type::UI, color: t::PAPER_WHITE)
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
      self.x = 12; self.y = 88; self.width = 616; self.height = 224
      self.opacity = 0; self.back_opacity = 0; self.z = 9999
      @rb_bg = RB::UI::PanelSprite.new(self.z - 2)
      @rb_bg.set(self.x, self.y, self.width, self.height,
                 bg: RB::UI::Theme::INK_PANEL, border: RB::UI::Theme::ASH_BORDER, corners: true, accent: :top)
      @rb_hl = Sprite.new; @rb_hl.z = self.z - 1
      @rb_hl.bitmap = Bitmap.new(284, 30)
      RB::UI::Draw.selection_wash(@rb_hl.bitmap, 0, 0, 284, 30, accent: true)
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
    x = 4 + index % 2 * 292
    y = index / 2 * 32
    bitmap = RPG::Cache.icon(skill.icon_name)
    self.contents.blt(x + 4, y + 4, bitmap, Rect.new(0, 0, 24, 24), usable ? 255 : 115)
    RB::UI::Type.draw(self.contents, x + 34, y + 2, 180, 28, skill.name, 0, size: RB::UI::Type::UI, color: col)
    RB::UI::Type.draw(self.contents, x + 216, y + 2, 56, 28, "#{skill.sp_cost} 杀气", 2, size: RB::UI::Type::SUB, color: sp_col)
  end

  alias rb_ui_skill_cursor update_cursor_rect
  def update_cursor_rect
    return rb_ui_skill_cursor unless @rb_hl && !@rb_hl.disposed?
    self.cursor_rect.empty
    if @index >= 0 && @item_max > 0
      row = @index / @column_max
      self.top_row = row if row < self.top_row
      self.top_row = row - (self.page_row_max - 1) if row > self.top_row + (self.page_row_max - 1)
      @rb_hl.x = self.x + 16 + (@index % 2) * 292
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
      self.x = 12; self.y = 88; self.width = 616; self.height = 224
      self.opacity = 0; self.back_opacity = 0; self.z = 9999
      @rb_bg = RB::UI::PanelSprite.new(self.z - 2)
      @rb_bg.set(self.x, self.y, self.width, self.height,
                 bg: RB::UI::Theme::INK_PANEL, border: RB::UI::Theme::ASH_BORDER, corners: true, accent: :top)
      @rb_hl = Sprite.new; @rb_hl.z = self.z - 1
      @rb_hl.bitmap = Bitmap.new(284, 30)
      RB::UI::Draw.selection_wash(@rb_hl.bitmap, 0, 0, 284, 30, accent: true)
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
    x = 4 + index % 2 * 292
    y = index / 2 * 32
    bitmap = RPG::Cache.icon(item.icon_name)
    self.contents.blt(x + 4, y + 4, bitmap, Rect.new(0, 0, 24, 24), usable ? 255 : 115)
    RB::UI::Type.draw(self.contents, x + 34, y + 2, 194, 28, item.name, 0, size: RB::UI::Type::UI, color: col)
    RB::UI::Type.draw(self.contents, x + 230, y + 2, 42, 28, "×#{number}", 2, size: RB::UI::Type::SUB, color: RB::UI::Theme::GOLD_MUTED)
  end

  alias rb_ui_item_cursor update_cursor_rect
  def update_cursor_rect
    return rb_ui_item_cursor unless @rb_hl && !@rb_hl.disposed?
    self.cursor_rect.empty
    if @index >= 0 && @item_max > 0
      row = @index / @column_max
      self.top_row = row if row < self.top_row
      self.top_row = row - (self.page_row_max - 1) if row > self.top_row + (self.page_row_max - 1)
      @rb_hl.x = self.x + 16 + (@index % 2) * 292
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
# 目标选择准星（朱砂菱形剑印，替换默认 Windowskin 方框箭头）
# ─────────────────────────────────────────────────────────────
class Arrow_Base < Sprite
  def initialize(viewport)
    super(viewport)
    self.bitmap = make_reticle_bitmap
    self.ox = 14
    self.oy = 28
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
    @bob_y = RB::UI::Anim.enabled? ? (Math.sin(@blink_count * Math::PI / 16.0) * 3.0).round : 0
    update_help if @help_window != nil
  end

  private

  def make_reticle_bitmap
    b = Bitmap.new(28, 28)
    t = RB::UI::Theme
    cx = 14
    # 下指朱砂剑印菱形准星
    12.times do |y|
      hw = y <= 5 ? y + 1 : 12 - y
      b.fill_rect(cx - hw - 1, 2 + y, (hw + 1) * 2, 1, t::INK_BLACK)
    end
    10.times do |y|
      hw = y <= 4 ? y + 1 : 10 - y
      col = y.between?(3, 6) ? t::VERMILION_BRIGHT : t::VERMILION
      b.fill_rect(cx - hw, 3 + y, hw * 2, 1, col)
    end
    b.fill_rect(cx - 1, 6, 2, 2, t::GOLD_TEXT)
    # 底部小尖刺
    b.fill_rect(cx - 1, 16, 2, 6, t::INK_BLACK)
    b.fill_rect(cx, 16, 1, 5, t::VERMILION_BRIGHT)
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
    # 鼠标悬停/点击敌人切换目标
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
      ty = self.enemy.screen_y - 110
      if $scene.is_a?(Scene_Battle)
        ss = $scene.instance_variable_get(:@spriteset)
        es = ss && ss.instance_variable_get(:@enemy_sprites)
        sp = es.is_a?(Array) && es.find { |s| s && !s.disposed? && s.battler.equal?(self.enemy) }
        if sp && sp.bitmap && !sp.bitmap.disposed?
          fw = sp.src_rect.width.to_i
          fh = sp.src_rect.height.to_i
          tx = (sp.x - sp.ox + fw / 2).to_i if fw > 0
          ty = (sp.y - sp.oy + 12).to_i if fh > 0
        end
      end
      self.x = tx.clamp(20, 620)
      self.y = (ty + (@bob_y || 0)).clamp(62, 372)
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
      ty = self.actor.screen_y - 96
      if $scene.is_a?(Scene_Battle)
        ss = $scene.instance_variable_get(:@spriteset)
        as = ss && ss.instance_variable_get(:@actor_sprites)
        sp = as.is_a?(Array) && as.find { |s| s && !s.disposed? && s.battler.equal?(self.actor) }
        if sp && sp.bitmap && !sp.bitmap.disposed?
          fw = sp.src_rect.width.to_i
          fh = sp.src_rect.height.to_i
          tx = (sp.x - sp.ox + fw / 2).to_i if fw > 0
          ty = (sp.y - sp.oy + 12).to_i if fh > 0
        end
      end
      self.x = tx.clamp(20, 620)
      self.y = (ty + (@bob_y || 0)).clamp(62, 372)
      self.z = 9999
    end
  end
end

# ─────────────────────────────────────────────────────────────
# 战斗伤害数字与会心一击样式统一
# ─────────────────────────────────────────────────────────────
module RPG
  class Sprite < ::Sprite
    def damage(value, critical)
      dispose_damage
      damage_string = value.is_a?(Numeric) ? value.abs.to_s : value.to_s
      bitmap = Bitmap.new(172, 54)
      bitmap.font.name = RB::UI::Type.font_name
      bitmap.font.size = 30
      bitmap.font.bold = true
      t = RB::UI::Theme
      [[-1, 0], [1, 0], [0, -1], [0, 1], [1, 1]].each do |ox, oy|
        bitmap.font.color = t::INK_BLACK
        bitmap.draw_text(ox, 16 + oy, 172, 36, damage_string, 1)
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
      bitmap.draw_text(0, 16, 172, 36, damage_string, 1)

      if critical
        bitmap.font.size = 18
        bitmap.font.bold = true
        [[-1, 0], [1, 0], [0, -1], [0, 1]].each do |ox, oy|
          bitmap.font.color = t::INK_BLACK
          bitmap.draw_text(ox, oy, 172, 22, "会心一击", 1)
        end
        bitmap.font.color = t::GOLD_TEXT
        bitmap.draw_text(0, 0, 172, 22, "会心一击", 1)
      end

      @_damage_sprite = ::Sprite.new(self.viewport)
      @_damage_sprite.bitmap = bitmap
      @_damage_sprite.ox = 86
      @_damage_sprite.oy = 24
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
# Scene_Battle 接管：替换横向行动指令条 & 顶部紧凑控制条
# ─────────────────────────────────────────────────────────────
class Scene_Battle
  alias rb_ui_start_phase1 start_phase1
  def start_phase1
    if @actor_command_window && !@actor_command_window.is_a?(RB::UI::BattleCommandBar)
      @actor_command_window.dispose unless @actor_command_window.disposed?
      @actor_command_window = RB::UI::BattleCommandBar.new
    end
    if @rb_panel && !@rb_panel.disposed?
      @rb_panel.bitmap.dispose if @rb_panel.bitmap && !@rb_panel.bitmap.disposed?
      @rb_panel.bitmap = Bitmap.new(212, 30)
      @rb_panel.x = 416
      @rb_panel.y = 10
      @rb_last = nil
    end
    rb_ui_start_phase1
  end

  def rb_commands
    return if !@rb_panel || @rb_panel.disposed?
    x, y = Input.mouse_x - 416, Input.mouse_y - 10
    clicked = RB.mouse_click? && x.between?(0, 211) && y.between?(0, 29)
    RB.consume_click if clicked
    if RB.hit?(0x75) || (clicked && x < 105)
      @rb_auto = !@rb_auto
      @rb_wait = 15
    end
    pick = (1..3).find { |i| RB.edge?(29 + i) || RB.edge?(88 + i) }
    if clicked && x >= 134
      pick = 1 + (x - 134) / 25
      pick = pick.clamp(1, 3)
    end
    if pick
      RB::FX.speed = pick
    elsif RB.hit?(0x76) || (clicked && x >= 106 && x < 134)
      RB::FX.speed = RB::FX.speed % 3 + 1
    end
    speed = RB::FX.mult == 3 ? 3 : RB::FX.speed
    return if @rb_last == [@rb_auto, speed, RB.font]
    @rb_last = [@rb_auto, speed, RB.font]

    b = @rb_panel.bitmap
    b.clear
    t = RB::UI::Theme
    RB::UI::Draw.panel(b, 0, 0, 212, 30, bg: t::INK_PANEL_SOFT, border: t::ASH_BORDER, corners: false, shadow: false)

    # F6 自动战斗区
    b.fill_rect(2, 2, 102, 26, @rb_auto ? t::VERMILION_DARK : t::INK_DARK)
    b.fill_rect(2, 2, 2, 26, @rb_auto ? t::VERMILION_BRIGHT : t::ASH_CYAN)
    RB::UI::Type.draw(b, 7, 5, 22, 20, 'F6', 0, size: 12, color: t::GOLD_MUTED)
    RB::UI::Type.draw(b, 28, 4, 74, 22, @rb_auto ? '自动 · 开' : '自动 · 关', 1, size: 13,
                      color: @rb_auto ? t::PAPER_BRIGHT : t::PAPER_MUTED, bold: @rb_auto)

    # 分隔线
    b.fill_rect(106, 5, 1, 20, t::ASH_LINE)

    # F7 倍速区
    RB::UI::Type.draw(b, 109, 5, 22, 20, 'F7', 1, size: 12, color: t::GOLD_MUTED)
    3.times do |i|
      bx = 133 + i * 25
      act = (speed == i + 1)
      b.fill_rect(bx, 3, 24, 24, act ? t::VERMILION_DARK : t::INK_DARK)
      b.fill_rect(bx, 25, 24, 2, t::VERMILION) if act
      RB::UI::Type.draw(b, bx, 4, 24, 22, "#{i + 1}×", 1, size: 13,
                        color: act ? t::PAPER_BRIGHT : t::PAPER_MUTED, bold: act)
    end
  end

  alias rb_ui_battle_update update
  def update
    rb_ui_battle_update
    if @rb_panel && !@rb_panel.disposed?
      hide = (@phase == 5) || ($game_temp && $game_temp.message_window_showing)
      @rb_panel.visible = !hide
    end
  end
end
