# frozen_string_literal: true
# 《雨血：死镇 Remastered》v0.4 江湖手记 (Task 14)
# 无剧透记录已历剧情、当前调查方向、已知人物/线索摘要；36%/64% 开放左栏非对称古卷布局

class Scene_Journal
  LIST_X = 24
  LIST_Y = 82
  LIST_W = 224
  LIST_H = 350
  ROW_H = 36
  VISIBLE_ROWS = 9

  def main
    @entries = RB::ExtState.unlocked_journal
    @index = [@entries.size - 1, 0].max
    @top_row = 0
    ensure_scroll

    @backdrop = RB::UI::Backdrop.new(10, use_shot: true, dim_alpha: 214)
    @head_sp = Sprite.new; @head_sp.z = 50; @head_sp.bitmap = RB::UI::HiRes.bitmap(640, 80)
    @list_sp = Sprite.new; @list_sp.z = 55; @list_sp.x = LIST_X; @list_sp.y = LIST_Y; @list_sp.bitmap = RB::UI::HiRes.bitmap(LIST_W, LIST_H)
    @det_sp  = Sprite.new; @det_sp.z = 55; @det_sp.x = 262; @det_sp.y = 82; @det_sp.bitmap = RB::UI::HiRes.bitmap(354, 350)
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
    [@head_sp, @list_sp, @det_sp, @foot_sp].each do |sp|
      next unless sp && !sp.disposed?
      sp.bitmap.dispose if sp.bitmap && !sp.bitmap.disposed?
      sp.dispose
    end
    @backdrop.dispose if @backdrop
  end

  def update
    if Input.trigger?(Input::B)
      $game_system.se_play($data_system.cancel_se)
      $scene = Scene_Menu.new(:journal)
      return
    end
    if !@entries.empty?
      if Input.repeat?(Input::DOWN)
        $game_system.se_play($data_system.cursor_se)
        @index = (@index + 1) % @entries.size
        ensure_scroll
        redraw_all
      elsif Input.repeat?(Input::UP)
        $game_system.se_play($data_system.cursor_se)
        @index = (@index - 1) % @entries.size
        ensure_scroll
        redraw_all
      end
    end
    update_mouse
  end

  private

  def ensure_scroll
    @top_row = @index if @index < @top_row
    @top_row = @index - VISIBLE_ROWS + 1 if @index >= @top_row + VISIBLE_ROWS
    max_top = [@entries.size - VISIBLE_ROWS, 0].max
    @top_row = @top_row.clamp(0, max_top)
  end

  def update_mouse
    return unless RB.option('Mouse', true) && Input.rb_mouse_in? && !@entries.empty?
    mx, my = Input.mouse_x, Input.mouse_y
    return unless mx.between?(LIST_X + 4, LIST_X + LIST_W - 4) && my.between?(LIST_Y + 10, LIST_Y + 10 + VISIBLE_ROWS * ROW_H - 1)
    idx = @top_row + (my - (LIST_Y + 10)) / ROW_H
    if idx.between?(0, @entries.size - 1) && (Input.rb_mouse[2] || RB.mouse_click?)
      RB.consume_click if RB.mouse_click?
      if idx != @index
        $game_system.se_play($data_system.cursor_se)
        @index = idx
        redraw_all
      end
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
    RB::UI::Type.draw(b, 24, 12, 200, 30, '江湖手记 · 纪行', 0, size: 22, role: :inscription, color: t::PAPER_BRIGHT)
    clues_n = RB::ExtState.unlocked_clues.size
    chars_n = RB::ExtState.unlocked_characters.size
    RB::UI::Type.draw(b, 356, 16, 260, 22, "纪事 #{@entries.size} 篇  ·  人物 #{chars_n}  ·  线索 #{clues_n}", 2,
                      size: 12, role: :num, color: t::GOLD_MUTED)
    latest = @entries.last
    obj_txt = latest ? "当下查探：#{latest[:objective]}" : '初入死镇，暂未录得江湖异闻。'
    RB::UI::Type.draw(b, 24, 46, 592, 20, obj_txt, 0, size: 13, role: :body, color: t::GOLD_TEXT)
    RB::UI::Draw.ink_divider(b, 22, 72, 594)
  end

  def redraw_list
    b = @list_sp.bitmap
    b.clear
    t = RB::UI::Theme
    w, h = b.width, b.height
    RB::UI::Assets.blit_fit(b, 0, 0, w, h, "textures/ink_vignette_side.png", 105)

    if @entries.empty?
      RB::UI::Type.draw(b, 14, 110, w - 28, 28, '尚无行旅记录', 1, size: 15, role: :heading, color: t::PAPER_DIM)
      return
    end

    VISIBLE_ROWS.times do |row|
      idx = @top_row + row
      break if idx >= @entries.size
      en = @entries[idx]
      ry = 10 + row * ROW_H
      sel = (idx == @index)
      is_cur = (idx == @entries.size - 1)

      RB::UI::Draw.brush_focus(b, 4, ry, w - 8, ROW_H - 2, scar_w: 62) if sel
      RB::UI::Type.draw(b, 18, ry + 5, 148, 24, en[:title], 0, size: 14, role: :heading,
                        color: sel ? t::PAPER_BRIGHT : t::PAPER_WHITE)
      RB::UI::Type.draw(b, w - 52, ry + 6, 42, 20, is_cur ? '当前' : '已历', 2, size: 11, role: :ui,
                        color: is_cur ? t::GOLD_TEXT : t::PAPER_DIM)
    end
  end

  def redraw_detail
    b = @det_sp.bitmap
    b.clear
    t = RB::UI::Theme
    w, h = b.width, b.height
    RB::UI::Draw.ink_wash(b, 0, 0, w, h, alpha: 218, accent: :top, torn: true)

    en = @entries[@index]
    unless en
      RB::UI::Type.draw(b, 24, 120, w - 48, 28, '踏入庞镇后将自动录下沿途见闻。', 1, size: 14, role: :body, color: t::PAPER_MUTED)
      return
    end

    is_cur = (@index == @entries.size - 1)
    RB::UI::Type.draw(b, 22, 18, w - 104, 30, en[:title], 0, size: 22, role: :inscription, color: t::PAPER_BRIGHT)
    RB::UI::Draw.badge(b, w - 84, 24, is_cur ? '当前阶段' : '往事已录', active: is_cur, color: is_cur ? t::GOLD_TEXT : t::PAPER_MUTED)

    RB::UI::Draw.ink_divider(b, 20, 56, w - 40)
    RB::UI::Type.draw(b, 22, 68, 120, 20, '已历实录', 0, size: 13, role: :heading, color: t::GOLD_MUTED)
    RB::UI::Type.draw(b, 22, 94, w - 44, 108, en[:summary], 0, size: 14, role: :body, color: t::PAPER_WHITE, wrap: true)

    RB::UI::Draw.ink_divider(b, 20, 206, w - 40)
    RB::UI::Type.draw(b, 22, 218, 140, 20, '查探线索与去向', 0, size: 13, role: :heading, color: t::GOLD_TEXT)
    RB::UI::Type.draw(b, 22, 244, w - 44, 72, en[:objective], 0, size: 14, role: :body, color: t::PAPER_BRIGHT, wrap: true)
  end

  def redraw_foot
    b = @foot_sp.bitmap
    b.clear
    x = 24
    x += RB::UI::Draw.key_hint(b, x, 10, '↑↓', '翻阅篇章') + 12
    RB::UI::Draw.key_hint(b, x, 10, 'Esc', '合卷')
  end
end

if defined?(RB::UI::MenuRegistry)
  RB::UI::MenuRegistry.register(key: :journal, label: '手记', hint: '回溯已历雨夜事件与当前调查脉络', order: 46) do
    $scene = Scene_Journal.new
  end
end
