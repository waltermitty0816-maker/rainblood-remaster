# frozen_string_literal: true
# 《雨血：死镇 Remastered》v0.3 人物状态卷宗 (Task 5)
# 以经验证的 4× 高清人物头像为视觉中心，展示基础根骨、实战战力及基于 012.rb 的真实属性释义

class Scene_Status
  STAT_EXPLAINS = {
    str:  '影响招式威力权重与物理破防；部分近战剑招直接以力量计伤',
    dex:  '提升兵刃命中稳定度，并在多段剑招与会心触发时影响判定',
    agi:  '决定回合出手先后次序，并与回避率协同影响身法闪避',
    int:  '影响《夜色》等回气/内功招式的效果倍率与内力抗性',
    atk:  '普通斩击伤害基数（012.rb 实证）；黑伤需佩剑方可施展剑诀',
    pdef: '按比例抵消敌方物理剑刃伤害，受护具与身法防御共同影响',
    mdef: '抵消敌方阴寒气功与诡异秘术之伤',
    eva:  '招架与身法闪躲敌方物理攻击的几率百分比'
  }.freeze

  def initialize(actor_index = 0, equip_index = 0)
    @actor_index = actor_index
  end

  def main
    @actor = $game_party.actors[@actor_index] || $game_party.actors[0]
    @stat_idx = 0
    @stat_items = build_stat_items

    @backdrop = RB::UI::Backdrop.new(10, use_shot: true, dim_alpha: 214)

    # 左侧高清人物中心舞台
    @hero_sp = Sprite.new
    @hero_sp.z = 50
    @hero_sp.bitmap = RB::UI::HiRes.bitmap(224, 480)

    # 右侧水墨档案卷宗
    @scroll_sp = Sprite.new
    @scroll_sp.z = 55
    @scroll_sp.x = 228
    @scroll_sp.y = 22
    @scroll_sp.bitmap = RB::UI::HiRes.bitmap(392, 436)

    redraw_hero
    redraw_scroll

    Graphics.transition(12)
    loop do
      Graphics.update
      Input.update
      update
      break if $scene != self
    end

    Graphics.freeze
    [@hero_sp, @scroll_sp].each do |sp|
      next unless sp && !sp.disposed?
      sp.bitmap.dispose if sp.bitmap && !sp.bitmap.disposed?
      sp.dispose
    end
    @backdrop.dispose if @backdrop
  end

  def update
    if Input.trigger?(Input::B)
      $game_system.se_play($data_system.cancel_se)
      $scene = Scene_Menu.new(3)
      return
    end

    if Input.trigger?(Input::R) && $game_party.actors.size > 1
      $game_system.se_play($data_system.cursor_se)
      @actor_index = (@actor_index + 1) % $game_party.actors.size
      $scene = Scene_Status.new(@actor_index)
      return
    end

    if Input.trigger?(Input::L) && $game_party.actors.size > 1
      $game_system.se_play($data_system.cursor_se)
      @actor_index = (@actor_index + $game_party.actors.size - 1) % $game_party.actors.size
      $scene = Scene_Status.new(@actor_index)
      return
    end

    if Input.repeat?(Input::DOWN)
      move_stat((@stat_idx + 1) % 8)
    elsif Input.repeat?(Input::UP)
      move_stat((@stat_idx - 1) % 8)
    elsif Input.repeat?(Input::RIGHT) || Input.repeat?(Input::LEFT)
      move_stat((@stat_idx + 4) % 8)
    end

    update_mouse
  end

  private

  def build_stat_items
    w = $data_system.words
    [
      [:str,  w.str.to_s.empty? ? '力量' : w.str],
      [:dex,  w.dex.to_s.empty? ? '灵巧' : w.dex],
      [:agi,  w.agi.to_s.empty? ? '速度' : w.agi],
      [:int,  w.int.to_s.empty? ? '魔力' : w.int],
      [:atk,  w.atk.to_s.empty? ? '攻击力' : w.atk],
      [:pdef, w.pdef.to_s.empty? ? '物理防御' : w.pdef],
      [:mdef, w.mdef.to_s.empty? ? '魔法防御' : w.mdef],
      [:eva,  '回避率']
    ]
  end

  def stat_value(key)
    return 0 unless @actor
    key == :eva ? "#{@actor.eva}%" : @actor.send(key).to_s
  end

  def move_stat(new_idx)
    return if @stat_idx == new_idx
    $game_system.se_play($data_system.cursor_se)
    @stat_idx = new_idx
    redraw_scroll
  end

  def update_mouse
    return unless RB.option('Mouse', true) && Input.rb_mouse_in?
    mx, my = Input.mouse_x - 228, Input.mouse_y - 22
    8.times do |i|
      col = i / 4
      row = i % 4
      sx = 22 + col * 178
      sy = 200 + row * 30
      next unless mx.between?(sx, sx + 170) && my.between?(sy, sy + 26)
      if Input.rb_mouse[2] && @stat_idx != i
        move_stat(i)
      end
      break
    end
  end

  def redraw_hero
    b = @hero_sp.bitmap
    b.clear
    t = RB::UI::Theme
    RB::UI::Assets.blit_fit(b, 0, 0, 224, 480, "textures/ink_vignette_side.png", 120)
    return unless @actor

    p_path = RB::UI.actor_portrait_path(@actor)
    if p_path
      # 将 320×404 高清母版于 160×202 高清视觉槽位直接渲染，零二次裁切失真
      RB::UI::Draw.masked_portrait(b, 32, 46, 160, 202, p_path)
    end

    RB::UI::Type.draw(b, 26, 262, 172, 38, @actor.name, 1, size: 32, role: :inscription, color: t::PAPER_BRIGHT)
    RB::UI::Type.draw(b, 26, 302, 172, 22, "#{@actor.class_name} · Lv.#{@actor.level}", 1,
                      size: 14, role: :body, color: t::GOLD_MUTED)
    RB::UI::Draw.ink_divider(b, 34, 330, 156, 180)

    # 状态标签与随身佩装
    states = @actor.states.select { |sid| $data_states[sid] && $data_states[sid].rating >= 1 }
    if states.empty?
      RB::UI::Draw.badge(b, 86, 344, '心境沉寂', active: false, color: t::PAPER_MUTED)
    else
      bx = 34
      states.first(2).each do |sid|
        st = $data_states[sid]
        bx += RB::UI::Draw.badge(b, bx, 344, st.name, active: true, color: t::GOLD_TEXT) + 6
      end
    end

    wp = $data_weapons[@actor.weapon_id]
    ar = $data_armors[@actor.armor1_id] || $data_armors[@actor.armor2_id] || $data_armors[@actor.armor3_id] || $data_armors[@actor.armor4_id]
    RB::UI::Type.draw(b, 28, 382, 168, 22, "兵器 · #{wp ? wp.name : '空手'}", 1, size: 13, role: :body, color: t::PAPER_WHITE)
    RB::UI::Type.draw(b, 28, 406, 168, 22, "护具 · #{ar ? ar.name : '无'}", 1, size: 13, role: :body, color: t::PAPER_MUTED)
  end

  def redraw_scroll
    b = @scroll_sp.bitmap
    b.clear
    t = RB::UI::Theme
    w, h = b.width, b.height
    RB::UI::Draw.ink_wash(b, 0, 0, w, h, alpha: 222, accent: :top, torn: true)
    return unless @actor

    RB::UI::Type.draw(b, 24, 16, 180, 30, '人物 · 根骨战力', 0, size: 22, role: :inscription, color: t::PAPER_BRIGHT)
    RB::UI::Type.draw(b, 210, 22, 158, 20, RB::UI.map_name($game_map.map_id), 2, size: 12, role: :body, color: t::PAPER_DIM)
    RB::UI::Draw.ink_divider(b, 20, 50, w - 40)

    # 生命 / 杀气 / 修为条
    hp_r = @actor.maxhp > 0 ? @actor.hp.to_f / @actor.maxhp : 0.0
    sp_r = @actor.maxsp > 0 ? @actor.sp.to_f / @actor.maxsp : 0.0
    cur_exp = @actor.exp
    next_exp = @actor.next_exp_s
    exp_r = 0.0
    if @actor.next_rest_exp_s != '-------'
      total_lv = @actor.exp + @actor.next_rest_exp_s.to_i
      exp_r = total_lv > 0 ? (cur_exp.to_f / total_lv).clamp(0.0, 1.0) : 0.0
    end

    RB::UI::Type.draw(b, 24, 62, 60, 18, '生命', 0, size: 13, role: :body, color: t::PAPER_MUTED)
    RB::UI::Type.draw(b, 180, 60, 186, 20, "#{@actor.hp} / #{@actor.maxhp}", 2, size: 14, role: :num, color: t::PAPER_BRIGHT)
    RB::UI::Draw.bar(b, 24, 82, 342, 9, hp_r, style: :hp)

    RB::UI::Type.draw(b, 24, 98, 60, 18, '杀气', 0, size: 13, role: :body, color: t::PAPER_MUTED)
    RB::UI::Type.draw(b, 180, 96, 186, 20, "#{@actor.sp} / #{@actor.maxsp}", 2, size: 14, role: :num, color: t::ASH_MIST)
    RB::UI::Draw.bar(b, 24, 118, 342, 9, sp_r, style: :sp)

    RB::UI::Type.draw(b, 24, 134, 80, 18, '江湖修为', 0, size: 13, role: :body, color: t::PAPER_MUTED)
    exp_txt = @actor.next_rest_exp_s == '-------' ? "#{@actor.exp_s} (已至顶峰)" : "#{@actor.exp_s} / #{next_exp} · 尚需 #{@actor.next_rest_exp_s}"
    RB::UI::Type.draw(b, 110, 132, 256, 20, exp_txt, 2, size: 12, role: :num, color: t::GOLD_MUTED)
    RB::UI::Draw.bar(b, 24, 152, 342, 5, exp_r, style: :sp)

    RB::UI::Draw.ink_divider(b, 20, 166, w - 40)
    RB::UI::Type.draw(b, 24, 176, 140, 20, '基础根骨', 0, size: 13, role: :heading, color: t::GOLD_TEXT)
    RB::UI::Type.draw(b, 202, 176, 140, 20, '实战战力', 0, size: 13, role: :heading, color: t::GOLD_TEXT)

    @stat_items.each_with_index do |(k, lbl), i|
      col = i / 4
      row = i % 4
      sx = 22 + col * 178
      sy = 200 + row * 30
      sel = (i == @stat_idx)
      if sel
        RB::UI::Assets.blit_fit(b, sx - 2, sy - 1, 170, 26, "brushes/focus_ink_sweep.png", 185)
        RB::UI::Draw.sword_scar(b, sx, sy + 21, 56, 4, 210)
      end
      RB::UI::Type.draw(b, sx + 8, sy + 2, 92, 22, lbl, 0, size: 14, role: :body,
                        color: sel ? t::PAPER_BRIGHT : t::PAPER_WHITE)
      RB::UI::Type.draw(b, sx + 102, sy + 2, 58, 22, stat_value(k), 2, size: 15, role: :num,
                        color: sel ? t::GOLD_TEXT : t::PAPER_MUTED)
    end

    RB::UI::Draw.ink_divider(b, 20, 326, w - 40)
    sel_key, sel_lbl = @stat_items[@stat_idx]
    RB::UI::Type.draw(b, 24, 336, 344, 20, "【#{sel_lbl}】机制说明", 0, size: 13, role: :heading, color: t::GOLD_MUTED)
    RB::UI::Type.draw(b, 24, 358, 344, 42, STAT_EXPLAINS[sel_key], 0, size: 13, role: :body, color: t::PAPER_WHITE, wrap: true)

    hx = 24
    hx += RB::UI::Draw.key_hint(b, hx, h - 28, '↑↓←→', '审视') + 12
    hx += RB::UI::Draw.key_hint(b, hx, h - 28, 'Q/W', '切人') + 12 if $game_party.actors.size > 1
    RB::UI::Draw.key_hint(b, hx, h - 28, 'Esc', '返回')
  end
end
