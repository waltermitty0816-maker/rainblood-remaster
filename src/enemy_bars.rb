# frozen_string_literal: true
# 《雨血：死镇 Remastered》v0.4.3 唯一权威敌人血条与引导线组件
# 基于 RB::UI::BattleSpatial 稳定四帧联合头顶锚点，严格按 Game_Enemy 实例绑定；
# 100% 保留 tests/bars_check.rb 所需的 @bars 结构与 debug_bars 契约。

unless defined?(RB); module RB; end; end

class RB::EnemyBars
  W_FOCUS = 126
  H_FOCUS = 32
  W_IDLE  = 70
  H_IDLE  = 8
  MIN_X = 6
  MAX_X = 634
  MIN_Y = 14
  MAX_Y = 356

  def initialize
    @bars = {}
    @leader_sp = nil
    @disposed = false
    @last_sig = nil
    @cached_pos = {}
  end

  def update(spriteset)
    return if @disposed
    unless defined?(RB::UI::BattleSpatial)
      return @bars.each_value { |e| e[0].visible = false if e[0] && !e[0].disposed? }
    end

    views = RB::UI::BattleSpatial.views(spriteset)
    if views.empty?
      @bars.each_value { |e| e[0].visible = false if e[0] && !e[0].disposed? }
      @leader_sp.visible = false if @leader_sp && !@leader_sp.disposed?
      RB::UI::BattleSpatial.clear_bar_rects
      return
    end

    # P0-1：当战斗技能或道具选单展开时，立即隐藏全部敌方血条及引线层，杜绝虚线穿透面板
    if $scene.is_a?(Scene_Battle)
      sw = $scene.instance_variable_get(:@skill_window)
      iw = $scene.instance_variable_get(:@item_window)
      if (sw && !sw.disposed? && sw.visible) || (iw && !iw.disposed? && iw.visible)
        @bars.each_value { |e| e[0].visible = false if e[0] && !e[0].disposed? }
        @leader_sp.visible = false if @leader_sp && !@leader_sp.disposed?
        RB::UI::BattleSpatial.clear_bar_rects
        return
      end
    end

    focused = ($scene.is_a?(Scene_Battle) && $scene.respond_to?(:rb_focused_enemy)) ? $scene.rb_focused_enemy : nil
    # 若战斗顶部有对白窗显示，抬高避让界线；同时收集可见 help_window 与右上 F6/F7 状态区作为硬避障矩形
    min_y = MIN_Y
    obstacles = [[396, 8, 236, 56]]
    if $scene.is_a?(Scene_Battle)
      mw = $scene.instance_variable_get(:@message_window)
      if mw && !mw.disposed? && mw.visible && mw.y < 140
        min_y = [mw.y + mw.height + 6, MIN_Y].max.clamp(MIN_Y, 200)
      end
      hw = $scene.instance_variable_get(:@help_window)
      if hw && !hw.disposed? && hw.visible
        hsp = hw.instance_variable_get(:@rb_battle_sp)
        if !hsp || (!hsp.disposed? && hsp.visible)
          obstacles << [hw.x, hw.y, hw.width, hw.height]
          min_y = [hw.y + hw.height + 6, min_y].max.clamp(MIN_Y, 200) if hw.y < 84 && hw.width >= 200
        end
      end
    end

    # 只在稳定包围盒 / 聚焦目标 / 顶界 / 避障矩形变化时重新解算布局，避免帧间抖动
    sig = [min_y, obstacles, focused ? focused.object_id : nil,
           views.map { |v| [v.enemy.object_id, v.head_anchor, v.stable_rect] }]
    if @last_sig != sig
      @last_sig = sig
      @cached_pos = solve_positions(views, focused, min_y, obstacles)
    end

    ensure_leader_sprite
    lb = @leader_sp.bitmap
    lb.clear
    RB::UI::BattleSpatial.clear_bar_rects
    seen = {}
    any_leader = false

    views.each do |v|
      b = v.enemy
      seen[b] = true
      is_f = !!(focused && b.equal?(focused))
      bw = is_f ? W_FOCUS : W_IDLE
      bh = is_f ? H_FOCUS : H_IDLE
      hp = b.hp.to_i
      maxhp = b.maxhp.to_i
      op = v.sprite.opacity

      e = @bars[b]
      if !e || e[0].disposed? || !e[0].bitmap || e[0].bitmap.disposed?
        e[0].dispose if e && e[0] && !e[0].disposed?
        e = @bars[b] = [make_bar_sprite(bw, bh), nil, nil, hp.to_f, nil, nil, nil]
      end

      sp = e[0]
      if sp.bitmap.width != bw || sp.bitmap.height != bh
        sp.bitmap.dispose if sp.bitmap && !sp.bitmap.disposed?
        sp.bitmap = make_bitmap(bw, bh)
        e[1] = nil
      end

      trail = e[3] || hp.to_f
      trail = if hp >= trail
                hp.to_f
              elsif defined?(RB::UI::Anim)
                RB::UI::Anim.approach(trail, hp.to_f, 0.16, 0.5)
              else
                hp.to_f
              end
      t_key = trail.round
      st_sig = b.respond_to?(:states) ? b.states.dup : []

      if e[1] != hp || e[2] != maxhp || e[4] != t_key || e[5] != is_f || e[6] != st_sig
        e[1] = hp; e[2] = maxhp; e[3] = trail; e[4] = t_key; e[5] = is_f; e[6] = st_sig
        redraw(sp.bitmap, b, hp, maxhp, trail, is_f, bw, bh)
      else
        e[3] = trail
      end

      pos = @cached_pos[b] || [(v.head_anchor[0] - bw / 2).clamp(MIN_X, MAX_X - bw), (v.head_anchor[1] - bh - 6).clamp(min_y, MAX_Y - bh)]
      bx, by = pos[0].to_i, pos[1].to_i
      sp.x = bx
      sp.y = by
      sp.z = is_f ? 2650 : 2500
      # 选中目标血条保持绝对清晰 (255)，杜绝半透明敌影导致数值不可读
      sp.opacity = is_f ? 255 : [op, 190].min
      sp.visible = true

      RB::UI::BattleSpatial.register_bar_rect(b, [bx, by, bw, bh])

      # 当血条偏离真实头顶 OR 覆盖到其他敌人躯干时，绘制高对比带暗墨描边引导线建立唯一归属
      hx, hy = v.head_anchor
      ax = hx.clamp(MIN_X + 2, MAX_X - 2)
      ay = hy.clamp(16, 440)
      # 若血条落在自身头肩附近内部或两侧，取血条外缘最近锚点，避免斜穿整条血槽
      bar_cx = if ax < bx
                 bx
               elsif ax > bx + bw
                 bx + bw
               else
                 bx + bw / 2
               end
      bar_cy = if ay < by
                 by
               elsif ay > by + bh
                 by + bh
               else
                 by + bh / 2
               end
      dist = Math.hypot(bar_cx - ax, bar_cy - ay)
      overlaps_other = views.any? { |ov| !ov.enemy.equal?(b) && overlap_area(bx, by, bw, bh, ov.stable_rect[0], ov.stable_rect[1], ov.stable_rect[2], ov.stable_rect[3]) > 180 }
      if (dist > 16 || overlaps_other) && hy >= -40 && hy <= 460
        any_leader = true
        lcol = is_f ? Color.new(242, 206, 134, 235) : Color.new(218, 222, 220, 205)
        draw_line(lb, bar_cx, bar_cy, ax, ay, lcol)
        draw_anchor(lb, ax, ay, lcol, is_f ? 4 : 3)
        draw_anchor(lb, bar_cx, bar_cy, lcol, 3) if is_f
      end
    end

    @leader_sp.visible = any_leader
    @bars.each do |b, e|
      next if seen[b]
      e[0].visible = false if e[0] && !e[0].disposed?
    end
  end

  def dispose
    return if @disposed
    @bars.each_value do |e|
      sp = e[0]
      next unless sp && !sp.disposed?
      sp.bitmap.dispose if sp.bitmap && !sp.bitmap.disposed?
      sp.dispose
    end
    @bars.clear
    if @leader_sp && !@leader_sp.disposed?
      @leader_sp.bitmap.dispose if @leader_sp.bitmap && !@leader_sp.bitmap.disposed?
      @leader_sp.dispose
    end
    @leader_sp = nil
    @disposed = true
    RB::UI::BattleSpatial.clear_bar_rects if defined?(RB::UI::BattleSpatial)
    RB.maybe_gc if defined?(RB) && RB.respond_to?(:maybe_gc)
  end

  private

  def make_bitmap(w, h)
    defined?(RB::UI::HiRes) ? RB::UI::HiRes.bitmap(w, h) : Bitmap.new(w, h)
  end

  def make_bar_sprite(w, h)
    sp = Sprite.new
    sp.z = 2500
    sp.visible = false
    sp.bitmap = make_bitmap(w, h)
    sp
  end

  def ensure_leader_sprite
    if @leader_sp.nil? || @leader_sp.disposed?
      @leader_sp = Sprite.new
      @leader_sp.z = 2480
      @leader_sp.bitmap = Bitmap.new(640, 480)
      @leader_sp.visible = false
    end
  end

  def draw_line(bmp, x0, y0, x1, y1, col)
    steps = [(x1 - x0).abs, (y1 - y0).abs].max.to_i
    return if steps <= 0
    outline = Color.new(12, 10, 12, 215)
    # 固定步长点划线（每 4px 绘制 2px，间隔 2px），暗墨包边保证亮砖/暗墙均清晰可辨
    (0..steps).each do |i|
      next unless (i % 5) < 3
      t = i.to_f / steps
      px = (x0 + (x1 - x0) * t).round
      py = (y0 + (y1 - y0) * t).round
      next unless px.between?(1, 638) && py.between?(1, 478)
      bmp.fill_rect(px - 1, py, 3, 1, outline)
      bmp.fill_rect(px, py - 1, 1, 3, outline)
    end
    (0..steps).each do |i|
      next unless (i % 5) < 3
      t = i.to_f / steps
      px = (x0 + (x1 - x0) * t).round
      py = (y0 + (y1 - y0) * t).round
      bmp.fill_rect(px, py, 2, 1, col) if px.between?(0, 638) && py.between?(0, 479)
    end
  end

  def draw_anchor(bmp, cx, cy, col, size)
    outline = Color.new(12, 10, 12, 225)
    r = size / 2
    ox = (cx - r).clamp(1, 638 - size)
    oy = (cy - r).clamp(1, 478 - size)
    bmp.fill_rect(ox - 1, oy - 1, size + 2, size + 2, outline)
    bmp.fill_rect(ox, oy, size, size, col)
  end

  def overlap_area(ax, ay, aw, ah, bx, by, bw, bh)
    ix = [ax + aw, bx + bw].min - [ax, bx].max
    iy = [ay + ah, by + bh].min - [ay, by].max
    (ix > 0 && iy > 0) ? (ix * iy) : 0
  end

  # 基于真实头顶稳定锚点、水平漂移上限与障碍避让解算血条位置
  def solve_positions(views, focused, min_y, obstacles = [])
    # 聚焦敌人优先占最优头顶位置，其余敌人按从上到下/从左到右错层
    ordered = views.sort_by do |v|
      is_f = (focused && v.enemy.equal?(focused)) ? 0 : 1
      [is_f, v.head_anchor[1], v.head_anchor[0], v.troop_index]
    end
    placed = []
    out = {}
    body_boxes = views.map { |v| [v.enemy, v.stable_rect] }
    # P1-5：保护全部敌人脚底选中弧环区域，杜绝血条沉底压盖脚环
    foot_zones = views.map { |v| [v.foot_anchor[0] - 48, v.foot_anchor[1] - 18, 96, 30] }

    ordered.each do |v|
      is_f = !!(focused && v.enemy.equal?(focused))
      bw = is_f ? W_FOCUS : W_IDLE
      bh = is_f ? H_FOCUS : H_IDLE
      hx, hy = v.head_anchor
      fx, fy = v.foot_anchor
      cramped_top = (hy - bh - (is_f ? 24 : 8) < min_y) || (hy < min_y + 38)
      own_face = [hx - 48, [hy - 10, 0].max, 96, 74]

      ix = (hx - bw / 2).clamp(MIN_X, MAX_X - bw)
      # 为聚焦目标的头顶朱砂剑锋留出 22px 净空槽位，杜绝血条与剑锋重叠
      iy = (hy - bh - (is_f ? 24 : 8)).clamp(min_y, MAX_Y - bh)

      # 生成贴身候选坐标（优先头顶净空与 ±24/±48/±72 近距错层）
      cands = []
      if cramped_top
        # P1-3：大型/触顶 Boss（如雷当）优先放置于头肩外侧空石墙，彻底露出面部与双眼
        [v.stable_rect[0] + v.stable_rect[2] + 8, v.stable_rect[0] - bw - 8, hx + 54, hx - bw - 54].each do |sx|
          [min_y + 4, min_y + 24, min_y + 44, min_y + 68].each do |sy|
            cands << [sx.clamp(MIN_X, MAX_X - bw), sy.clamp(min_y, MAX_Y - bh)]
          end
        end
      end
      [0, -24, 24, -48, 48, -72, 72, -108, 108].each do |dx|
        [0, -16, -32, -48, 16, 32].each do |dy|
          cands << [(ix + dx).clamp(MIN_X, MAX_X - bw), (iy + dy).clamp(min_y, MAX_Y - bh)]
        end
      end
      # 顶部安全天际带兜底（确保密集 4 敌均稳坐上方石墙，绝不沉底压脚环）
      [0, 14, 28, 42].each do |sy|
        (MIN_X..(MAX_X - bw)).step(22) do |sx|
          cands << [sx, (min_y + sy).clamp(min_y, MAX_Y - bh)]
        end
      end
      cands << [(fx - bw / 2).clamp(MIN_X, MAX_X - bw), (fy + 4).clamp(min_y, MAX_Y - bh)]
      cands.uniq!

      horiz_limit = cramped_top ? 145 : 95
      best_xy = nil
      best_cost = Float::INFINITY
      cands.each do |cx, cy|
        # 严格禁止与已放置血条互叠
        next if placed.any? { |px, py, pw, ph| overlap_area(cx - 2, cy - 2, bw + 4, bh + 4, px, py, pw, ph) > 0 }
        dx_abs = ((cx + bw / 2) - hx).abs
        # 限制水平漂移：正常敌人 95px 内平滑，触顶大 Boss 允许头肩旁侧 145px 避让脸部
        horiz_pen = if dx_abs <= horiz_limit
                      dx_abs * 1.15
                    else
                      horiz_limit * 1.15 + ((dx_abs - horiz_limit) ** 2) * 0.15 + 180.0
                    end
        cost = horiz_pen + (cy - iy).abs * 1.05
        # P1-5：重罚掉到头顶下方（避免拉出 200px 穿身竖线）及覆盖任何敌人脚底圆环
        cost += 2200.0 + (cy - hy) * 6.0 if !cramped_top && cy > hy
        foot_zones.each do |fz|
          fov = overlap_area(cx, cy, bw, bh, fz[0], fz[1], fz[2], fz[3])
          cost += 3500.0 + fov * 2.0 if fov > 0
        end
        # P1-3：严禁压遮自身面部与双眼
        face_ov = overlap_area(cx, cy, bw, bh, own_face[0], own_face[1], own_face[2], own_face[3])
        cost += 3200.0 + face_ov * 2.5 if face_ov > 0
        # 强避让顶部可见 Help 窗与右上 F6/F7 状态区
        obstacles.each do |ox, oy, ow, oh|
          ov = overlap_area(cx, cy, bw, bh, ox, oy, ow, oh)
          cost += 5000.0 + ov * 4.0 if ov > 0
        end
        # 避免压在他人身体上（尤其禁止压在另一敌人面部/头部！）
        body_boxes.each do |be, br|
          next unless br
          ov = overlap_area(cx, cy, bw, bh, br[0], br[1], br[2], br[3])
          if be.equal?(v.enemy)
            cost += ov * (cramped_top ? 0.08 : 0.14)
          else
            # 额外惩罚覆盖他人上半身/头部区域
            head_ov = overlap_area(cx, cy, bw, bh, br[0], br[1], br[2], [br[3] * 0.45, 52].max)
            cost += ov * 0.55 + head_ov * 1.4
          end
        end
        if cost < best_cost
          best_cost = cost
          best_xy = [cx, cy]
        end
      end
      best_xy ||= [ix, iy]

      placed << [best_xy[0], best_xy[1], bw, bh]
      out[v.enemy] = best_xy
    end
    out
  end

  def redraw(bmp, battler, hp, maxhp, trail, focused, bw, bh)
    bmp.clear
    ratio = maxhp > 0 ? (hp.to_f / maxhp).clamp(0.0, 1.0) : 0.0
    t_ratio = maxhp > 0 ? (trail.to_f / maxhp).clamp(0.0, 1.0) : ratio

    if defined?(RB::UI::Theme) && defined?(RB::UI::Type) && defined?(RB::UI::Draw)
      t = RB::UI::Theme
      if focused
        # 选中锁定目标：高对比实墨底 + 鲜明敌名/数值 + 高亮血槽（明暗+金标双编码）
        bmp.fill_rect(0, 0, bw, bh - 8, t.with_alpha(t::INK_DEEP, 240))
        bmp.fill_rect(0, 0, bw, 1, t.with_alpha(t::GOLD_MUTED, 190))
        num = maxhp >= 100_000 ? "#{[hp * 100 / maxhp, 1].max}%" : "#{hp}/#{maxhp}"
        ename = battler.name.to_s
        RB::UI::Type.draw(bmp, 6, 0, bw - 12, 15, ename, 0, size: 12, role: :heading,
                          color: Color.new(248, 224, 158, 255), shadow: true)
        RB::UI::Type.draw(bmp, 6, 12, bw - 12, 12, num, 2, size: 11, role: :number, color: t::PAPER_BRIGHT, shadow: true)
        # 关键异常状态微签（若有）
        if battler.respond_to?(:states) && $data_states
          st = battler.states.map { |sid| $data_states[sid]&.name }.compact.first
          if st && !st.empty?
            RB::UI::Type.draw(bmp, 6, 12, 48, 12, st[0, 3], 0, size: 10, role: :caption, color: t::CRISIS_AMBER)
          end
        end
        bx = 4; by = bh - 7; iw = bw - 8
        bmp.fill_rect(bx, by, iw, 6, t::INK_DEEP)
        if t_ratio > ratio
          tw = ((iw - 2) * t_ratio).round
          bmp.fill_rect(bx + 1, by + 1, tw, 4, t::HP_TRAIL) if tw > 0
        end
        fw = ratio > 0 ? ((iw - 2) * ratio).round.clamp(1, iw - 2) : 0
        fw = iw - 3 if ratio < 1.0 && fw == iw - 2 && iw > 3
        bmp.fill_rect(bx + 1, by + 1, fw, 4, t::VERMILION_CORE) if fw > 0
        bmp.fill_rect(bx + 1, by + 1, fw, 1, t::VERMILION_BRIGHT) if fw > 0
        # 两侧极细枯金锚标
        bmp.fill_rect(0, by + 1, 2, 4, t::GOLD_TEXT)
        bmp.fill_rect(bw - 2, by + 1, 2, 4, t::GOLD_TEXT)
      else
        # 未选中敌人：克制极细血条，低视觉干扰
        bx = 2; by = 1; iw = bw - 4
        bmp.fill_rect(bx, by, iw, 6, t.with_alpha(t::INK_DEEP, 210))
        if t_ratio > ratio
          tw = ((iw - 2) * t_ratio).round
          bmp.fill_rect(bx + 1, by + 1, tw, 4, t::HP_TRAIL) if tw > 0
        end
        fw = ratio > 0 ? ((iw - 2) * ratio).round.clamp(1, iw - 2) : 0
        fw = iw - 3 if ratio < 1.0 && fw == iw - 2 && iw > 3
        bmp.fill_rect(bx + 1, by + 1, fw, 4, t::VERMILION_DARK) if fw > 0
        bmp.fill_rect(bx + 1, by + 1, fw, 1, t::VERMILION_CORE) if fw > 0
      end
    else
      # 无 UI 主题回退
      bmp.fill_rect(0, 0, bw, bh, Color.new(16, 12, 12, 220))
      fw = ((bw - 4) * ratio).round.clamp(0, bw - 4)
      bmp.fill_rect(2, 2, fw, bh - 4, Color.new(184, 38, 32, 252)) if fw > 0
    end
  end
end
