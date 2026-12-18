# frozen_string_literal: true
# 《雨血：死镇 Remastered》v0.4 可探索江湖拓扑地图 (Task 13)
# 严格基于 29 张真实 playable 地图与 163 条转移关系；未探索区域隐藏为雾中微点，绝不暴露过场/测试图

class Scene_WorldMap
  CANVAS_X = 24
  CANVAS_Y = 74
  CANVAS_W = 404
  CANVAS_H = 358

  DETAIL_X = 438
  DETAIL_Y = 74
  DETAIL_W = 180
  DETAIL_H = 358

  def main
    @explored = RB::ExtState.explored_maps.dup
    cur_mid = $game_map ? $game_map.map_id : 1
    if RB::ExtState.playable_map?(cur_mid) && !@explored.include?(cur_mid)
      RB::ExtState.record_map(cur_mid, notify: false)
      @explored = RB::ExtState.explored_maps.dup
    end
    @explored = [1] if @explored.empty?
    @current_map_id = RB::ExtState.playable_map?(cur_mid) ? cur_mid : @explored.last
    @sel_idx = @explored.index(@current_map_id) || 0
    @zoom = 1.0
    @pan_x = 0.0
    @pan_y = 0.0
    center_on_selected if @zoom > 1.0

    @backdrop = RB::UI::Backdrop.new(10, use_shot: true, dim_alpha: 218)
    @head_sp = Sprite.new; @head_sp.z = 50; @head_sp.bitmap = RB::UI::HiRes.bitmap(640, 72)
    @map_sp = Sprite.new; @map_sp.z = 55; @map_sp.x = CANVAS_X; @map_sp.y = CANVAS_Y; @map_sp.bitmap = RB::UI::HiRes.bitmap(CANVAS_W, CANVAS_H)
    @det_sp = Sprite.new; @det_sp.z = 55; @det_sp.x = DETAIL_X; @det_sp.y = DETAIL_Y; @det_sp.bitmap = RB::UI::HiRes.bitmap(DETAIL_W, DETAIL_H)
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
    [@head_sp, @map_sp, @det_sp, @foot_sp].each do |sp|
      next unless sp && !sp.disposed?
      sp.bitmap.dispose if sp.bitmap && !sp.bitmap.disposed?
      sp.dispose
    end
    @backdrop.dispose if @backdrop
  end

  def update
    if Input.trigger?(Input::B)
      $game_system.se_play($data_system.cancel_se)
      $scene = Scene_Menu.new(:map)
      return
    end

    if Input.trigger?(Input::R) || Input.trigger?(Input::L)
      $game_system.se_play($data_system.cursor_se)
      @zoom = (@zoom > 1.1) ? 1.0 : 1.5
      if @zoom > 1.1
        center_on_selected
      else
        @pan_x = 0.0; @pan_y = 0.0
      end
      redraw_all
      return
    end

    if Input.repeat?(Input::RIGHT) || Input.repeat?(Input::DOWN)
      move_selection(1)
      return
    elsif Input.repeat?(Input::LEFT) || Input.repeat?(Input::UP)
      move_selection(-1)
      return
    elsif Input.trigger?(Input::C)
      toggle_custom_marker
      return
    end

    update_mouse
  end

  private

  def selected_map_id
    @explored[@sel_idx] || @explored[0] || 1
  end

  def move_selection(delta)
    return if @explored.size <= 1
    $game_system.se_play($data_system.cursor_se)
    @sel_idx = (@sel_idx + delta) % @explored.size
    center_on_selected if @zoom > 1.1
    redraw_all
  end

  def center_on_selected
    m = RB::V04Data::PLAYABLE_MAPS[selected_map_id]
    return unless m
    sx = m[:x] * (CANVAS_W / 640.0)
    sy = m[:y] * (CANVAS_H / 480.0)
    @pan_x = (CANVAS_W / 2.0 - sx * @zoom).clamp(-(CANVAS_W * (@zoom - 1.0)), 24.0)
    @pan_y = (CANVAS_H / 2.0 - sy * @zoom).clamp(-(CANVAS_H * (@zoom - 1.0)), 24.0)
  end

  def map_to_canvas(mid)
    m = RB::V04Data::PLAYABLE_MAPS[mid]
    return [0, 0] unless m
    bx = m[:x] * (CANVAS_W / 640.0)
    by = m[:y] * (CANVAS_H / 480.0)
    [(bx * @zoom + @pan_x).round, (by * @zoom + @pan_y).round]
  end

  def toggle_custom_marker
    mid = selected_map_id
    if RB::ExtState.markers_for_map(mid).empty?
      m = RB::V04Data::PLAYABLE_MAPS[mid]
      RB::ExtState.add_marker(mid, "#{m ? m[:name] : '此地'} · 标记", icon: 'pin')
      $game_system.se_play($data_system.decision_se)
      RB.toast("已在【#{m ? m[:name] : mid}】落笔留记")
    else
      RB::ExtState.remove_markers_for_map(mid)
      $game_system.se_play($data_system.cancel_se)
      RB.toast('已拭去此地自定标记')
    end
    redraw_all
  end

  def update_mouse
    return unless RB.option('Mouse', true) && Input.rb_mouse_in?
    mx, my = Input.mouse_x - CANVAS_X, Input.mouse_y - CANVAS_Y
    return unless mx.between?(0, CANVAS_W) && my.between?(0, CANVAS_H)
    @explored.each_with_index do |mid, i|
      nx, ny = map_to_canvas(mid)
      next unless (mx - nx).abs <= 16 && (my - ny).abs <= 14
      if Input.rb_mouse[2] && @sel_idx != i
        $game_system.se_play($data_system.cursor_se)
        @sel_idx = i
        redraw_all
      end
      if RB.mouse_click?
        RB.consume_click
        @sel_idx = i
        toggle_custom_marker
      end
      break
    end
  end

  def draw_ink_line(bmp, x0, y0, x1, y1, color, dashed: false)
    dx = x1 - x0
    dy = y1 - y0
    steps = [dx.abs, dy.abs, 1].max
    (0..steps).each do |i|
      next if dashed && (i % 8) >= 4
      px = (x0 + dx * i.to_f / steps).round
      py = (y0 + dy * i.to_f / steps).round
      next unless px.between?(6, bmp.width - 7) && py.between?(6, bmp.height - 7)
      bmp.fill_rect(px, py, 2, 2, color)
    end
  end

  def redraw_all
    return unless @head_sp && !@head_sp.disposed?
    redraw_head
    redraw_map
    redraw_detail
    redraw_foot
  end

  def redraw_head
    b = @head_sp.bitmap
    b.clear
    t = RB::UI::Theme
    RB::UI::Type.draw(b, 24, 12, 220, 30, '江湖舆图 · 庞镇周遭', 0, size: 22, role: :inscription, color: t::PAPER_BRIGHT)
    RB::UI::Type.draw(b, 380, 16, 236, 22, "已探 #{@explored.size} / #{RB::V04Data::PLAYABLE_IDS.size} 境   缩放 #{@zoom > 1.1 ? '1.5×' : '全览'}", 2,
                      size: 13, role: :num, color: t::GOLD_MUTED)
    RB::UI::Type.draw(b, 24, 44, 520, 20, '仅呈已踏足之境与毗邻出口；未入之地隐于雨雾之中', 0, size: 12, role: :body, color: t::PAPER_MUTED)
    RB::UI::Draw.ink_divider(b, 22, 66, 594)
  end

  def redraw_map
    b = @map_sp.bitmap
    b.clear
    t = RB::UI::Theme
    w, h = b.width, b.height
    RB::UI::Draw.ink_wash(b, 0, 0, w, h, alpha: 214, accent: :top, torn: true)
    RB::UI::Assets.blit_fit(b, 8, 8, w - 16, h - 16, "textures/rice_paper_tile.png", 34)

    # 收集可见未知邻接点（仅显示为“？”雾点，绝不剧透地名）
    fog_neighbors = []
    @explored.each do |mid|
      m = RB::V04Data::PLAYABLE_MAPS[mid]
      next unless m
      m[:neighbors].each do |nid|
        fog_neighbors << nid unless @explored.include?(nid) || fog_neighbors.include?(nid)
      end
    end

    # 1. 绘制连线（已探↔已探用冷青实线，已探↔未探用淡雾虚线）
    drawn_edges = {}
    @explored.each do |mid|
      m = RB::V04Data::PLAYABLE_MAPS[mid]
      next unless m
      x0, y0 = map_to_canvas(mid)
      m[:neighbors].each do |nid|
        edge = [mid, nid].sort
        next if drawn_edges[edge]
        drawn_edges[edge] = true
        x1, y1 = map_to_canvas(nid)
        if @explored.include?(nid)
          draw_ink_line(b, x0, y0, x1, y1, RB::UI::Theme.with_alpha(t::ASH_MIST, 140), dashed: false)
        else
          draw_ink_line(b, x0, y0, x1, y1, RB::UI::Theme.with_alpha(t::PAPER_DIM, 95), dashed: true)
        end
      end
    end

    # 2. 绘制未探雾点（仅“？”）
    fog_neighbors.each do |nid|
      nx, ny = map_to_canvas(nid)
      next unless nx.between?(14, w - 14) && ny.between?(14, h - 14)
      draw_ink_dot(b, nx, ny, 3, RB::UI::Theme.with_alpha(t::PAPER_DIM, 130))
      RB::UI::Type.draw(b, nx - 10, ny - 18, 20, 14, '？', 1, size: 11, role: :num, color: t::PAPER_DIM)
    end

    # 3. 绘制已探索节点（水墨圆印 + 自动避让连线的地名排布）
    sel_mid = selected_map_id
    @explored.each do |mid|
      m = RB::V04Data::PLAYABLE_MAPS[mid]
      next unless m
      nx, ny = map_to_canvas(mid)
      next unless nx.between?(14, w - 14) && ny.between?(14, h - 14)
      is_cur = (mid == @current_map_id)
      is_sel = (mid == sel_mid)
      has_pin = !RB::ExtState.markers_for_map(mid).empty?

      if is_sel
        draw_ink_dot(b, nx, ny, 10, RB::UI::Theme.with_alpha(t::VERMILION_CORE, 70))
        RB::UI::Draw.seal(b, nx - 6, ny - 6, 12, 235)
      elsif is_cur
        draw_ink_dot(b, nx, ny, 6, t::GOLD_TEXT, t::INK_DEEP)
      else
        draw_ink_dot(b, nx, ny, 4, t::PAPER_WHITE, t::INK_BASE)
      end

      if has_pin
        draw_ink_dot(b, nx + 8, ny - 8, 2, t::GOLD_TEXT)
      end

      # 检查下方是否有出边，若有则将地名避让至右侧或左侧，并垫轻墨雾防穿字
      has_down_edge = m[:neighbors].any? do |nid|
        x1, y1 = map_to_canvas(nid)
        (y1 - ny) > 10 && (x1 - nx).abs < 36
      end
      sz = is_sel ? 13 : 11
      tw = [RB::UI::Type.measure(b, m[:name], size: sz, role: is_sel ? :heading : :body).width + 8, 76].min
      if has_down_edge
        if nx + 10 + tw < w - 8
          lx = nx + 10; ly = ny - 9; al = 0
        else
          lx = [nx - 10 - tw, 6].max; ly = ny - 9; al = 2
        end
      else
        lx = (nx - tw / 2).clamp(6, w - tw - 6); ly = ny + 9; al = 1
      end
      RB::UI::Assets.blit_fit(b, lx - 4, ly - 1, tw + 8, 18, "brushes/focus_ink_sweep.png", 175)
      lbl_col = is_sel ? t::PAPER_BRIGHT : (is_cur ? t::GOLD_TEXT : t::PAPER_MUTED)
      RB::UI::Type.draw(b, lx, ly, tw, 18, m[:name], al, size: sz,
                        role: is_sel ? :heading : :body, color: lbl_col)
    end
  end

  def draw_ink_dot(bmp, cx, cy, r, fill_col, core_col = nil)
    r2 = r * r
    c2 = (r * 0.45) * (r * 0.45)
    (-r..r).each do |dy|
      py = cy + dy
      next unless py.between?(2, bmp.height - 3)
      span = Math.sqrt([r2 - dy * dy, 0].max).floor
      lx = (cx - span).clamp(2, bmp.width - 3)
      rx = (cx + span).clamp(2, bmp.width - 3)
      bmp.fill_rect(lx, py, rx - lx + 1, 1, fill_col) if rx >= lx
      if core_col && dy * dy <= c2
        cspan = Math.sqrt([c2 - dy * dy, 0].max).floor
        clx = (cx - cspan).clamp(2, bmp.width - 3)
        crx = (cx + cspan).clamp(2, bmp.width - 3)
        bmp.fill_rect(clx, py, crx - clx + 1, 1, core_col) if crx >= clx
      end
    end
  end

  def redraw_detail
    b = @det_sp.bitmap
    b.clear
    t = RB::UI::Theme
    w, h = b.width, b.height
    RB::UI::Assets.blit_fit(b, 0, 0, w, h, "textures/ink_vignette_side.png", 115)

    mid = selected_map_id
    m = RB::V04Data::PLAYABLE_MAPS[mid]
    return unless m

    RB::UI::Type.draw(b, 12, 12, w - 24, 28, m[:name], 0, size: 20, role: :inscription, color: t::PAPER_BRIGHT)
    RB::UI::Type.draw(b, 12, 42, w - 24, 18, m[:region], 0, size: 12, role: :body, color: t::GOLD_MUTED)
    if mid == @current_map_id
      RB::UI::Draw.badge(b, 12, 64, '当前所在', active: true, color: t::GOLD_TEXT)
    end

    RB::UI::Draw.ink_divider(b, 12, 92, w - 24)
    RB::UI::Type.draw(b, 12, 102, w - 24, 20, '已发现通途', 0, size: 13, role: :heading, color: t::GOLD_TEXT)

    cy = 126
    m[:neighbors].first(6).each do |nid|
      if @explored.include?(nid)
        nm = RB::V04Data::PLAYABLE_MAPS[nid]
        RB::UI::Type.draw(b, 14, cy, w - 28, 20, "· #{nm ? nm[:name] : nid}", 0, size: 12, role: :body, color: t::PAPER_WHITE)
      else
        RB::UI::Type.draw(b, 14, cy, w - 28, 20, '· 雾中未知去路', 0, size: 12, role: :body, color: t::PAPER_DIM)
      end
      cy += 22
    end

    RB::UI::Draw.ink_divider(b, 12, 266, w - 24)
    if mid == @current_map_id && $game_player
      RB::UI::Type.draw(b, 12, 276, w - 24, 18, "足迹坐标 (#{$game_player.x}, #{$game_player.y})", 0,
                        size: 12, role: :num, color: t::PAPER_MUTED)
    end
    mks = RB::ExtState.markers_for_map(mid)
    mk_txt = mks.empty? ? '未置自定标记' : "已置标记：#{mks.first['label']}"
    RB::UI::Type.draw(b, 12, 300, w - 24, 40, mk_txt, 0, size: 12, role: :body,
                      color: mks.empty? ? t::PAPER_DIM : t::GOLD_TEXT, wrap: true)
  end

  def redraw_foot
    b = @foot_sp.bitmap
    b.clear
    x = 24
    x += RB::UI::Draw.key_hint(b, x, 10, '↑↓←→', '择境') + 12
    x += RB::UI::Draw.key_hint(b, x, 10, 'Q/W', '缩放') + 12
    x += RB::UI::Draw.key_hint(b, x, 10, '空格/C', '落笔标记') + 12
    RB::UI::Draw.key_hint(b, x, 10, 'Esc', '合图')
  end
end

if defined?(RB::UI::MenuRegistry)
  RB::UI::MenuRegistry.register(key: :map, label: '舆图', hint: '展阅已探庞镇地界、通途与自定标记', order: 42) do
    $scene = Scene_WorldMap.new
  end
end
