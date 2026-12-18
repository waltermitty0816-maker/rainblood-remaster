# frozen_string_literal: true
# 《雨血：死镇 Remastered》v0.3 武学技能卷轴 (Task 7)
# 保持战斗 Window_Skill 不变；接管地图菜单 Scene_Skill，准确解析黑伤剑诀/增强招式/杀气机制（100% 源自 skills_catalog.json 与 012.rb）

class Scene_Skill
  # 基于 skills_catalog.json 与 012.rb 核验的真实机制注解（纯武侠表述，严禁暴露源码变量名）
  MECHANIC_NOTES = {
    1  => '平时与战时皆可运功疗伤，回复量随自身内力深浅提升，战外施展不耗丹药。',
    2  => '“黑伤”群攻剑诀，横扫敌方全体并有几率削弱对手战意与攻防。',
    3  => '必中极速单体剑招，无视目标身法回避，专克高闪避与棘手强敌。',
    4  => '黑伤独门身法，施展后身形飘忽，可极高几率闪避敌方普通招式。',
    6  => '幻像反击架势：蓄势待发，受敌方普通攻击时顺势反剑斩击，敌攻越烈反创越重。',
    7  => '黑伤至强剑法，需耗费 8000 杀气（常规上限难及，须待境界突破或特殊契机方可施放）。',
    8  => '经《血刃书》领悟之秘式，以削弱自身护体防御为代价大幅催动杀伤威力。',
    35 => '由《黑伤武学》研习进阶，群体杀伤与压制显著增强，杀气消耗增至 800。',
    36 => '由《黑伤武学》研习进阶，必中单体绝剑威力骤升，杀气消耗增至 1200。',
    37 => '由《黑伤武学》研习进阶，鬼步身法更为沉稳难测，杀气消耗增至 1000。',
    38 => '由《黑伤武学》研习进阶，幻杀反击架势更趋凌厉，反手重创来犯之敌。'
  }.freeze

  ENHANCED_IDS = [35, 36, 37, 38].freeze

  LIST_X = 24
  LIST_Y = 74
  LIST_W = 236
  LIST_H = 358
  ROW_H = 36
  VISIBLE_ROWS = 9

  def initialize(actor_index = 0, equip_index = 0)
    @actor_index = actor_index
  end

  def main
    @actor = $game_party.actors[@actor_index] || $game_party.actors[0]
    @index = 0
    @top_row = 0

    @backdrop = RB::UI::Backdrop.new(10, use_shot: true, dim_alpha: 214)

    @head_sp = Sprite.new; @head_sp.z = 50; @head_sp.bitmap = RB::UI::HiRes.bitmap(640, 72)
    @list_sp = Sprite.new; @list_sp.z = 55; @list_sp.x = LIST_X; @list_sp.y = LIST_Y; @list_sp.bitmap = RB::UI::HiRes.bitmap(LIST_W, LIST_H)
    @detail_sp = Sprite.new; @detail_sp.z = 55; @detail_sp.x = 274; @detail_sp.y = 74; @detail_sp.bitmap = RB::UI::HiRes.bitmap(342, 358)
    @foot_sp = Sprite.new; @foot_sp.z = 60; @foot_sp.y = 438; @foot_sp.bitmap = RB::UI::HiRes.bitmap(640, 42)

    rebuild_skills
    redraw_all

    Graphics.transition(12)
    loop do
      Graphics.update
      Input.update
      update
      break if $scene != self
    end

    Graphics.freeze
    [@head_sp, @list_sp, @detail_sp, @foot_sp].each do |sp|
      next unless sp && !sp.disposed?
      sp.bitmap.dispose if sp.bitmap && !sp.bitmap.disposed?
      sp.dispose
    end
    @backdrop.dispose if @backdrop
  end

  def update
    if Input.trigger?(Input::B)
      $game_system.se_play($data_system.cancel_se)
      $scene = Scene_Menu.new(1)
      return
    end

    if Input.trigger?(Input::R) && $game_party.actors.size > 1
      $game_system.se_play($data_system.cursor_se)
      $scene = Scene_Skill.new((@actor_index + 1) % $game_party.actors.size)
      return
    elsif Input.trigger?(Input::L) && $game_party.actors.size > 1
      $game_system.se_play($data_system.cursor_se)
      $scene = Scene_Skill.new((@actor_index - 1) % $game_party.actors.size)
      return
    end

    if !@skills.empty?
      if Input.repeat?(Input::DOWN)
        $game_system.se_play($data_system.cursor_se)
        @index = (@index + 1) % @skills.size
        ensure_scroll
        redraw_all
      elsif Input.repeat?(Input::UP)
        $game_system.se_play($data_system.cursor_se)
        @index = (@index - 1) % @skills.size
        ensure_scroll
        redraw_all
      elsif Input.trigger?(Input::C)
        trigger_skill
        return
      end
    end

    update_mouse
  end

  private

  def rebuild_skills
    @skills = []
    return unless @actor && $data_skills
    @actor.skills.each do |sid|
      sk = $data_skills[sid]
      @skills << sk if sk && !sk.name.to_s.strip.empty?
    end
    @index = @index.clamp(0, [@skills.size - 1, 0].max)
    ensure_scroll
  end

  def ensure_scroll
    @top_row = @index if @index < @top_row
    @top_row = @index - VISIBLE_ROWS + 1 if @index >= @top_row + VISIBLE_ROWS
    max_top = [@skills.size - VISIBLE_ROWS, 0].max
    @top_row = @top_row.clamp(0, max_top)
  end

  def update_mouse
    return unless RB.option('Mouse', true) && Input.rb_mouse_in? && !@skills.empty?
    mx, my = Input.mouse_x, Input.mouse_y
    if mx.between?(LIST_X + 8, LIST_X + LIST_W - 8) && my.between?(LIST_Y + 12, LIST_Y + 12 + VISIBLE_ROWS * ROW_H - 1)
      idx = @top_row + (my - (LIST_Y + 12)) / ROW_H
      if idx.between?(0, @skills.size - 1)
        if Input.rb_mouse[2] && idx != @index
          $game_system.se_play($data_system.cursor_se)
          @index = idx
          redraw_all
        end
        if RB.mouse_click?
          RB.consume_click
          @index = idx
          trigger_skill
          return
        end
      end
    end

    if mx.between?(488, 598) && my.between?(388, 422) && RB.mouse_click?
      RB.consume_click
      trigger_skill
    end
  end

  def trigger_skill
    sk = @skills[@index]
    unless sk && @actor.skill_can_use?(sk.id)
      $game_system.se_play($data_system.buzzer_se)
      return
    end
    if sk.scope >= 3
      used = false
      if sk.scope == 4 || sk.scope == 6
        $game_party.actors.each { |a| used |= a.skill_effect(@actor, sk) }
      else
        used = @actor.skill_effect(@actor, sk)
      end
      if used
        $game_system.se_play(sk.menu_se)
        @actor.sp -= sk.sp_cost
        if $game_party.all_dead?
          $scene = Scene_Gameover.new
          return
        end
        if sk.common_event_id > 0
          $game_temp.common_event_id = sk.common_event_id
          $scene = Scene_Map.new
          $move = 0
          return
        end
        redraw_all
      else
        $game_system.se_play($data_system.buzzer_se)
        RB.toast('当前伤势无碍，无需运功')
      end
    elsif sk.common_event_id > 0
      $game_system.se_play(sk.menu_se)
      @actor.sp -= sk.sp_cost
      $game_temp.common_event_id = sk.common_event_id
      $scene = Scene_Map.new
      $move = 0
    else
      $game_system.se_play($data_system.buzzer_se)
    end
  end

  def skill_status_label(sk)
    if @actor.skill_can_use?(sk.id)
      ['平时可用', RB::UI::Theme::HEAL_JADE, true]
    elsif sk.occasion == 1
      ['战斗专用', RB::UI::Theme::GOLD_MUTED, false]
    else
      ['杀气不足', RB::UI::Theme::VERMILION_TEXT, false]
    end
  end

  def scope_label(scope)
    case scope
    when 0 then '自身架势 / 无固定目标'
    when 1 then '敌方单体'
    when 2 then '敌方全体'
    when 3 then '己方单体'
    when 4 then '己方全体'
    when 7 then '施招者自身'
    else '特定范围'
    end
  end

  def redraw_all
    return unless @head_sp && !@head_sp.disposed?
    redraw_head
    redraw_list
    redraw_detail
    redraw_foot
  end

  def redraw_head
    b = @head_sp.bitmap
    b.clear
    t = RB::UI::Theme
    RB::UI::Type.draw(b, 28, 12, 180, 30, '武学 · 剑诀', 0, size: 22, role: :inscription, color: t::PAPER_BRIGHT)
    if @actor
      RB::UI::Type.draw(b, 210, 16, 404, 24,
                        "#{@actor.name} · 生命 #{@actor.hp}/#{@actor.maxhp}   杀气 #{@actor.sp}/#{@actor.maxsp}",
                        2, size: 14, role: :num, color: t::GOLD_TEXT)
    end
    RB::UI::Type.draw(b, 28, 44, 420, 20, '普通攻击不积蓄杀气；受击、药水或特定战机方可运使高耗剑招', 0,
                      size: 12, role: :body, color: t::PAPER_MUTED)
    RB::UI::Draw.ink_divider(b, 26, 66, 588)
  end

  def redraw_list
    b = @list_sp.bitmap
    b.clear
    t = RB::UI::Theme
    w, h = b.width, b.height
    # 开放左侧墨雾，不画四边闭框（与右侧古卷形成 38%/62% 非对称留白）
    RB::UI::Assets.blit_fit(b, 0, 0, w, h, "textures/ink_vignette_side.png", 105)

    if @skills.empty?
      RB::UI::Type.draw(b, 16, 120, w - 32, 28, '尚未习得武学', 1, size: 15, role: :heading, color: t::PAPER_DIM)
      return
    end

    VISIBLE_ROWS.times do |row|
      idx = @top_row + row
      break if idx >= @skills.size
      sk = @skills[idx]
      ry = 12 + row * ROW_H
      sel = (idx == @index)
      can = @actor.skill_can_use?(sk.id)
      enh = ENHANCED_IDS.include?(sk.id)

      RB::UI::Draw.brush_focus(b, 4, ry, w - 8, ROW_H - 2, scar_w: 64) if sel
      RB::UI::Draw.item_icon(b, 20, ry + 5, sk.icon_name, size: 24, opacity: can ? 255 : 195, fallback_color: t::GOLD_MUTED)

      col = sel ? t::PAPER_BRIGHT : (enh ? t::GOLD_TEXT : t::PAPER_WHITE)
      RB::UI::Type.draw(b, 48, ry + 4, 120, 26, sk.name, 0, size: 15, role: :heading, color: col)
      RB::UI::Type.draw(b, w - 66, ry + 5, 56, 24, "#{sk.sp_cost}气", 2, size: 13, role: :num,
                        color: sk.sp_cost > @actor.maxsp ? t::VERMILION_TEXT : (sel ? t::GOLD_TEXT : t::ASH_MIST))
    end
  end

  def redraw_detail
    b = @detail_sp.bitmap
    b.clear
    t = RB::UI::Theme
    w, h = b.width, b.height
    RB::UI::Draw.ink_wash(b, 0, 0, w, h, alpha: 218, accent: :top, torn: true)

    sk = @skills[@index]
    return unless sk

    RB::UI::Draw.item_icon(b, 20, 20, sk.icon_name, size: 30, fallback_color: t::GOLD_MUTED)

    RB::UI::Type.draw(b, 58, 16, w - 76, 30, sk.name, 0, size: 22, role: :inscription, color: t::PAPER_BRIGHT)

    st_txt, st_col, can_menu = skill_status_label(sk)
    bx = 58
    bx += RB::UI::Draw.badge(b, bx, 50, st_txt, active: can_menu, color: st_col) + 6
    if ENHANCED_IDS.include?(sk.id)
      RB::UI::Draw.badge(b, bx, 50, '已增强', active: true, color: t::GOLD_TEXT)
    elsif sk.id == 8
      RB::UI::Draw.badge(b, bx, 50, '秘式', active: true, danger: true, color: t::VERMILION_TEXT)
    end

    RB::UI::Draw.ink_divider(b, 18, 80, w - 36)

    RB::UI::Type.draw(b, 20, 92, 90, 20, '杀气消耗', 0, size: 13, role: :body, color: t::PAPER_MUTED)
    RB::UI::Type.draw(b, 120, 90, w - 140, 22, "#{sk.sp_cost}", 2, size: 15, role: :num,
                      color: sk.sp_cost > @actor.sp ? t::VERMILION_TEXT : t::GOLD_TEXT)

    RB::UI::Type.draw(b, 20, 118, 90, 20, '作用范围', 0, size: 13, role: :body, color: t::PAPER_MUTED)
    RB::UI::Type.draw(b, 110, 118, w - 130, 20, scope_label(sk.scope), 2, size: 13, role: :body, color: t::PAPER_WHITE)

    RB::UI::Type.draw(b, 20, 144, 90, 20, '命中基准', 0, size: 13, role: :body, color: t::PAPER_MUTED)
    RB::UI::Type.draw(b, 120, 142, w - 140, 22, "#{sk.hit}%", 2, size: 14, role: :num, color: t::PAPER_WHITE)

    RB::UI::Draw.ink_divider(b, 18, 174, w - 36)
    desc = sk.description.to_s.strip
    desc = '无记述。' if desc.empty?
    RB::UI::Type.draw(b, 20, 184, w - 40, 56, desc, 0, size: 14, role: :body, color: t::PAPER_BRIGHT, wrap: true)

    note = MECHANIC_NOTES[sk.id] || "基础威力 #{sk.power.abs}#{sk.power < 0 ? '（疗伤恢复）' : ''}。"
    RB::UI::Draw.ink_divider(b, 18, 246, w - 36)
    RB::UI::Type.draw(b, 20, 256, 160, 20, '武学心法注记', 0, size: 12, role: :heading, color: t::GOLD_MUTED)
    RB::UI::Type.draw(b, 20, 278, w - 40, 58, note, 0, size: 13, role: :body, color: t::PAPER_MUTED, wrap: true)

    if can_menu
      RB::UI::Assets.blit_fit(b, w - 140, h - 44, 120, 28, "brushes/focus_ink_sweep.png", 165)
      b.fill_rect(w - 132, h - 17, 102, 1, RB::UI::Theme.with_alpha(t::GOLD_MUTED, 155))
      RB::UI::Type.draw(b, w - 140, h - 43, 120, 24, '空格 · 运功施展', 1, size: 14, role: :heading, color: t::GOLD_TEXT)
    else
      RB::UI::Type.draw(b, w - 140, h - 40, 120, 22, sk.occasion == 1 ? '限战斗中施放' : '杀气不足', 2,
                        size: 13, role: :body, color: t::PAPER_DIM)
    end
  end

  def redraw_foot
    b = @foot_sp.bitmap
    b.clear
    x = 28
    x += RB::UI::Draw.key_hint(b, x, 10, '↑↓', '择招') + 12
    x += RB::UI::Draw.key_hint(b, x, 10, '空格/C', '运功') + 12
    x += RB::UI::Draw.key_hint(b, x, 10, 'Q/W', '切人') + 12 if $game_party.actors.size > 1
    RB::UI::Draw.key_hint(b, x, 10, 'Esc', '合卷')
  end
end
