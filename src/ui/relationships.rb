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

  def draw_line(bmp, x0, y0, x1, y1, color, thick: 1)
    # P1-7：Xiaolin Wu 抗锯齿平滑斜线绘制，彻底消除阶梯锯齿
    steep = (y1 - y0).abs > (x1 - x0).abs
    if steep
      x0, y0 = y0, x0
      x1, y1 = y1, x1
    end
    if x0 > x1
      x0, x1 = x1, x0
      y0, y1 = y1, y0
    end
    dx = (x1 - x0).to_f
    dy = (y1 - y0).to_f
    grad = dx.abs < 0.0001 ? 0.0 : (dy / dx)
    base_a = color.alpha
    plot = lambda do |px, py, cov|
      c = cov.clamp(0.0, 1.0)
      return if c <= 0.04
      rx, ry = steep ? [py, px] : [px, py]
      return unless rx.between?(4, bmp.width - 5) && ry.between?(4, bmp.height - 5)
      ac = Color.new(color.red, color.green, color.blue, (base_a * c).round.clamp(0, 255))
      bmp.fill_rect(rx, ry, 1, 1, ac)
    end
    y = y0.to_f
    (x0.round..x1.round).each do |x|
      iy = y.floor
      frac = y - iy
      if thick >= 2
        plot.call(x, iy - 1, (1.0 - frac) * 0.55)
        plot.call(x, iy, 1.0)
        plot.call(x, iy + 1, 0.85)
        plot.call(x, iy + 2, frac * 0.55)
      else
        plot.call(x, iy, 1.0 - frac)
        plot.call(x, iy + 1, frac)
      end
      y += grad
    end
  end

  def box_overlap?(a, b)
    ix = [a[0] + a[2], b[0] + b[2]].min - [a[0], b[0]].max
    iy = [a[1] + a[3], b[1] + b[3]].min - [a[1], b[1]].max
    ix > 0 && iy > 0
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

    # 预计算全部节点避让包围盒（头像 + 节点名 + 聚焦剑痕），供 P0-2 边标签碰撞避让使用
    node_boxes = @chars.each_with_index.map do |ce, i|
      nx, ny = node_xy(ce[:def])
      sel = (i == @index)
      nw = sel ? 40 : 30
      nh = sel ? 48 : 36
      [nx - 44, ny - nh / 2 - 6, 88, nh + 30]
    end

    # 1. 先绘制全部关系连线（抗锯齿丝线）
    @rels.each do |r|
      ca = by_id[r[:a]]; cb = by_id[r[:b]]
      next unless ca && cb
      x0, y0 = node_xy(ca); x1, y1 = node_xy(cb)
      hl = (r[:a] == cur_id || r[:b] == cur_id)
      draw_line(b, x0, y0, x1, y1, edge_color(r[:kind], hl), thick: hl ? 2 : 1)
    end

    # 2. 绘制已解锁人物节点（行走图 Characters/ 统一转为典雅篆墨大字印，杜绝微观像素小人）
    @chars.each_with_index do |ce, i|
      c = ce[:def]
      nx, ny = node_xy(c)
      next unless nx.between?(20, w - 20) && ny.between?(24, h - 28)
      sel = (i == @index)
      nw = sel ? 40 : 30
      nh = sel ? 48 : 36
      if sel
        RB::UI::Assets.blit_fit(b, nx - nw / 2 - 12, ny - nh / 2 - 6, nw + 24, nh + 12, "brushes/focus_ink_sweep.png", 210)
      end
      disp_name = ce[:name] || c[:name]
      raw_portrait = ce.key?(:portrait) ? ce[:portrait] : c[:portrait]
      node_portrait = (raw_portrait && raw_portrait.include?('Characters/')) ? nil : raw_portrait
      Scene_Characters.draw_char_portrait(b, nx - nw / 2, ny - nh / 2, nw, nh, c, portrait_override: node_portrait, name_override: disp_name)
      RB::UI::Type.draw(b, nx - 44, ny + nh / 2 + 2, 88, 18, disp_name, 1,
                        size: sel ? 13 : 11, role: sel ? :heading : :body,
                        color: sel ? t::PAPER_BRIGHT : t::PAPER_MUTED)
      if sel
        RB::UI::Assets.blit_fit(b, nx - 22, ny + nh / 2 + 19, 44, 6, "symbols/sword_scar_cursor.png", 215)
      end
    end

    # 3. 绘制全部关系标签（高亮边优先，严格碰撞避让所有节点盒与已放标签，绝不叠压撞字）
    placed_labels = []
    ordered_rels = @rels.sort_by { |r| (r[:a] == cur_id || r[:b] == cur_id) ? 0 : 1 }
    ordered_rels.each do |r|
      ca = by_id[r[:a]]; cb = by_id[r[:b]]
      next unless ca && cb
      x0, y0 = node_xy(ca); x1, y1 = node_xy(cb)
      hl = (r[:a] == cur_id || r[:b] == cur_id)
      dx = (x1 - x0).to_f; dy = (y1 - y0).to_f
      len = Math.hypot(dx, dy)
      next if len < 36
      nx_p = -dy / len; ny_p = dx / len
      lw, lh = 72, 16
      chosen = nil
      [0.50, 0.42, 0.58, 0.34, 0.66, 0.28, 0.72].each do |t_pos|
        bx = x0 + dx * t_pos
        by = y0 + dy * t_pos
        [0, -14, 14, -26, 26, -38, 38].each do |perp|
          cx = (bx + nx_p * perp).round
          cy = (by + ny_p * perp).round
          rect = [cx - lw / 2, cy - lh / 2, lw, lh]
          next if rect[0] < 8 || rect[1] < 8 || rect[0] + lw > w - 8 || rect[1] + lh > h - 8
          next if node_boxes.any? { |nb| box_overlap?(rect, nb) }
          next if placed_labels.any? { |pl| box_overlap?(rect, pl) }
          chosen = [cx, cy, rect]
          break
        end
        break if chosen
      end
      next unless chosen
      cx, cy, rect = chosen
      placed_labels << rect
      RB::UI::Assets.blit_fit(b, cx - lw / 2 - 2, cy - lh / 2 - 1, lw + 4, lh + 2,
                              "brushes/focus_ink_sweep.png", hl ? 185 : 130)
      RB::UI::Type.draw(b, cx - lw / 2, cy - lh / 2 + 1, lw, lh - 2, r[:label], 1,
                        size: 10, role: :body, color: hl ? t::GOLD_TEXT : t::PAPER_MUTED, shadow: true)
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

    disp_name = ce[:name] || c[:name]
    disp_title = ce[:title] || c[:title]
    disp_portrait = ce.key?(:portrait) ? ce[:portrait] : c[:portrait]
    Scene_Characters.draw_char_portrait(b, 12, 12, 54, 68, c, portrait_override: disp_portrait, name_override: disp_name)
    RB::UI::Type.draw(b, 74, 14, w - 82, 26, disp_name, 0, size: 18, role: :inscription, color: t::PAPER_BRIGHT)
    RB::UI::Type.draw(b, 74, 44, w - 82, 18, disp_title, 0, size: 12, role: :body, color: t::GOLD_MUTED)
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
      oname = RB::CharacterUnlockResolver.display_name_for(other_id)
      RB::UI::Type.draw(b, 12, cy, w - 24, 18, "· #{oname.empty? ? other_id : oname}｜#{r[:label]}", 0,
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
