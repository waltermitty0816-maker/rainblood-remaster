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
    RB::UI::Type.draw(b, 110, 10, 50, 18, "Lv.#{actor.level}", 0, size: 12, role: :num, color: t::GOLD_TEXT, shadow: true)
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
    sp_col = actor.sp <= actor.maxsp / 4 ? t::CRISIS_AMBER : t::PAPER_WHITE
    RB::UI::Draw.bar(b, 78, 62, 160, 10, @sp_smooth.current, trail_ratio: @sp_trail.current, style: :sp)
    RB::UI::Type.draw(b, 242, 60, 76, 18, "#{actor.sp}/#{actor.maxsp}", 2, size: 12, role: :num, color: sp_col, shadow: true)
  end
end

# （RB::EnemyBars 已统一收口至 src/enemy_bars.rb + src/ui/battle_entities.rb，此处不再重复覆盖）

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
      @actor_key = nil
      w = compact ? 300 : 456
      h = compact ? 30 : 38
      self.x = compact ? 14 : 12
      self.y = compact ? 10 : 132
      self.width = w
      self.height = h
      @rb_battle_sp.x = self.x
      @rb_battle_sp.y = self.y
      @rb_battle_sp.bitmap.dispose if @rb_battle_sp.bitmap && !@rb_battle_sp.bitmap.disposed?
      @rb_battle_sp.bitmap = RB::UI::HiRes.bitmap(w, h)
    end
  end

  def visible=(v)
    super(v)
    if @rb_battle_sp && !@rb_battle_sp.disposed?
      @rb_battle_sp.visible = (!!v && (!@text.to_s.empty? || !@actor.nil?))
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
      tstr = text.to_s
      if tstr.strip.empty?
        @text = nil; @actor = nil; @actor_key = nil
        self.visible = false
        @rb_battle_sp.visible = false
        return
      end
      rb_sync_help_geom
      if tstr != @text || align != @align
        b = @rb_battle_sp.bitmap
        b.clear
        w, h = b.width, b.height
        RB::UI::Draw.ink_wash(b, 0, 0, w, h, alpha: 196, accent: :top)
        eff_align = @rb_compact_mode ? 1 : align
        RB::UI::Type.draw(b, 16, (h - 22) / 2, w - 32, 22, tstr, eff_align,
                          size: 15, role: :body, color: RB::UI::Theme::PAPER_WHITE)
        @text = tstr; @align = align; @actor = nil; @actor_key = nil
      end
      self.visible = true
      @rb_battle_sp.visible = true
    else
      rb_ui_help_set_text(text, align)
    end
  end

  # FB-02 方案 A：战斗选敌期间隐藏顶部冗余 Window_Help，由聚焦敌方血条直接承接敌名/状态/血量
  alias rb_ui_help_set_enemy set_enemy
  def set_enemy(enemy)
    if @rb_battle_sp && !@rb_battle_sp.disposed? && $scene.is_a?(Scene_Battle)
      @text = nil
      @actor = nil
      @actor_key = nil
      self.visible = false
      @rb_battle_sp.visible = false
    else
      rb_ui_help_set_enemy(enemy)
    end
  end

  alias rb_ui_help_set_actor set_actor
  def set_actor(actor)
    if @rb_battle_sp && !@rb_battle_sp.disposed?
      rb_sync_help_geom
      single_party = $scene.is_a?(Scene_Battle) && $game_party && $game_party.actors.size <= 1
      act_name = nil
      if single_party
        ab = $scene.instance_variable_get(:@active_battler)
        ca = ab && ab.respond_to?(:current_action) ? ab.current_action : nil
        if ca
          if ca.kind == 1 && ca.skill_id.to_i > 0 && $data_skills[ca.skill_id]
            act_name = $data_skills[ca.skill_id].name
          elsif ca.kind == 2 && ca.item_id.to_i > 0 && $data_items[ca.item_id]
            act_name = $data_items[ca.item_id].name
          end
        end
      end
      key = single_party ? [:single, actor, act_name] : [:multi, actor]
      if key != @actor_key
        b = @rb_battle_sp.bitmap
        b.clear
        t = RB::UI::Theme
        w, h = b.width, b.height
        RB::UI::Draw.ink_wash(b, 0, 0, w, h, alpha: 196, accent: :top)
        txt = if single_party
                act_name ? "施展【#{act_name}】· 对象：#{actor.name}" : "选定对象：#{actor.name}"
              else
                st = make_battler_state_text(actor, 140, true)
                "#{actor.name}   #{st}   生命 #{actor.hp}/#{actor.maxhp}   杀气 #{actor.sp}/#{actor.maxsp}"
              end
        RB::UI::Type.draw(b, 14, (h - 22) / 2, w - 28, 22, txt, 1,
                          size: single_party ? 13 : 15, role: :body, color: t::PAPER_WHITE)
        @actor = actor; @actor_key = key; @text = nil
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
    @rb_battle_sp.visible = (self.visible && (!@text.to_s.empty? || !@actor.nil?)) if @rb_battle_sp && !@rb_battle_sp.disposed?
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
                 bg: RB::UI::Theme.with_alpha(RB::UI::Theme::INK_BASE, 202), corners: true, accent: :top)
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
    sp_col = usable ? RB::UI::Theme::GOLD_TEXT : RB::UI::Theme::PAPER_DIM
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

  def visible=(v)
    super(v)
    @rb_bg.visible = !!v if @rb_bg && !@rb_bg.disposed?
    @rb_hl.visible = (!!v && @index >= 0 && @item_max.to_i > 0) if @rb_hl && !@rb_hl.disposed?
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
                 bg: RB::UI::Theme.with_alpha(RB::UI::Theme::INK_BASE, 202), corners: true, accent: :top)
      @rb_hl = Sprite.new; @rb_hl.z = self.z - 1
      @rb_hl.bitmap = RB::UI::HiRes.bitmap(210, 30)
      RB::UI::Draw.brush_focus(@rb_hl.bitmap, 0, 0, 210, 30, scar_w: 64)
      refresh
      self.index = @item_max > 0 ? 0 : -1
    end
  end

  def visible=(v)
    super(v)
    @rb_bg.visible = !!v if @rb_bg && !@rb_bg.disposed?
    @rb_hl.visible = (!!v && @index >= 0 && @item_max.to_i > 0) if @rb_hl && !@rb_hl.disposed?
  end

  alias rb_ui_item_refresh refresh
  def refresh
    rb_ui_item_refresh
    if $game_temp && $game_temp.in_battle && @rb_bg && @data
      if @data.empty?
        # P2-9：空道具面板收束为单行紧凑墨带，避免大面积空黑框（原版 refresh 在 @item_max==0 时将 contents 置 nil）
        self.height = 68
        @rb_bg.set(self.x, self.y, self.width, 68,
                   bg: RB::UI::Theme.with_alpha(RB::UI::Theme::INK_BASE, 202), corners: true, accent: :top)
        self.contents.dispose if self.contents && !self.contents.disposed?
        self.contents = RB::UI::HiRes.bitmap([self.width - 32, 1].max, [self.height - 32, 1].max)
        RB::UI::Type.draw(self.contents, 0, 4, self.contents.width, 26, '行囊中暂无战斗可用器物', 1,
                          size: 14, role: :body, color: RB::UI::Theme::PAPER_DIM)
        self.index = -1
      else
        if self.height != 196
          self.height = 196
          @rb_bg.set(self.x, self.y, self.width, 196,
                     bg: RB::UI::Theme.with_alpha(RB::UI::Theme::INK_BASE, 202), corners: true, accent: :top)
        end
      end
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
  def initialize(viewport)
    @rb_just_opened = true
    @rb_foot_arc = nil
    @rb_overlap_cycle = 0
    super(viewport)
  end

  def visible=(v)
    super(v)
    @rb_foot_arc.visible = !!v if @rb_foot_arc && !@rb_foot_arc.disposed?
  end

  def dispose
    if @rb_foot_arc && !@rb_foot_arc.disposed?
      @rb_foot_arc.bitmap.dispose if @rb_foot_arc.bitmap && !@rb_foot_arc.bitmap.disposed?
      @rb_foot_arc.dispose
    end
    @rb_foot_arc = nil
    super
  end

  def update
    super
    # 消费刚进入选敌态的第一帧残留点击，防止选招点击穿透直接攻击
    if @rb_just_opened
      @rb_just_opened = false
      RB.consume_click if defined?(RB) && RB.respond_to?(:consume_click)
      # 记忆上次有效存活目标
      if defined?(RB::UI::BattleSpatial) && RB::UI::BattleSpatial.last_target_enemy_idx
        last_idx = RB::UI::BattleSpatial.last_target_enemy_idx
        cand = $game_troop.enemies[last_idx]
        @index = last_idx if cand && cand.exist? && !cand.hidden
      end
    end

    $game_troop.enemies.size.times do
      break if self.enemy && self.enemy.exist? && !self.enemy.hidden
      @index = (@index + 1) % $game_troop.enemies.size
    end

    ss = $scene.is_a?(Scene_Battle) ? $scene.instance_variable_get(:@spriteset) : nil
    has_spatial = defined?(RB::UI::BattleSpatial) && ss

    play_cur = lambda do |src|
      if defined?(RB::UI::Audio)
        RB::UI::Audio.play(:battle_cursor, source: src)
      elsif $game_system && $data_system
        $game_system.se_play($data_system.cursor_se)
      end
    end

    # 1. 空间方向键导航（按真实屏幕 body_center 投影/夹角/距离择优）
    dir = if Input.repeat?(Input::RIGHT) then :right
          elsif Input.repeat?(Input::LEFT) then :left
          elsif Input.repeat?(Input::UP) then :up
          elsif Input.repeat?(Input::DOWN) then :down
          end
    if dir
      nxt = has_spatial ? RB::UI::BattleSpatial.next_in_direction(ss, @index, dir) : nil
      if nxt && nxt != @index
        play_cur.call(:key)
        @index = nxt
        RB::UI::BattleSpatial.last_target_enemy_idx = @index
        RB::BattleAudit.record(:keyboard_select, { dir: dir, troop_index: @index }) if defined?(RB::BattleAudit)
      elsif !has_spatial
        step = (dir == :right || dir == :down) ? 1 : -1
        play_cur.call(:key)
        $game_troop.enemies.size.times do
          @index = (@index + step) % $game_troop.enemies.size
          break if self.enemy && self.enemy.exist?
        end
      end
    end

    # 2. 精确鼠标选敌（Alpha 掩码 + 血条命中 + 滚轮切换重叠目标 + 静止鼠标不抢焦点）
    if RB.option('Mouse', true) && Input.rb_mouse_in? && has_spatial
      mx, my = Input.mouse_x, Input.mouse_y
      # 屏蔽底部指令区 / 右上 F6/F7 区点击穿透
      over_hud = (my >= 382) || (mx >= 394 && my <= 64)
      unless over_hud
        # 鼠标移动后释放滚轮锁定，恢复正常悬停/拾取
        if @rb_wheel_pos && (Input.rb_mouse[2] || (mx - @rb_wheel_pos[0]).abs > 2 || (my - @rb_wheel_pos[1]).abs > 2)
          @rb_wheel_pos = nil
        end

        # 鼠标滚轮切换重叠目标
        sv = Input.respond_to?(:scroll_v) ? Input.scroll_v.to_i : 0
        if sv != 0
          hits = RB::UI::BattleSpatial.all_at_mouse(ss, mx, my)
          if hits.size > 1
            ci = hits.index { |v| v.troop_index == @index } || 0
            picked = hits[(ci + (sv > 0 ? -1 : 1)) % hits.size]
            if picked && picked.troop_index != @index
              play_cur.call(:mouse)
              @index = picked.troop_index
              @rb_wheel_pos = [mx, my]
              RB::UI::BattleSpatial.last_target_enemy_idx = @index
              RB::BattleAudit.record(:wheel_select, { troop_index: @index }) if defined?(RB::BattleAudit)
            end
          end
        end

        hit = RB::UI::BattleSpatial.pick_at_mouse(ss, mx, my)
        if hit
          view, kind = hit
          # 严格写入真实 troop_index (enemy.index)，绝不用逆序精灵数组下标！
          real_idx = view.troop_index
          if @index != real_idx && Input.rb_mouse[2]
            play_cur.call(:hover)
            @index = real_idx
            @rb_wheel_pos = nil
            RB::UI::BattleSpatial.last_target_enemy_idx = real_idx
            RB::BattleAudit.record(:mouse_hover, { kind: kind, troop_index: real_idx, sprite_index: view.sprite_index }) if defined?(RB::BattleAudit)
          end
          if RB.mouse_click?
            RB.consume_click
            # CR-06：若刚刚滚轮切敌且鼠标未移走，同时当前 @index 仍位于此坐标命中栈中且未直接点到他人血条，保留滚轮选中目标！
            keep_wheel = false
            if @rb_wheel_pos && !(kind == :bar && real_idx != @index)
              all_hits = RB::UI::BattleSpatial.all_at_mouse(ss, mx, my)
              keep_wheel = all_hits.any? { |v| v.troop_index == @index }
            end
            unless keep_wheel
              @index = real_idx
            end
            @rb_wheel_pos = nil
            RB::UI::BattleSpatial.last_target_enemy_idx = @index
            RB::BattleAudit.record(:mouse_confirm, { kind: keep_wheel ? :wheel_confirm : kind, troop_index: @index, sprite_index: view.sprite_index }) if defined?(RB::BattleAudit)
            Input.rb_emit_c
          end
        elsif RB.mouse_click? && @rb_wheel_pos
          @rb_wheel_pos = nil
        end
      end
    end

    # 3. 克制双编码聚焦指示：头顶朱砂剑锋 + 脚底淡墨弧圈（共享 BattleSpatial 锚点）
    if self.enemy != nil
      RB::UI::BattleSpatial.last_target_enemy_idx = @index if defined?(RB::UI::BattleSpatial)
      view = has_spatial ? RB::UI::BattleSpatial.views(ss).find { |v| v.enemy.equal?(self.enemy) } : nil
      if view
        hx, hy = view.head_anchor
        fx, fy = view.foot_anchor
        # 剑锋悬于真实头顶正上方 13px（位于抬高的聚焦血条之下，三者互不遮挡）
        self.x = hx.clamp(24, 616)
        self.y = (hy - 13 + (@bob_y || 0)).clamp(38, 358)
        self.z = view.sprite.z + 180
        ensure_foot_arc(fx, fy, [view.stable_rect[2] * 0.72, 48].max.clamp(48, 122).round)
      else
        self.x = self.enemy.screen_x.clamp(24, 616)
        self.y = (self.enemy.screen_y - 70 + (@bob_y || 0)).clamp(48, 358)
        self.z = self.enemy.screen_z + 150
        @rb_foot_arc.visible = false if @rb_foot_arc && !@rb_foot_arc.disposed?
      end
    end
  end

  private

  def ensure_foot_arc(fx, fy, w)
    h = 20
    if @rb_foot_arc.nil? || @rb_foot_arc.disposed?
      @rb_foot_arc = Sprite.new
      @rb_foot_arc.z = 2600
    end
    if !@rb_foot_arc.bitmap || @rb_foot_arc.bitmap.disposed? || @rb_foot_arc.bitmap.width != w || @rb_foot_arc.bitmap.height != h
      @rb_foot_arc.bitmap.dispose if @rb_foot_arc.bitmap && !@rb_foot_arc.bitmap.disposed?
      b = @rb_foot_arc.bitmap = Bitmap.new(w, h)
      rx = w * 0.45
      ry = h * 0.34
      cx = w * 0.5
      cy = h * 0.50
      36.times do |i|
        ang = i * Math::PI * 2.0 / 36.0
        px = (cx + Math.cos(ang) * rx).round
        py = (cy + Math.sin(ang) * ry).round
        b.fill_rect(px - 1, py - 1, 3, 2, Color.new(224, 82, 54, 215)) if px.between?(1, w - 3) && py.between?(1, h - 2)
      end
    end
    @rb_foot_arc.x = (fx - w / 2).clamp(4, 636 - w)
    @rb_foot_arc.y = (fy - h / 2 - 2).clamp(40, 366)
    @rb_foot_arc.visible = true
  end
end

class Arrow_Actor < Arrow_Base
  def visible=(v)
    super(v)
    @rb_foot_arc.visible = !!v if @rb_foot_arc && !@rb_foot_arc.disposed?
  end

  def dispose
    if @rb_foot_arc && !@rb_foot_arc.disposed?
      @rb_foot_arc.bitmap.dispose if @rb_foot_arc.bitmap && !@rb_foot_arc.bitmap.disposed?
      @rb_foot_arc.dispose
    end
    super
  end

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
      fx = self.actor.screen_x
      fy = self.actor.screen_y
      if $scene.is_a?(Scene_Battle)
        ss = $scene.instance_variable_get(:@spriteset)
        as = ss && ss.instance_variable_get(:@actor_sprites)
        sp = as.is_a?(Array) && as.find { |s| s && !s.disposed? && s.battler.equal?(self.actor) }
        if sp && sp.bitmap && !sp.bitmap.disposed?
          fw = sp.src_rect.width.to_i
          fh = sp.src_rect.height.to_i
          tx = (sp.x - sp.ox + fw / 2).to_i if fw > 0
          ty = (sp.y - sp.oy + fh * 0.42).to_i if fh > 0
          fx = sp.x.to_i
          fy = sp.y.to_i
        end
      end
      self.x = tx.clamp(24, 616)
      self.y = (ty + (@bob_y || 0)).clamp(62, 368)
      self.z = 9999
      ensure_actor_foot_arc(fx, fy, 74)
    elsif @rb_foot_arc && !@rb_foot_arc.disposed?
      @rb_foot_arc.visible = false
    end
  end

  private

  def ensure_actor_foot_arc(fx, fy, w)
    h = 20
    if @rb_foot_arc.nil? || @rb_foot_arc.disposed?
      @rb_foot_arc = Sprite.new
      @rb_foot_arc.z = 2600
    end
    if !@rb_foot_arc.bitmap || @rb_foot_arc.bitmap.disposed? || @rb_foot_arc.bitmap.width != w || @rb_foot_arc.bitmap.height != h
      @rb_foot_arc.bitmap.dispose if @rb_foot_arc.bitmap && !@rb_foot_arc.bitmap.disposed?
      b = @rb_foot_arc.bitmap = Bitmap.new(w, h)
      rx = w * 0.45
      ry = h * 0.34
      cx = w * 0.5
      cy = h * 0.50
      36.times do |i|
        ang = i * Math::PI * 2.0 / 36.0
        px = (cx + Math.cos(ang) * rx).round
        py = (cy + Math.sin(ang) * ry).round
        b.fill_rect(px - 1, py - 1, 3, 2, Color.new(236, 206, 134, 225)) if px.between?(1, w - 3) && py.between?(1, h - 2)
      end
    end
    @rb_foot_arc.x = (fx - w / 2).clamp(4, 636 - w)
    @rb_foot_arc.y = (fy - h / 2 - 2).clamp(40, 366)
    @rb_foot_arc.visible = self.visible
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
      RB::UI::Draw.bottom_mist(@rb_bottom_mist.bitmap, 0, 0, 640, 126, max_alpha: 244)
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
    @rb_battle_debug = RB::UI::BattleDebugOverlay.new if defined?(RB::UI::BattleDebugOverlay)
    rb_ui_battle_main
  ensure
    @rb_battle_debug.dispose if @rb_battle_debug
    @rb_battle_debug = nil
    if @rb_bottom_mist && !@rb_bottom_mist.disposed?
      @rb_bottom_mist.bitmap.dispose if @rb_bottom_mist.bitmap && !@rb_bottom_mist.bitmap.disposed?
      @rb_bottom_mist.dispose
    end
  end

  # CR-03：空物品栏按确认键安全拦截（零 NoMethodError）
  alias rb_ui_update_phase3_item_select update_phase3_item_select
  def update_phase3_item_select
    if @item_window && Input.trigger?(Input::C) && @item_window.item.nil?
      @item_window.visible = true
      @item_window.update
      $game_system.se_play($data_system.buzzer_se)
      RB.toast('行囊中暂无战斗可用器物')
      return
    end
    rb_ui_update_phase3_item_select
  end

  # CR-09：胜利结算阶段驱动 @result_window.update，支持左键点击关闭结算
  alias rb_ui_update_phase5 update_phase5
  def update_phase5
    if @phase5_wait_count.to_i == 0 && @result_window && !@result_window.disposed? && @result_window.visible &&
       !($game_system && $game_system.battle_interpreter && $game_system.battle_interpreter.running?)
      @result_window.update
    end
    rb_ui_update_phase5
  end

  alias rb_ui_battle_update_dbg update
  def update
    rb_ui_battle_update_dbg
    if @rb_battle_debug && $scene == self
      @rb_battle_debug.update(@spriteset, rb_focused_enemy)
    end
  end

  alias rb_audit_make_basic make_basic_action_result
  def make_basic_action_result
    rb_audit_make_basic
    if defined?(RB::BattleAudit) && @active_battler && @active_battler.is_a?(Game_Actor)
      tids = Array(@target_battlers).map { |t| t.respond_to?(:index) ? t.index : nil }
      RB::BattleAudit.record(:basic_settled, {
        actor: @active_battler.name,
        action_target_index: @active_battler.current_action.target_index,
        settled_indices: tids
      })
    end
  end

  alias rb_audit_make_skill make_skill_action_result
  def make_skill_action_result
    rb_audit_make_skill
    if defined?(RB::BattleAudit) && @active_battler && @active_battler.is_a?(Game_Actor)
      tids = Array(@target_battlers).map { |t| t.respond_to?(:index) ? t.index : nil }
      RB::BattleAudit.record(:skill_settled, {
        actor: @active_battler.name,
        skill_id: @active_battler.current_action.skill_id,
        action_target_index: @active_battler.current_action.target_index,
        settled_indices: tids
      })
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

    # 柔和墨云底（加深底墨保障亮砖石墙上清晰可读，不增大占位尺寸）
    RB::UI::Draw.ink_wash(b, 86, 1, 148, 28, alpha: 222, accent: :none)
    RB::UI::Assets.blit_fit(b, 84, 0, 152, 30, "brushes/focus_ink_sweep.png", 170)

    # F6 自动战斗图标（以旧金选中态区分，严禁叠加红色方印）
    RB::UI::Assets.blit_fit(b, 98, 6, 18, 18, "symbols/battle_auto_glyph.png", @rb_auto ? 255 : 195)
    RB::UI::Type.draw(b, 120, 6, 40, 18, @rb_auto ? '自动' : '手操', 0, size: 13, role: :body,
                      color: @rb_auto ? t::GOLD_TEXT : t::PAPER_BRIGHT, shadow: true)

    # F7 倍速图标与数字（无红底块）
    RB::UI::Assets.blit_fit(b, 168, 6, 18, 18, "symbols/battle_speed_glyph.png", speed > 1 ? 255 : 205)
    RB::UI::Type.draw(b, 190, 6, 40, 18, "#{speed}×", 0, size: 14, role: :num,
                      color: speed > 1 ? t::GOLD_TEXT : t::PAPER_BRIGHT, shadow: true)

    # 鼠标悬停时展开克制单行提示
    if hover
      tip = hover == :auto ? '[F6] 切换自动出招' : "[F7] 切换战斗倍速 (#{speed}×)"
      RB::UI::Draw.ink_wash(b, 36, 32, 198, 22, alpha: 214, accent: :none)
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
    # P1-6：胜利结算面板展开时清理瞬态通知条，绝不允许残留 toast 压盖结算横卷
    RB::UI::Notify.clear_all if v && defined?(RB::UI::Notify)
  end

  def refresh
    return unless @sp && !@sp.disposed?
    b = @sp.bitmap
    b.clear
    t = RB::UI::Theme
    w, h = @w_box, @h_box
    # FB-05：先对底墨执行 fade_edges，再绘制文字/图标/分割线，杜绝末尾数字淡出裁切
    RB::UI::Draw.ink_wash(b, 0, 0, w, h, alpha: 208, accent: :top, torn: true)
    RB::UI::Draw.fade_edges(b, 14, 10)
    RB::UI::Draw.seal(b, 22, 17, 13, 235)
    RB::UI::Type.draw(b, 42, 12, 168, 28, '胜负已分 · 战果', 0, size: 20, role: :inscription, color: t::PAPER_BRIGHT)
    RB::UI::Type.draw(b, w - 154, 16, 130, 20, '空格/点击 继行', 2, size: 11, role: :body, color: t::PAPER_MUTED)
    RB::UI::Draw.ink_divider(b, 20, 44, w - 40)

    RB::UI::Type.draw(b, 26, 54, 60, 22, '经验', 0, size: 14, role: :body, color: t::PAPER_MUTED)
    RB::UI::Type.draw(b, 82, 52, 92, 24, "+#{@exp}", 0, size: 17, role: :num, color: t::PAPER_BRIGHT)
    gold_lbl = ($data_system && $data_system.words && !$data_system.words.gold.empty?) ? $data_system.words.gold : '银两'
    RB::UI::Type.draw(b, 176, 54, 52, 22, gold_lbl, 0, size: 14, role: :body, color: t::PAPER_MUTED)
    RB::UI::Type.draw(b, 226, 52, 110, 24, "+#{@gold}", 2, size: 17, role: :num, color: t::GOLD_TEXT)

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
        Draw.ink_wash(b, 0, 0, @w, @h, alpha: 214, accent: :top, torn: true)
        Draw.fade_edges(b, 14, 10)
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
      end
    end
  end
end
