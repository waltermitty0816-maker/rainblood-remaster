# frozen_string_literal: true
# 《雨血：死镇 Remastered》v0.3 江湖行囊（背包系统）重制 (Task 6)
# 保持 Window_Item 在战斗场景的原样；接管地图菜单 Scene_Item：分类/排序/新物微标/使用条件与反馈/记忆光标

class Scene_Item
  TABS = [
    [:all,      '全部'],
    [:medicine, '丹药'],
    [:key,      '线索手卷'],
    [:gear,     '兵甲']
  ].freeze

  SORTS = [
    [:default, '默认序'],
    [:count,   '数量降序'],
    [:usable,  '可用优先']
  ].freeze

  LIST_X = 24
  LIST_Y = 82
  LIST_W = 244
  LIST_H = 352
  ROW_H = 34
  VISIBLE_ROWS = 9

  def main
    $rb_inv_state ||= { tab: 0, sort: 0, indices: {} }
    @tab_idx = ($rb_inv_state[:tab] || 0).clamp(0, TABS.size - 1)
    @sort_idx = ($rb_inv_state[:sort] || 0).clamp(0, SORTS.size - 1)
    @top_row = 0
    @target_mode = false
    @target_idx = 0

    @backdrop = RB::UI::Backdrop.new(10, use_shot: true, dim_alpha: 214)

    @head_sp = Sprite.new
    @head_sp.z = 50
    @head_sp.bitmap = RB::UI::HiRes.bitmap(640, 80)

    @list_sp = Sprite.new
    @list_sp.z = 55
    @list_sp.x = LIST_X
    @list_sp.y = LIST_Y
    @list_sp.bitmap = RB::UI::HiRes.bitmap(LIST_W, LIST_H)

    @detail_sp = Sprite.new
    @detail_sp.z = 55
    @detail_sp.x = 278
    @detail_sp.y = 82
    @detail_sp.bitmap = RB::UI::HiRes.bitmap(338, 352)

    @foot_sp = Sprite.new
    @foot_sp.z = 60
    @foot_sp.x = 0
    @foot_sp.y = 438
    @foot_sp.bitmap = RB::UI::HiRes.bitmap(640, 42)

    rebuild_list(restore_cursor: true)
    mark_focused_seen
    redraw_all

    Graphics.transition(12)
    loop do
      Graphics.update
      Input.update
      update
      break if $scene != self
    end

    Graphics.freeze
    $rb_inv_state[:tab] = @tab_idx
    $rb_inv_state[:sort] = @sort_idx
    save_tab_cursor

    [@head_sp, @list_sp, @detail_sp, @foot_sp].each do |sp|
      next unless sp && !sp.disposed?
      sp.bitmap.dispose if sp.bitmap && !sp.bitmap.disposed?
      sp.dispose
    end
    @backdrop.dispose if @backdrop
  end

  def update
    if @target_mode
      update_target_mode
    else
      update_list_mode
    end
  end

  private

  def save_tab_cursor
    return unless @items
    it = @items[@index]
    $rb_inv_state[:indices][TABS[@tab_idx][0]] = it ? [item_tag(it), it.id, @index] : [nil, nil, @index]
  end

  def item_tag(obj)
    case obj
    when RPG::Item   then :item
    when RPG::Weapon then :weapon
    when RPG::Armor  then :armor
    end
  end

  def item_count(obj)
    case obj
    when RPG::Item   then $game_party.item_number(obj.id)
    when RPG::Weapon then $game_party.weapon_number(obj.id)
    when RPG::Armor  then $game_party.armor_number(obj.id)
    else 0
    end
  end

  def item_category(obj)
    return :gear unless obj.is_a?(RPG::Item)
    (obj.occasion == 2 || obj.occasion == 3) ? :key : :medicine
  end

  def item_usable?(obj)
    obj.is_a?(RPG::Item) && $game_party.item_can_use?(obj.id)
  end

  def new_item?(obj)
    return false unless obj && $rb_new_items
    $rb_new_items[[item_tag(obj), obj.id]] == true
  end

  def mark_focused_seen
    return unless @items && @items[@index] && $rb_new_items
    obj = @items[@index]
    $rb_new_items.delete([item_tag(obj), obj.id])
  end

  def collect_all_items
    arr = []
    if $data_items
      (1...$data_items.size).each do |i|
        arr << $data_items[i] if $game_party.item_number(i) > 0 && $data_items[i]
      end
    end
    if $data_weapons
      (1...$data_weapons.size).each do |i|
        arr << $data_weapons[i] if $game_party.weapon_number(i) > 0 && $data_weapons[i]
      end
    end
    if $data_armors
      (1...$data_armors.size).each do |i|
        arr << $data_armors[i] if $game_party.armor_number(i) > 0 && $data_armors[i]
      end
    end
    arr
  end

  def rebuild_list(restore_cursor: false)
    all = collect_all_items
    tab_key = TABS[@tab_idx][0]
    filtered = tab_key == :all ? all : all.select { |o| item_category(o) == tab_key }

    sort_key = SORTS[@sort_idx][0]
    if sort_key == :count
      filtered.sort_by! { |o| [-item_count(o), o.id] }
    elsif sort_key == :usable
      filtered.sort_by! { |o| [item_usable?(o) ? 0 : 1, item_category(o) == :medicine ? 0 : 1, o.id] }
    end

    @items = filtered
    if @items.empty?
      @index = 0
      @top_row = 0
      return
    end

    if restore_cursor && $rb_inv_state[:indices][tab_key]
      saved_tag, saved_id, saved_idx = $rb_inv_state[:indices][tab_key]
      found = saved_id ? @items.index { |o| item_tag(o) == saved_tag && o.id == saved_id } : nil
      @index = found || saved_idx.to_i.clamp(0, @items.size - 1)
    else
      @index = @index.to_i.clamp(0, @items.size - 1)
    end
    ensure_scroll
  end

  def ensure_scroll
    @top_row = @index if @index < @top_row
    @top_row = @index - VISIBLE_ROWS + 1 if @index >= @top_row + VISIBLE_ROWS
    max_top = [@items.size - VISIBLE_ROWS, 0].max
    @top_row = @top_row.clamp(0, max_top)
  end

  def update_list_mode
    if Input.trigger?(Input::B)
      $game_system.se_play($data_system.cancel_se)
      $scene = Scene_Menu.new(0)
      return
    end

    if Input.trigger?(Input::L)
      switch_tab((@tab_idx - 1) % TABS.size)
      return
    elsif Input.trigger?(Input::R)
      switch_tab((@tab_idx + 1) % TABS.size)
      return
    end
    cur_tab = defined?(RB::FX) && RB::FX.key?(43)
    tab_hit = cur_tab && !@prev_tab
    @prev_tab = cur_tab
    if tab_hit
      cycle_sort
      return
    end

    if Input.repeat?(Input::DOWN) && !@items.empty?
      $game_system.se_play($data_system.cursor_se)
      @index = (@index + 1) % @items.size
      ensure_scroll
      mark_focused_seen
      redraw_all
    elsif Input.repeat?(Input::UP) && !@items.empty?
      $game_system.se_play($data_system.cursor_se)
      @index = (@index - 1) % @items.size
      ensure_scroll
      mark_focused_seen
      redraw_all
    elsif Input.repeat?(Input::RIGHT)
      switch_tab((@tab_idx + 1) % TABS.size)
      return
    elsif Input.repeat?(Input::LEFT)
      switch_tab((@tab_idx - 1) % TABS.size)
      return
    elsif Input.trigger?(Input::C)
      use_current_item
      return
    end

    update_mouse
  end

  def switch_tab(new_tab)
    save_tab_cursor if @items
    $game_system.se_play($data_system.cursor_se)
    @tab_idx = new_tab
    rebuild_list(restore_cursor: true)
    mark_focused_seen
    redraw_all
  end

  def cycle_sort
    $game_system.se_play($data_system.cursor_se)
    @sort_idx = (@sort_idx + 1) % SORTS.size
    rebuild_list(restore_cursor: false)
    redraw_all
  end

  def update_mouse
    return unless RB.option('Mouse', true) && Input.rb_mouse_in?
    mx, my = Input.mouse_x, Input.mouse_y

    # 顶部分类签点击
    if my.between?(44, 72)
      TABS.each_with_index do |(_, lbl), i|
        tx = 28 + i * 74
        if mx.between?(tx, tx + 68) && RB.mouse_click?
          RB.consume_click
          switch_tab(i) if i != @tab_idx
          return
        end
      end
      # 右侧排序切换按钮
      if mx.between?(510, 614) && RB.mouse_click?
        RB.consume_click
        cycle_sort
        return
      end
    end

    # 列表项悬停与点击
    if !@items.empty? && mx.between?(LIST_X + 8, LIST_X + LIST_W - 8) && my.between?(LIST_Y + 14, LIST_Y + 14 + VISIBLE_ROWS * ROW_H - 1)
      row = (my - (LIST_Y + 14)) / ROW_H
      idx = @top_row + row
      if idx.between?(0, @items.size - 1)
        if Input.rb_mouse[2] && idx != @index
          $game_system.se_play($data_system.cursor_se)
          @index = idx
          mark_focused_seen
          redraw_all
        end
        if RB.mouse_click?
          RB.consume_click
          @index = idx
          mark_focused_seen
          use_current_item
          return
        end
      end
    end

    # 详情底部“使用/查验”按钮点击
    if !@items.empty? && mx.between?(480, 600) && my.between?(386, 420) && RB.mouse_click?
      RB.consume_click
      use_current_item
    end
  end

  def use_current_item
    @item = @items[@index]
    unless @item.is_a?(RPG::Item) && $game_party.item_can_use?(@item.id)
      $game_system.se_play($data_system.buzzer_se)
      return
    end

    if @item.scope >= 3
      if $game_party.actors.size <= 1
        apply_item_to_target(0)
      else
        $game_system.se_play($data_system.decision_se)
        @target_mode = true
        @target_idx = (@item.scope == 4 || @item.scope == 6) ? -1 : 0
        redraw_all
      end
    elsif @item.common_event_id > 0
      $game_temp.common_event_id = @item.common_event_id
      $game_system.se_play(@item.menu_se)
      if @item.consumable
        $game_party.lose_item(@item.id, 1)
      end
      $scene = Scene_Map.new
      $move = 0
    else
      $game_system.se_play($data_system.buzzer_se)
    end
  end

  def update_target_mode
    if Input.trigger?(Input::B)
      $game_system.se_play($data_system.cancel_se)
      @target_mode = false
      redraw_all
      return
    end
    if @target_idx >= 0 && $game_party.actors.size > 1
      if Input.repeat?(Input::DOWN) || Input.repeat?(Input::RIGHT)
        $game_system.se_play($data_system.cursor_se)
        @target_idx = (@target_idx + 1) % $game_party.actors.size
        redraw_all
      elsif Input.repeat?(Input::UP) || Input.repeat?(Input::LEFT)
        $game_system.se_play($data_system.cursor_se)
        @target_idx = (@target_idx - 1) % $game_party.actors.size
        redraw_all
      end
    end
    if Input.trigger?(Input::C)
      apply_item_to_target(@target_idx)
    end
  end

  def apply_item_to_target(t_idx)
    if $game_party.item_number(@item.id) == 0
      $game_system.se_play($data_system.buzzer_se)
      return
    end
    used = false
    if t_idx == -1
      $game_party.actors.each { |act| used |= act.item_effect(@item) }
    else
      target = $game_party.actors[t_idx]
      used = target ? target.item_effect(@item) : false
    end

    if used
      $game_system.se_play(@item.menu_se)
      $game_party.lose_item(@item.id, 1) if @item.consumable
      if $game_party.all_dead?
        $scene = Scene_Gameover.new
        return
      end
      if @item.common_event_id > 0
        $game_temp.common_event_id = @item.common_event_id
        $scene = Scene_Map.new
        $move = 0
        return
      end
      @target_mode = false unless $game_party.item_can_use?(@item.id)
      rebuild_list(restore_cursor: false)
      redraw_all
    else
      $game_system.se_play($data_system.buzzer_se)
      RB.toast('此时无需施用此物')
    end
  end

  def occasion_label(obj)
    return '佩甲兵刃' unless obj.is_a?(RPG::Item)
    case obj.occasion
    when 0 then '可用'
    when 1 then '战斗专用'
    when 2 then '平时查验'
    else '线索 / 关键'
    end
  end

  def redraw_all
    return unless @head_sp && !@head_sp.disposed?
    redraw_header
    redraw_list
    redraw_detail
    redraw_footer
  end

  def redraw_header
    b = @head_sp.bitmap
    b.clear
    t = RB::UI::Theme
    RB::UI::Type.draw(b, 28, 12, 180, 28, '行囊 · 器物', 0, size: 22, role: :inscription, color: t::PAPER_BRIGHT)
    RB::UI::Type.draw(b, 430, 16, 184, 22, "银两 #{$game_party.gold} 两", 2, size: 15, role: :num, color: t::GOLD_TEXT)

    TABS.each_with_index do |(_, lbl), i|
      tx = 28 + i * 74
      sel = (i == @tab_idx)
      if sel
        RB::UI::Assets.blit_fit(b, tx - 4, 44, 72, 26, "brushes/focus_ink_sweep.png", 175)
        RB::UI::Draw.sword_scar(b, tx + 2, 66, 56, 4, 220)
      end
      RB::UI::Type.draw(b, tx, 46, 68, 22, lbl, 1, size: sel ? 15 : 14,
                        role: sel ? :heading : :body,
                        color: sel ? t::PAPER_BRIGHT : t::PAPER_MUTED)
    end

    # 排序按钮
    RB::UI::Type.draw(b, 510, 47, 104, 22, "序：#{SORTS[@sort_idx][1]}", 2, size: 13, role: :body, color: t::GOLD_MUTED)
    RB::UI::Draw.ink_divider(b, 26, 73, 588)
  end

  def redraw_list
    b = @list_sp.bitmap
    b.clear
    t = RB::UI::Theme
    w, h = b.width, b.height
    # 开放左侧墨雾，不画四边闭框（与右侧古卷形成 38%/62% 非对称留白）
    RB::UI::Assets.blit_fit(b, 0, 0, w, h, "textures/ink_vignette_side.png", 105)

    if @items.empty?
      RB::UI::Type.draw(b, 16, 120, w - 32, 28, '行囊之中暂空如也', 1, size: 16, role: :heading, color: t::PAPER_MUTED)
      return
    end

    VISIBLE_ROWS.times do |row|
      idx = @top_row + row
      break if idx >= @items.size
      obj = @items[idx]
      ry = 14 + row * ROW_H
      sel = (idx == @index)
      usable = item_usable?(obj)
      is_key = (item_category(obj) == :key)

      if sel
        RB::UI::Draw.brush_focus(b, 4, ry, w - 8, ROW_H - 2, scar_w: 66)
      end

      RB::UI::Draw.item_icon(b, 20, ry + 4, obj.icon_name, size: 24,
                             opacity: (usable || is_key) ? 255 : 155,
                             fallback_color: is_key ? t::GOLD_MUTED : t::HEAL_JADE)

      col = if sel
              t::PAPER_BRIGHT
            elsif usable
              t::PAPER_WHITE
            elsif is_key
              t::GOLD_MUTED
            else
              t::PAPER_DIM
            end
      RB::UI::Type.draw(b, 48, ry + 3, 122, 26, obj.name, 0, size: 15, role: :heading, color: col)

      if new_item?(obj)
        RB::UI::Type.draw(b, 168, ry + 6, 26, 20, '·新', 0, size: 11, role: :ui, color: t::GOLD_MUTED)
      end

      cnt = item_count(obj)
      RB::UI::Type.draw(b, w - 52, ry + 4, 42, 24, "×#{cnt}", 2, size: 13, role: :num,
                        color: sel ? t::GOLD_TEXT : t::PAPER_MUTED)
    end

    if @items.size > VISIBLE_ROWS
      RB::UI::Type.draw(b, 12, h - 24, w - 24, 18, "#{@index + 1} / #{@items.size}", 2,
                        size: 11, role: :num, color: t::PAPER_DIM)
    end
  end

  def redraw_detail
    b = @detail_sp.bitmap
    b.clear
    t = RB::UI::Theme
    w, h = b.width, b.height
    RB::UI::Draw.ink_wash(b, 0, 0, w, h, alpha: 218, accent: :top, torn: true)

    obj = @items[@index]
    unless obj
      RB::UI::Type.draw(b, 24, 130, w - 48, 28, '未见可查之物', 1, size: 15, role: :body, color: t::PAPER_DIM)
      return
    end

    RB::UI::Draw.item_icon(b, 22, 22, obj.icon_name, size: 30,
                           fallback_color: item_category(obj) == :key ? t::GOLD_MUTED : t::HEAL_JADE)

    RB::UI::Type.draw(b, 62, 18, w - 82, 30, obj.name, 0, size: 22, role: :inscription, color: t::PAPER_BRIGHT)
    usable = item_usable?(obj)
    tag_col = usable ? t::HEAL_JADE : (item_category(obj) == :key ? t::GOLD_TEXT : t::PAPER_MUTED)
    RB::UI::Draw.badge(b, 62, 52, occasion_label(obj), active: usable, color: tag_col)
    RB::UI::Type.draw(b, w - 116, 52, 94, 18, "存量：#{item_count(obj)}", 2, size: 12, role: :num, color: t::PAPER_MUTED)

    RB::UI::Draw.ink_divider(b, 20, 84, w - 40)
    desc = obj.description.to_s.strip
    desc = '无文字铭刻之物。' if desc.empty?
    RB::UI::Type.draw(b, 22, 96, w - 44, 92, desc, 0, size: 14, role: :body, color: t::PAPER_WHITE, wrap: true)

    lines = []
    if obj.is_a?(RPG::Item)
      lines << "生命恢复：+#{obj.recover_hp}#{obj.recover_hp_rate > 0 ? " (+#{obj.recover_hp_rate}%)" : ''}" if obj.recover_hp > 0 || obj.recover_hp_rate > 0
      lines << "杀气恢复：+#{obj.recover_sp}#{obj.recover_sp_rate > 0 ? " (+#{obj.recover_sp_rate}%)" : ''}" if obj.recover_sp > 0 || obj.recover_sp_rate > 0
      lines << '可引发随身机关或手卷研读' if obj.common_event_id.to_i > 0
      lines << '仅可于厮杀战斗中取用' if obj.occasion == 1
      lines << '重要江湖物证，随行保管' if obj.occasion == 3
    elsif obj.is_a?(RPG::Weapon)
      lines << "武器攻击 +#{obj.atk}  防御 +#{obj.pdef}"
    elsif obj.is_a?(RPG::Armor)
      lines << "护体防御 +#{obj.pdef}  技防 +#{obj.mdef}"
    end

    RB::UI::Draw.ink_divider(b, 20, 198, w - 40)
    lines.first(3).each_with_index do |ln, idx|
      RB::UI::Type.draw(b, 22, 210 + idx * 24, w - 44, 22, ln, 0, size: 13, role: :body, color: t::GOLD_MUTED)
    end

    actor = $game_party.actors[0]
    if actor
      RB::UI::Type.draw(b, 22, h - 72, w - 44, 18,
                        "#{actor.name} · 生命 #{actor.hp}/#{actor.maxhp}  杀气 #{actor.sp}/#{actor.maxsp}",
                        0, size: 12, role: :num, color: t::PAPER_MUTED)
    end

    # 右下克制旧金行动提示（绝不与左侧当前项争抢朱砂焦点）
    if usable
      act_lbl = obj.common_event_id.to_i > 0 && obj.occasion == 2 ? '查验 / 动用' : '服 用'
      RB::UI::Assets.blit_fit(b, w - 134, h - 44, 114, 28, "brushes/focus_ink_sweep.png", 165)
      b.fill_rect(w - 126, h - 17, 96, 1, RB::UI::Theme.with_alpha(t::GOLD_MUTED, 155))
      RB::UI::Type.draw(b, w - 134, h - 43, 114, 24, @target_mode ? '择定目标' : "空格 · #{act_lbl}", 1,
                        size: 14, role: :heading, color: t::GOLD_TEXT)
    else
      RB::UI::Type.draw(b, w - 134, h - 40, 114, 22, '当前不可用', 2, size: 13, role: :body, color: t::PAPER_DIM)
    end
  end

  def redraw_footer
    b = @foot_sp.bitmap
    b.clear
    x = 28
    x += RB::UI::Draw.key_hint(b, x, 10, '↑↓', '择物') + 12
    x += RB::UI::Draw.key_hint(b, x, 10, '←→ / Q W', '切类') + 12
    x += RB::UI::Draw.key_hint(b, x, 10, '空格/C', '动用') + 12
    RB::UI::Draw.key_hint(b, x, 10, 'Esc', '合囊')
  end
end
