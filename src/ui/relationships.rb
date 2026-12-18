# frozen_string_literal: true
# 《雨血：死镇 Remastered》v0.4 水墨档案人物关系图 (Task 16)
# 仅渲染当前进度已解锁的人物节点与关系连线，支持缩放平移与点选详查，克制水墨档案风

class Scene_Relationships
  GRAPH_X = 24
  GRAPH_Y = 76
  GRAPH_W = 390
  GRAPH_H = 354

  INFO_X = 424
  INFO_Y = 76
  INFO_W = 194
  INFO_H = 354

  def initialize(focus_char_id = 'char_soul')
    @init_id = focus_char_id
  end

  def main
    @chars = RB::ExtState.unlocked_characters
    @rels  = RB::ExtState.unlocked_relationships
    @index = @chars.index { |c| c[:def][:id] == @init_id } || 0
    @zoom = 1.0
    @pan_x = 0.0
    @pan_y = 0.0

    @backdrop = RB::UI::Backdrop.new(10, use_shot: true, dim_alpha: 218)
    @head_sp  = Sprite.new; @head_sp.z = 50; @head_sp.bitmap = RB::UI::HiRes.bitmap(640, 74)
    @graph_sp = Sprite.new; @graph_sp.z = 55; @graph_sp.x = GRAPH_X; @graph_sp.y = GRAPH_Y; @graph_sp.bitmap = RB::UI::HiRes.bitmap(GRAPH_W, GRAPH_H)
    @info_sp  = Sprite.new; @info_sp.z = 55; @info_sp.x = INFO_X; @info_sp.y = INFO_Y; @info_sp.bitmap = RB::UI::HiRes.bitmap(INFO_W, INFO_H)
    @foot_sp  = Sprite.new; @foot_sp.z = 60; @foot_sp.y = 438; @foot_sp.bitmap = RB::UI::HiRes.bitmap(640, 42)

    redraw_all
    Graphics.transition(12)
    loop do
      Graphics.update
      Input.update
      update
      break if $scene != self
    end
    Graphics.freeze
    [@head_sp, @graph_sp, @info_sp, @foot_sp].each do |sp|
      next unless sp && !sp.disposed?
      sp.bitmap.dispose if sp.bitmap && !sp.bitmap.disposed?
      sp.dispose
    end
    @backdrop.dispose if @backdrop
  end

  def update
    if Input.trigger?(Input::B)
      $game_system.se_play($data_system.cancel_se)
      $scene = Scene_Menu.new(:characters)
      return
    end

    if Input.trigger?(Input::L) || Input.trigger?(Input::R)
      $game_system.se_play($data_system.decision_se)
      cur_id = current_char ? current_char[:def][:id] : nil
      $scene = Scene_Characters.new(cur_id)
      return
    end

    if Input.trigger?(Input::C)
      $game_system.se_play($data_system.cursor_se)
      @zoom = (@zoom > 1.1) ? 1.0 : 1.35
      center_on_current
      redraw_all
      return
    end

    if @chars.size > 1
      if Input.repeat?(Input::RIGHT) || Input.repeat?(Input::DOWN)
        $game_system.se_play($data_system.cursor_se)
        @index = (@index + 1) % @chars.size
        center_on_current if @zoom > 1.1
        redraw_all
      elsif Input.repeat?(Input::LEFT) || Input.repeat?(Input::UP)
        $game_system.se_play($data_system.cursor_se)
        @index = (@index - 1) % @chars.size
        center_on_current if @zoom > 1.1
        redraw_all
      end
    end

    update_mouse
  end

  private

  def current_char
    @chars[@index] || @chars[0]
  end

  def center_on_current
    if @zoom <= 1.1
      @pan_x = 0.0; @pan_y = 0.0
      return
    end
    ce = current_char
    return unless ce
    c = ce[:def]
    @pan_x = (GRAPH_W / 2.0 - c[:rel_x] * @zoom).clamp(-(GRAPH_W * (@zoom - 1.0)), 24.0)
    @pan_y = (GRAPH_H / 2.0 - c[:rel_y] * @zoom).clamp(-(GRAPH_H * (@zoom - 1.0)), 24.0)
  end

  def node_xy(c)
    [(c[:rel_x] * @zoom + @pan_x).round, (c[:rel_y] * @zoom + @pan_y).round]
  end

  def update_mouse
    return unless RB.option('Mouse', true) && Input.rb_mouse_in?
    mx, my = Input.mouse_x, Input.mouse_y
    if my.between?(14, 44) && mx.between?(480, 616) && RB.mouse_click?
      RB.consume_click
      $game_system.se_play($data_system.decision_se)
      $scene = Scene_Characters.new(current_char ? current_char[:def][:id] : nil)
      return
    end
    gx, gy = mx - GRAPH_X, my - GRAPH_Y
    return unless gx.between?(0, GRAPH_W) && gy.between?(0, GRAPH_H)
    @chars.each_with_index do |ce, i|
      nx, ny = node_xy(ce[:def])
      next unless (gx - nx).abs <= 24 && (gy - ny).abs <= 24
      if (Input.rb_mouse[2] || RB.mouse_click?) && i != @index
        RB.consume_click if RB.mouse_click?
        $game_system.se_play($data_system.cursor_se)
        @index = i
        redraw_all
      end
      break
    end
  end

  def edge_color(kind, highlight)
    t = RB::UI::Theme
    base = case kind
           when :hostile, :rival then t::VERMILION_CORE
           when :bond, :mentor   then t::GOLD_TEXT
           else t::ASH_MIST
           end
    RB::UI::Theme.with_alpha(base, highlight ? 225 : 120)
  end

  def draw_line(bmp, x0, y0, x1, y1, color, thick: 2)
    dx = x1 - x0; dy = y1 - y0
    steps = [dx.abs, dy.abs, 1].max
    (0..steps).each do |i|
      px = (x0 + dx * i.to_f / steps).round
      py = (y0 + dy * i.to_f / steps).round
      next unless px.between?(4, bmp.width - 5) && py.between?(4, bmp.height - 5)
      bmp.fill_rect(px, py, thick, thick, color)
    end
  end

  def redraw_all
    return unless @head_sp && !@head_sp.disposed?
    redraw_head
    redraw_graph
    redraw_info
    redraw_foot
  end

  def redraw_head
    b = @head_sp.bitmap
    b.clear
    t = RB::UI::Theme
    RB::UI::Type.draw(b, 24, 12, 200, 30, '人物关系图谱', 0, size: 22, role: :inscription, color: t::PAPER_BRIGHT)
    RB::UI::Type.draw(b, 24, 44, 400, 20, "已明渊源 #{@rels.size} 条 · 红线宿敌 / 旧金羁绊 / 青灰因果", 0,
                      size: 12, role: :body, color: t::PAPER_MUTED)
    RB::UI::Assets.blit_fit(b, 480, 14, 136, 28, "brushes/focus_ink_sweep.png", 165)
    b.fill_rect(488, 41, 118, 1, RB::UI::Theme.with_alpha(t::GOLD_MUTED, 155))
    RB::UI::Type.draw(b, 480, 16, 136, 24, 'Q/W · 返回人物志', 1, size: 13, role: :heading, color: t::GOLD_TEXT)
    RB::UI::Draw.ink_divider(b, 22, 66, 594)
  end

  def redraw_graph
    b = @graph_sp.bitmap
    b.clear
    t = RB::UI::Theme
    w, h = b.width, b.height
    RB::UI::Draw.ink_wash(b, 0, 0, w, h, alpha: 214, accent: :top, torn: true)
    RB::UI::Assets.blit_fit(b, 8, 8, w - 16, h - 16, "textures/rice_paper_tile.png", 30)

    cur_id = current_char ? current_char[:def][:id] : nil
    by_id = @chars.each_with_object({}) { |ce, map| map[ce[:def][:id]] = ce[:def] }

    # 1. 绘制关系连线
    @rels.each do |r|
      ca = by_id[r[:a]]; cb = by_id[r[:b]]
      next unless ca && cb
      x0, y0 = node_xy(ca); x1, y1 = node_xy(cb)
      hl = (r[:a] == cur_id || r[:b] == cur_id)
      draw_line(b, x0, y0, x1, y1, edge_color(r[:kind], hl), thick: hl ? 2 : 1)
      if hl
        # 沿连线微偏法向避让节点文字，用轻墨晕替代方块标签
        mx = (x0 * 0.45 + x1 * 0.55).round
        my = (y0 * 0.45 + y1 * 0.55).round - ((y0 - y1).abs < 45 ? 12 : 0)
        if mx.between?(40, w - 40) && my.between?(18, h - 18)
          RB::UI::Assets.blit_fit(b, mx - 38, my - 9, 76, 18, "brushes/focus_ink_sweep.png", 165)
          RB::UI::Type.draw(b, mx - 36, my - 8, 72, 16, r[:label], 1, size: 10, role: :body, color: t::GOLD_TEXT)
        end
      end
    end

    # 2. 绘制已解锁人物肖像节点（柔和墨晕 + 朱砂剑痕指示，无生硬亮红矩形框）
    @chars.each_with_index do |ce, i|
      c = ce[:def]
      nx, ny = node_xy(c)
      next unless nx.between?(20, w - 20) && ny.between?(24, h - 28)
      sel = (i == @index)
      nw = sel ? 40 : 30
      nh = sel ? 48 : 36
      if sel
        RB::UI::Assets.blit_fit(b, nx - nw / 2 - 12, ny - nh / 2 - 6, nw + 24, nh + 12, "brushes/focus_ink_sweep.png", 220)
      end
      Scene_Characters.draw_char_portrait(b, nx - nw / 2, ny - nh / 2, nw, nh, c)
      RB::UI::Type.draw(b, nx - 44, ny + nh / 2 + 2, 88, 18, c[:name], 1,
                        size: sel ? 13 : 11, role: sel ? :heading : :body,
                        color: sel ? t::PAPER_BRIGHT : t::PAPER_MUTED)
      if sel
        RB::UI::Assets.blit_fit(b, nx - 22, ny + nh / 2 + 19, 44, 6, "symbols/sword_scar_cursor.png", 215)
      end
    end
  end

  def redraw_info
    b = @info_sp.bitmap
    b.clear
    t = RB::UI::Theme
    w, h = b.width, b.height
    RB::UI::Assets.blit_fit(b, 0, 0, w, h, "textures/ink_vignette_side.png", 115)

    ce = current_char
    return unless ce
    c = ce[:def]

    Scene_Characters.draw_char_portrait(b, 12, 12, 54, 68, c)
    RB::UI::Type.draw(b, 74, 14, w - 82, 26, c[:name], 0, size: 18, role: :inscription, color: t::PAPER_BRIGHT)
    RB::UI::Type.draw(b, 74, 44, w - 82, 18, c[:title], 0, size: 12, role: :body, color: t::GOLD_MUTED)
    RB::UI::Draw.ink_divider(b, 10, 88, w - 20)

    RB::UI::Type.draw(b, 12, 98, w - 24, 20, '已知渊源脉络', 0, size: 13, role: :heading, color: t::GOLD_TEXT)
    my_rels = @rels.select { |r| r[:a] == c[:id] || r[:b] == c[:id] }
    if my_rels.empty?
      RB::UI::Type.draw(b, 12, 126, w - 24, 48, '此刻尚无已查明之人物纠葛。', 0, size: 12, role: :body, color: t::PAPER_DIM, wrap: true)
      return
    end

    cy = 124
    my_rels.first(3).each do |r|
      other_id = (r[:a] == c[:id]) ? r[:b] : r[:a]
      oc = RB::V04Data::CHARACTERS.find { |x| x[:id] == other_id }
      RB::UI::Type.draw(b, 12, cy, w - 24, 18, "· #{oc ? oc[:name] : other_id}｜#{r[:label]}", 0,
                        size: 12, role: :heading, color: t::PAPER_BRIGHT)
      RB::UI::Type.draw(b, 12, cy + 19, w - 24, 52, r[:desc], 0, size: 11, role: :body, color: t::PAPER_MUTED, wrap: true)
      cy += 74
    end
  end

  def redraw_foot
    b = @foot_sp.bitmap
    b.clear
    x = 24
    x += RB::UI::Draw.key_hint(b, x, 10, '↑↓←→', '择人') + 12
    x += RB::UI::Draw.key_hint(b, x, 10, '空格/C', '缩放') + 12
    x += RB::UI::Draw.key_hint(b, x, 10, 'Q/W', '人物志') + 12
    RB::UI::Draw.key_hint(b, x, 10, 'Esc', '合图')
  end
end
