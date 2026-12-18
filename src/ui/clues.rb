# frozen_string_literal: true
# 《雨血：死镇 Remastered》v0.4 线索案卷系统 (Task 17)
# 自动收录已获重要物证与见闻线索，支持回看原始游戏对白与可选轻度思路提示（绝不直接解谜剧透）

class Scene_Clues
  TABS = [
    [:all,   '全部'],
    [:item,  '器物物证'],
    [:event, '江湖见闻']
  ].freeze

  LIST_X = 24
  LIST_Y = 82
  LIST_W = 228
  LIST_H = 350
  ROW_H = 36
  VISIBLE_ROWS = 9

  def main
    @tab_idx = 0
    @index = 0
    @top_row = 0
    @show_hint = false
    @quote_page = 0
    rebuild_list

    @backdrop = RB::UI::Backdrop.new(10, use_shot: true, dim_alpha: 214)
    @head_sp = Sprite.new; @head_sp.z = 50; @head_sp.bitmap = RB::UI::HiRes.bitmap(640, 80)
    @list_sp = Sprite.new; @list_sp.z = 55; @list_sp.x = LIST_X; @list_sp.y = LIST_Y; @list_sp.bitmap = RB::UI::HiRes.bitmap(LIST_W, LIST_H)
    @det_sp  = Sprite.new; @det_sp.z = 55; @det_sp.x = 264; @det_sp.y = 82; @det_sp.bitmap = RB::UI::HiRes.bitmap(352, 350)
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
      $scene = Scene_Menu.new(:clues)
      return
    end

    if Input.trigger?(Input::L) || Input.repeat?(Input::LEFT)
      switch_tab((@tab_idx - 1) % TABS.size)
      return
    elsif Input.trigger?(Input::R) || Input.repeat?(Input::RIGHT)
      switch_tab((@tab_idx + 1) % TABS.size)
      return
    end

    if !@clues.empty?
      if Input.repeat?(Input::DOWN)
        $game_system.se_play($data_system.cursor_se)
        @index = (@index + 1) % @clues.size
        @show_hint = false
        @quote_page = 0
        ensure_scroll
        redraw_all
      elsif Input.repeat?(Input::UP)
        $game_system.se_play($data_system.cursor_se)
        @index = (@index - 1) % @clues.size
        @show_hint = false
        @quote_page = 0
        ensure_scroll
        redraw_all
      elsif Input.trigger?(Input::C)
        $game_system.se_play($data_system.decision_se)
        @show_hint = !@show_hint
        redraw_all
      end
    end
    update_mouse
  end

  private

  def rebuild_list
    all = RB::ExtState.unlocked_clues
    tk = TABS[@tab_idx][0]
    @clues = tk == :all ? all : all.select { |c| c[:kind] == tk }
    @index = @index.clamp(0, [@clues.size - 1, 0].max)
    @show_hint = false
    @quote_page = 0
    ensure_scroll
  end

  def ensure_scroll
    @top_row = @index if @index < @top_row
    @top_row = @index - VISIBLE_ROWS + 1 if @index >= @top_row + VISIBLE_ROWS
    max_top = [@clues.size - VISIBLE_ROWS, 0].max
    @top_row = @top_row.clamp(0, max_top)
  end

  def switch_tab(nt)
    $game_system.se_play($data_system.cursor_se)
    @tab_idx = nt
    @index = 0
    rebuild_list
    redraw_all
  end

  def update_mouse
    return unless RB.option('Mouse', true) && Input.rb_mouse_in?
    mx, my = Input.mouse_x, Input.mouse_y
    if my.between?(44, 72) && RB.mouse_click?
      TABS.each_with_index do |_, i|
        tx = 24 + i * 86
        if mx.between?(tx, tx + 80)
          RB.consume_click
          switch_tab(i) if i != @tab_idx
          return
        end
      end
    end
    if !@clues.empty? && mx.between?(LIST_X + 4, LIST_X + LIST_W - 4) && my.between?(LIST_Y + 10, LIST_Y + 10 + VISIBLE_ROWS * ROW_H - 1)
      idx = @top_row + (my - (LIST_Y + 10)) / ROW_H
      if idx.between?(0, @clues.size - 1)
        if Input.rb_mouse[2] && idx != @index
          $game_system.se_play($data_system.cursor_se)
          @index = idx
          @show_hint = false
          redraw_all
        end
        if RB.mouse_click?
          RB.consume_click
          @index = idx
          @show_hint = !@show_hint
          redraw_all
        end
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
    RB::UI::Type.draw(b, 24, 12, 200, 30, '线索 · 案卷', 0, size: 22, role: :inscription, color: t::PAPER_BRIGHT)
    RB::UI::Type.draw(b, 410, 16, 206, 22, "已收录 #{RB::ExtState.unlocked_clues.size} / #{RB::V04Data::CLUES.size}", 2,
                      size: 13, role: :num, color: t::GOLD_MUTED)

    TABS.each_with_index do |(_, lbl), i|
      tx = 24 + i * 86
      sel = (i == @tab_idx)
      if sel
        RB::UI::Assets.blit_fit(b, tx - 4, 44, 82, 26, "brushes/focus_ink_sweep.png", 175)
        b.fill_rect(tx + 4, 67, 64, 1, RB::UI::Theme.with_alpha(t::GOLD_TEXT, 190))
      end
      RB::UI::Type.draw(b, tx, 46, 76, 22, lbl, 1, size: sel ? 14 : 13, role: sel ? :heading : :body,
                        color: sel ? t::GOLD_TEXT : t::PAPER_MUTED)
    end
    RB::UI::Draw.ink_divider(b, 22, 73, 594)
  end

  def redraw_list
    b = @list_sp.bitmap
    b.clear
    t = RB::UI::Theme
    w, h = b.width, b.height
    RB::UI::Assets.blit_fit(b, 0, 0, w, h, "textures/ink_vignette_side.png", 105)

    if @clues.empty?
      RB::UI::Type.draw(b, 14, 110, w - 28, 28, '此卷暂未收录线索', 1, size: 14, role: :heading, color: t::PAPER_DIM)
      return
    end

    VISIBLE_ROWS.times do |row|
      idx = @top_row + row
      break if idx >= @clues.size
      cl = @clues[idx]
      ry = 10 + row * ROW_H
      sel = (idx == @index)
      RB::UI::Draw.brush_focus(b, 4, ry, w - 8, ROW_H - 2, scar_w: 62) if sel

      it = cl[:item_id] && $data_items ? $data_items[cl[:item_id]] : nil
      RB::UI::Draw.item_icon(b, 18, ry + 5, it ? it.icon_name : nil, size: 22,
                             fallback_color: cl[:kind] == :item ? t::GOLD_TEXT : t::ASH_MIST)
      RB::UI::Type.draw(b, 44, ry + 5, w - 54, 24, cl[:title], 0, size: 13, role: :heading,
                        color: sel ? t::PAPER_BRIGHT : t::PAPER_WHITE)
    end
  end

  def redraw_detail
    b = @det_sp.bitmap
    b.clear
    t = RB::UI::Theme
    w, h = b.width, b.height
    RB::UI::Draw.ink_wash(b, 0, 0, w, h, alpha: 218, accent: :top, torn: true)

    cl = @clues[@index]
    unless cl
      RB::UI::Type.draw(b, 24, 120, w - 48, 28, '随旅途深入探访，关键证物与传闻将自动归档于此。', 1,
                        size: 13, role: :body, color: t::PAPER_MUTED, wrap: true)
      return
    end

    RB::UI::Type.draw(b, 22, 18, w - 104, 28, cl[:title], 0, size: 20, role: :inscription, color: t::PAPER_BRIGHT)
    RB::UI::Draw.badge(b, w - 84, 22, cl[:kind] == :item ? '器物物证' : '江湖见闻', active: true, color: t::GOLD_TEXT)
    RB::UI::Draw.ink_divider(b, 20, 52, w - 40)

    RB::UI::Type.draw(b, 22, 62, w - 44, 62, cl[:note], 0, size: 14, role: :body, color: t::PAPER_WHITE, wrap: true)
    RB::UI::Draw.ink_divider(b, 20, 128, w - 40)

    RB::UI::Type.draw(b, 22, 138, 160, 20, '原话摘录', 0, size: 13, role: :heading, color: t::GOLD_MUTED)
    qs = cl[:quotes] || []
    if qs.empty?
      RB::UI::Type.draw(b, 22, 162, w - 44, 24, '无原话留档。', 0, size: 13, role: :body, color: t::PAPER_DIM)
    else
      merged = qs.map { |q| q.to_s.strip }.reject(&:empty?).join('')
      quote_text = "「#{merged}」"
      RB::UI::Type.draw(b, 22, 162, w - 44, 102, quote_text, 0, size: 12, role: :body, color: t::PAPER_MUTED, wrap: true)
    end

    RB::UI::Draw.ink_divider(b, 20, 268, w - 40)
    if @show_hint
      RB::UI::Type.draw(b, 22, 278, 140, 18, '轻度查探思路', 0, size: 12, role: :heading, color: t::GOLD_TEXT)
      RB::UI::Type.draw(b, 22, 298, w - 44, 42, cl[:hint], 0, size: 13, role: :body, color: t::PAPER_BRIGHT, wrap: true)
    else
      RB::UI::Assets.blit_fit(b, 22, 286, 176, 28, "brushes/focus_ink_sweep.png", 155)
      b.fill_rect(28, 313, 152, 1, RB::UI::Theme.with_alpha(t::GOLD_MUTED, 150))
      RB::UI::Type.draw(b, 22, 288, 176, 24, '空格 · 查阅轻度提示', 1, size: 13, role: :heading, color: t::GOLD_TEXT)
    end
  end

  def redraw_foot
    b = @foot_sp.bitmap
    b.clear
    x = 24
    x += RB::UI::Draw.key_hint(b, x, 10, '↑↓', '择卷') + 12
    x += RB::UI::Draw.key_hint(b, x, 10, '←→ / Q W', '切类') + 12
    x += RB::UI::Draw.key_hint(b, x, 10, '空格/C', '显隐提示') + 12
    RB::UI::Draw.key_hint(b, x, 10, 'Esc', '合卷')
  end
end

if defined?(RB::UI::MenuRegistry)
  RB::UI::MenuRegistry.register(key: :clues, label: '线索', hint: '审视已获物证、原话摘录与轻度推演提示', order: 52) do
    $scene = Scene_Clues.new
  end
end
