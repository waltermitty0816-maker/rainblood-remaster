# frozen_string_literal: true
# 《雨血：死镇 Remastered》v0.3 兵甲装备界面重制 (Task 8)
# 按《雨血》实际装备规模设计精简双槽（兵刃黑伤 / 贴身信物黑之心）与实时攻防对比，取消操作保证零属性/HP/SP漂移

class Scene_Equip
  SLOT_LABELS = {
    0 => '兵 刃',
    1 => '副 器',
    2 => '首 戴',
    3 => '战 袍',
    4 => '佩 饰'
  }.freeze

  def initialize(actor_index = 0, equip_index = 0)
    @actor_index = actor_index
    @init_slot = equip_index
  end

  def main
    @actor = $game_party.actors[@actor_index] || $game_party.actors[0]
    @slots = discover_slots
    @slot_cursor = (@slots.index { |s| s == @init_slot } || 0).clamp(0, [@slots.size - 1, 0].max)
    @in_list = false
    @cand_idx = 0
    build_candidates

    @backdrop = RB::UI::Backdrop.new(10, use_shot: true, dim_alpha: 214)
    @head_sp = Sprite.new; @head_sp.z = 50; @head_sp.bitmap = RB::UI::HiRes.bitmap(640, 72)
    @slots_sp = Sprite.new; @slots_sp.z = 55; @slots_sp.x = 28; @slots_sp.y = 74; @slots_sp.bitmap = RB::UI::HiRes.bitmap(300, 178)
    @list_sp = Sprite.new; @list_sp.z = 55; @list_sp.x = 28; @list_sp.y = 260; @list_sp.bitmap = RB::UI::HiRes.bitmap(300, 172)
    @cmp_sp = Sprite.new; @cmp_sp.z = 55; @cmp_sp.x = 340; @cmp_sp.y = 74; @cmp_sp.bitmap = RB::UI::HiRes.bitmap(274, 358)
    @foot_sp = Sprite.new; @foot_sp.z = 60; @foot_sp.y = 438; @foot_sp.bitmap = RB::UI::HiRes.bitmap(640, 42)

    redraw_all

    Graphics.transition(12)
    loop do
      Graphics.update
      Input.update
      update
      break if $scene != self
    end

    Graphics.freeze
    [@head_sp, @slots_sp, @list_sp, @cmp_sp, @foot_sp].each do |sp|
      next unless sp && !sp.disposed?
      sp.bitmap.dispose if sp.bitmap && !sp.bitmap.disposed?
      sp.dispose
    end
    @backdrop.dispose if @backdrop
  end

  def update
    if @in_list
      update_list
    else
      update_slots
    end
  end

  # CR-11：使用独立克隆体计算换装预览属性，绝不触碰真实 @actor、$game_party、满栈 99 件道具或 $rb_new_items
  def preview_stats(slot_id, cand)
    return nil unless @actor
    new_id = cand ? cand.id : 0
    clone = Marshal.load(Marshal.dump(@actor))
    case slot_id
    when 0
      clone.instance_variable_set(:@weapon_id, new_id)
    when 1..4
      ivar = :"@armor#{slot_id}_id"
      old_id = clone.instance_variable_get(ivar).to_i
      clone.instance_variable_set(ivar, new_id)
      if clone.respond_to?(:update_auto_state) && $data_armors
        clone.update_auto_state($data_armors[old_id], $data_armors[new_id])
      end
    end
    {
      atk: clone.atk, pdef: clone.pdef, mdef: clone.mdef,
      str: clone.str, dex: clone.dex, agi: clone.agi, int: clone.int, eva: clone.eva
    }
  end

  private

  def discover_slots
    return [0, 4] unless @actor
    active = []
    5.times do |s|
      has_eq = current_equip_id(s) > 0
      has_bag = candidates_for_slot(s).any? { |c| !c.nil? }
      active << s if s == 0 || s == 4 || has_eq || has_bag
    end
    active.empty? ? [0, 4] : active
  end

  def current_slot
    @slots[@slot_cursor] || 0
  end

  def current_equip_id(slot)
    return 0 unless @actor
    case slot
    when 0 then @actor.weapon_id
    when 1 then @actor.armor1_id
    when 2 then @actor.armor2_id
    when 3 then @actor.armor3_id
    when 4 then @actor.armor4_id
    else 0
    end
  end

  def current_equip_obj(slot)
    id = current_equip_id(slot)
    return nil if id <= 0
    slot == 0 ? $data_weapons[id] : $data_armors[id]
  end

  def candidates_for_slot(slot)
    cands = []
    if slot == 0 && $data_weapons
      $game_party.weapons_array_safe if $game_party.respond_to?(:weapons_array_safe)
      (1...$data_weapons.size).each do |i|
        wp = $data_weapons[i]
        cands << wp if wp && $game_party.weapon_number(i) > 0 && @actor.equippable?(wp)
      end
    elsif slot > 0 && $data_armors
      kind = slot - 1
      (1...$data_armors.size).each do |i|
        ar = $data_armors[i]
        cands << ar if ar && ar.kind == kind && $game_party.armor_number(i) > 0 && @actor.equippable?(ar)
      end
    end
    cands << nil # [卸下]
    cands
  end

  def build_candidates
    @candidates = candidates_for_slot(current_slot)
    @cand_idx = @cand_idx.clamp(0, [@candidates.size - 1, 0].max)
  end

  def update_slots
    if Input.trigger?(Input::B)
      $game_system.se_play($data_system.cancel_se)
      $scene = Scene_Menu.new(2)
      return
    end

    if Input.trigger?(Input::R) && $game_party.actors.size > 1
      $game_system.se_play($data_system.cursor_se)
      $scene = Scene_Equip.new((@actor_index + 1) % $game_party.actors.size, current_slot)
      return
    elsif Input.trigger?(Input::L) && $game_party.actors.size > 1
      $game_system.se_play($data_system.cursor_se)
      $scene = Scene_Equip.new((@actor_index - 1) % $game_party.actors.size, current_slot)
      return
    end

    if Input.repeat?(Input::DOWN)
      $game_system.se_play($data_system.cursor_se)
      @slot_cursor = (@slot_cursor + 1) % @slots.size
      build_candidates
      redraw_all
    elsif Input.repeat?(Input::UP)
      $game_system.se_play($data_system.cursor_se)
      @slot_cursor = (@slot_cursor - 1) % @slots.size
      build_candidates
      redraw_all
    elsif Input.trigger?(Input::C)
      enter_candidate_list
      return
    end

    update_mouse
  end

  def enter_candidate_list
    if @actor.equip_fix?(current_slot)
      $game_system.se_play($data_system.buzzer_se)
      RB.toast('此物乃性命相系之器，不可卸易')
      return
    end
    $game_system.se_play($data_system.decision_se)
    @in_list = true
    @cand_idx = 0
    build_candidates
    redraw_all
  end

  def update_list
    if Input.trigger?(Input::B)
      $game_system.se_play($data_system.cancel_se)
      @in_list = false
      redraw_all
      return
    end

    if Input.repeat?(Input::DOWN)
      $game_system.se_play($data_system.cursor_se)
      @cand_idx = (@cand_idx + 1) % @candidates.size
      redraw_all
    elsif Input.repeat?(Input::UP)
      $game_system.se_play($data_system.cursor_se)
      @cand_idx = (@cand_idx - 1) % @candidates.size
      redraw_all
    elsif Input.trigger?(Input::C)
      apply_selected_equip
      return
    end

    update_mouse
  end

  def apply_selected_equip
    cand = @candidates[@cand_idx]
    $game_system.se_play($data_system.equip_se)
    @actor.equip(current_slot, cand ? cand.id : 0)
    @in_list = false
    @slots = discover_slots
    @slot_cursor = @slot_cursor.clamp(0, @slots.size - 1)
    build_candidates
    redraw_all
  end

  def update_mouse
    return unless RB.option('Mouse', true) && Input.rb_mouse_in?
    mx, my = Input.mouse_x, Input.mouse_y

    # 槽位列表区
    if mx.between?(36, 320) && my.between?(114, 114 + @slots.size * 44 - 1)
      row = (my - 114) / 44
      if row.between?(0, @slots.size - 1)
        if Input.rb_mouse[2] && !@in_list && row != @slot_cursor
          $game_system.se_play($data_system.cursor_se)
          @slot_cursor = row
          build_candidates
          redraw_all
        end
        if RB.mouse_click?
          RB.consume_click
          @slot_cursor = row
          build_candidates
          @in_list = false
          enter_candidate_list
          return
        end
      end
    end

    # 替换候选项区
    if mx.between?(36, 320) && my.between?(300, 300 + 3 * 34 - 1)
      idx = (my - 300) / 34
      if idx.between?(0, @candidates.size - 1)
        if Input.rb_mouse[2] && (!@in_list || idx != @cand_idx)
          $game_system.se_play($data_system.cursor_se)
          @in_list = true unless @actor.equip_fix?(current_slot)
          @cand_idx = idx
          redraw_all
        end
        if RB.mouse_click? && !@actor.equip_fix?(current_slot)
          RB.consume_click
          @in_list = true
          @cand_idx = idx
          apply_selected_equip
          return
        end
      end
    end
  end

  def redraw_all
    return unless @head_sp && !@head_sp.disposed?
    redraw_head
    redraw_slots
    redraw_list
    redraw_compare
    redraw_foot
  end

  def redraw_head
    b = @head_sp.bitmap
    b.clear
    t = RB::UI::Theme
    RB::UI::Type.draw(b, 28, 12, 180, 30, '随身兵甲', 0, size: 22, role: :inscription, color: t::PAPER_BRIGHT)
    if @actor
      RB::UI::Type.draw(b, 260, 16, 354, 24, "#{@actor.name} · 当前佩戴与更易对比", 2, size: 13, role: :body, color: t::GOLD_MUTED)
    end
    RB::UI::Type.draw(b, 28, 44, 460, 20, '兵刃关乎出招根基；卸除或更换预览随时可按 Esc 无损还原', 0, size: 12, role: :body, color: t::PAPER_MUTED)
    RB::UI::Draw.ink_divider(b, 26, 66, 588)
  end

  def redraw_slots
    b = @slots_sp.bitmap
    b.clear
    t = RB::UI::Theme
    w, h = b.width, b.height
    RB::UI::Assets.blit_fit(b, 0, 0, w, h, "textures/ink_vignette_side.png", 105)
    RB::UI::Type.draw(b, 16, 12, 140, 22, '当前佩戴', 0, size: 14, role: :heading, color: @in_list ? t::PAPER_MUTED : t::GOLD_TEXT)

    @slots.each_with_index do |slot_id, i|
      ry = 40 + i * 44
      sel = (i == @slot_cursor)
      obj = current_equip_obj(slot_id)
      fixed = @actor.equip_fix?(slot_id)

      if sel
        # 若下方行囊候选项激活，则槽位退为旧金次级选中态，杜绝双红下划线抢焦点
        if @in_list
          RB::UI::Draw.selected_wash(b, 6, ry, w - 12, 38)
        else
          RB::UI::Draw.brush_focus(b, 6, ry, w - 12, 38, scar_w: 72)
        end
      end

      RB::UI::Type.draw(b, 20, ry + 7, 56, 24, SLOT_LABELS[slot_id] || '器物', 0, size: 13, role: :body, color: t::PAPER_MUTED)
      if obj
        RB::UI::Draw.item_icon(b, 78, ry + 7, obj.icon_name, size: 24, fallback_color: t::GOLD_MUTED)
        RB::UI::Type.draw(b, 108, ry + 6, 132, 26, obj.name, 0, size: 15, role: :heading,
                          color: sel ? t::PAPER_BRIGHT : t::PAPER_WHITE)
      else
        RB::UI::Type.draw(b, 108, ry + 6, 132, 26, '— 空置 —', 0, size: 14, role: :body, color: t::PAPER_DIM)
      end

      if fixed
        RB::UI::Draw.badge(b, w - 58, ry + 10, '固', active: false, color: t::PAPER_DIM)
      end
    end
    RB::UI::Draw.ink_divider(b, 12, h - 8, w - 24, 150)
  end

  def redraw_list
    b = @list_sp.bitmap
    b.clear
    t = RB::UI::Theme
    w, h = b.width, b.height
    RB::UI::Assets.blit_fit(b, 0, 0, w, h, "textures/ink_vignette_side.png", 105)
    RB::UI::Type.draw(b, 16, 12, 200, 22, "行囊可易 · #{SLOT_LABELS[current_slot]}", 0, size: 14, role: :heading,
                      color: @in_list ? t::GOLD_TEXT : t::PAPER_MUTED)

    top = [@cand_idx - 1, 0].max
    top = [top, [@candidates.size - 3, 0].max].min
    @candidates[top, 3].to_a.each_with_index do |cand, row_i|
      idx = top + row_i
      ry = 40 + row_i * 34
      sel = (@in_list && idx == @cand_idx)
      RB::UI::Draw.brush_focus(b, 6, ry, w - 12, 30, scar_w: 66) if sel

      if cand
        RB::UI::Draw.item_icon(b, 20, ry + 3, cand.icon_name, size: 24, fallback_color: t::GOLD_MUTED)
        cnt = current_slot == 0 ? $game_party.weapon_number(cand.id) : $game_party.armor_number(cand.id)
        RB::UI::Type.draw(b, 50, ry + 3, 174, 24, cand.name, 0, size: 14, role: :heading,
                          color: sel ? t::PAPER_BRIGHT : t::PAPER_WHITE)
        RB::UI::Type.draw(b, w - 58, ry + 4, 42, 22, "×#{cnt}", 2, size: 12, role: :num, color: t::GOLD_MUTED)
      else
        RB::UI::Type.draw(b, 50, ry + 3, 174, 24, '【 卸下当前佩戴 】', 0, size: 14, role: :body,
                          color: sel ? t::VERMILION_TEXT : t::PAPER_MUTED)
      end
    end
  end

  def redraw_compare
    b = @cmp_sp.bitmap
    b.clear
    t = RB::UI::Theme
    w, h = b.width, b.height
    RB::UI::Draw.ink_wash(b, 0, 0, w, h, alpha: 218, accent: :top, torn: true)
    return unless @actor

    cur_obj = current_equip_obj(current_slot)
    cand = @in_list ? @candidates[@cand_idx] : cur_obj
    shown_obj = cand || cur_obj

    title = @in_list ? (cand ? "换装预览 · #{cand.name}" : '卸除当前佩戴') : (cur_obj ? cur_obj.name : '未佩戴')
    RB::UI::Type.draw(b, 20, 16, w - 40, 28, title, 0, size: 20, role: :inscription, color: t::PAPER_BRIGHT)

    desc = if @in_list && cand.nil?
             '卸下后将失去该装备提供之攻防属性或特殊加护，取回放入行囊。'
           elsif shown_obj && !shown_obj.description.to_s.strip.empty?
             shown_obj.description
           else
             '无特殊兵甲铭文记载。'
           end
    RB::UI::Type.draw(b, 20, 50, w - 40, 64, desc, 0, size: 13, role: :body, color: t::PAPER_WHITE, wrap: true)
    RB::UI::Draw.ink_divider(b, 18, 120, w - 36)

    RB::UI::Type.draw(b, 20, 130, 160, 20, '攻防属性变化', 0, size: 13, role: :heading, color: t::GOLD_TEXT)
    base_stats = {
      atk: @actor.atk, pdef: @actor.pdef, mdef: @actor.mdef,
      str: @actor.str, dex: @actor.dex, agi: @actor.agi, int: @actor.int, eva: @actor.eva
    }
    nxt_stats = @in_list ? preview_stats(current_slot, cand) : base_stats

    w_sys = $data_system.words
    rows = [
      [:atk,  w_sys.atk.to_s.empty?  ? '攻击' : w_sys.atk],
      [:pdef, w_sys.pdef.to_s.empty? ? '防御' : w_sys.pdef],
      [:mdef, w_sys.mdef.to_s.empty? ? '技防' : w_sys.mdef],
      [:str,  w_sys.str.to_s.empty?  ? '力量' : w_sys.str],
      [:dex,  w_sys.dex.to_s.empty?  ? '灵巧' : w_sys.dex],
      [:agi,  w_sys.agi.to_s.empty?  ? '速度' : w_sys.agi],
      [:int,  w_sys.int.to_s.empty?  ? '内力' : w_sys.int]
    ]

    rows.each_with_index do |(k, lbl), idx|
      ry = 158 + idx * 26
      v0 = base_stats[k]
      v1 = nxt_stats[k]
      RB::UI::Type.draw(b, 22, ry, 78, 22, lbl, 0, size: 13, role: :body, color: t::PAPER_MUTED)
      if @in_list && v1 != v0
        diff = v1 - v0
        vcol = diff > 0 ? t::HEAL_JADE : t::VERMILION_TEXT
        RB::UI::Type.draw(b, 102, ry, 54, 22, v0.to_s, 2, size: 13, role: :num, color: t::PAPER_MUTED)
        RB::UI::Type.draw(b, 158, ry, 24, 22, '>', 1, size: 12, role: :num, color: t::GOLD_MUTED)
        RB::UI::Type.draw(b, 184, ry, 68, 22, "#{v1} (#{diff > 0 ? "+#{diff}" : diff})", 2, size: 13, role: :num, color: vcol)
      else
        RB::UI::Type.draw(b, 184, ry, 68, 22, v0.to_s, 2, size: 14, role: :num, color: t::PAPER_WHITE)
      end
    end

    if shown_obj && shown_obj.respond_to?(:auto_state_id) && shown_obj.auto_state_id.to_i > 0 && $data_states
      st = $data_states[shown_obj.auto_state_id]
      if st
        RB::UI::Draw.ink_divider(b, 18, h - 46, w - 36)
        RB::UI::Type.draw(b, 20, h - 34, w - 40, 20, "附带加护：#{st.name}", 0, size: 12, role: :body, color: t::GOLD_TEXT)
      end
    end
  end

  def redraw_foot
    b = @foot_sp.bitmap
    b.clear
    x = 28
    x += RB::UI::Draw.key_hint(b, x, 10, '↑↓', @in_list ? '择装' : '择槽') + 12
    x += RB::UI::Draw.key_hint(b, x, 10, '空格/C', @in_list ? '确认佩戴' : '展开行囊') + 12
    RB::UI::Draw.key_hint(b, x, 10, 'Esc', @in_list ? '取消还原' : '合卷')
  end
end
