# frozen_string_literal: true
# 《雨血：死镇 Remastered》v0.4.2 唯一权威敌人血条与引导线组件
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
  MIN_Y = 44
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

    focused = ($scene.is_a?(Scene_Battle) && $scene.respond_to?(:rb_focused_enemy)) ? $scene.rb_focused_enemy : nil
    # 若战斗顶部有对白窗显示，抬高避让界线
    min_y = MIN_Y
    if $scene.is_a?(Scene_Battle)
      mw = $scene.instance_variable_get(:@message_window)
      if mw && !mw.disposed? && mw.visible && mw.y < 140
        min_y = [mw.y + mw.height + 6, MIN_Y].max.clamp(MIN_Y, 200)
      end
    end

    # 只在稳定包围盒 / 聚焦目标 / 顶界变化时重新解算布局，避免帧间抖动
    sig = [min_y, focused ? focused.object_id : nil,
           views.map { |v| [v.enemy.object_id, v.head_anchor, v.stable_rect] }]
    if @last_sig != sig
      @last_sig = sig
      @cached_pos = solve_positions(views, focused, min_y)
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

      # 当血条偏离真实头顶 OR 覆盖到其他敌人躯干时，绘制清晰细引导线建立唯一归属
      hx, hy = v.head_anchor
      bar_cx = bx + bw / 2
      bar_cy = by + bh
      dist = Math.hypot(bar_cx - hx, bar_cy - hy)
      overlaps_other = views.any? { |ov| !ov.enemy.equal?(b) && overlap_area(bx, by, bw, bh, ov.stable_rect[0], ov.stable_rect[1], ov.stable_rect[2], ov.stable_rect[3]) > 180 }
      if (dist > 20 || overlaps_other) && hy >= 0 && hy <= 460
        any_leader = true
        lcol = is_f ? Color.new(236, 204, 128, 225) : Color.new(165, 170, 168, 120)
        draw_line(lb, bar_cx, bar_cy, hx, hy.clamp(min_y, 440), lcol)
        lb.fill_rect(hx - 2, hy.clamp(min_y, 440) - 2, 5, 5, lcol) if is_f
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
    step_inc = [steps / 28, 1].max
    (0..steps).step(step_inc) do |i|
      t = i.to_f / steps
      px = (x0 + (x1 - x0) * t).round
      py = (y0 + (y1 - y0) * t).round
      bmp.fill_rect(px, py, 1, 1, col) if px.between?(0, 639) && py.between?(0, 479)
    end
  end

  def overlap_area(ax, ay, aw, ah, bx, by, bw, bh)
    ix = [ax + aw, bx + bw].min - [ax, bx].max
    iy = [ay + ah, by + bh].min - [ay, by].max
    (ix > 0 && iy > 0) ? (ix * iy) : 0
  end

  # 基于真实头顶稳定锚点与躯干避让解算血条位置
  def solve_positions(views, focused, min_y)
    # 聚焦敌人优先占最优头顶位置，其余敌人按从上到下/从左到右错层
    ordered = views.sort_by do |v|
      is_f = (focused && v.enemy.equal?(focused)) ? 0 : 1
      [is_f, v.head_anchor[1], v.head_anchor[0], v.troop_index]
    end
    placed = []
    out = {}
    body_boxes = views.map { |v| [v.enemy, v.stable_rect] }

    ordered.each do |v|
      is_f = !!(focused && v.enemy.equal?(focused))
      bw = is_f ? W_FOCUS : W_IDLE
      bh = is_f ? H_FOCUS : H_IDLE
      hx, hy = v.head_anchor
      fx, fy = v.foot_anchor

      ix = (hx - bw / 2).clamp(MIN_X, MAX_X - bw)
      # 为聚焦目标的头顶朱砂剑锋留出 22px 净空槽位，杜绝血条与剑锋重叠
      iy = (hy - bh - (is_f ? 24 : 8)).clamp(min_y, MAX_Y - bh)

      # 生成丰富候选坐标（头顶上方净空 -> 错层上方 -> 左右宽域 -> 顶部天际带 -> 脚底兜底）
      cands = []
      [0, -34, 34, -70, 70, -110, 110, 150].each do |dx|
        [0, -16, -32, -48, -64, 16, 32].each do |dy|
          cands << [(ix + dx).clamp(MIN_X, MAX_X - bw), (iy + dy).clamp(min_y, MAX_Y - bh)]
        end
      end
      # 顶部安全天际带兜底（确保密集 4 敌绝不互叠）
      [0, 14, 28, 44].each do |sy|
        (MIN_X..(MAX_X - bw)).step(24) do |sx|
          cands << [sx, (min_y + sy).clamp(min_y, MAX_Y - bh)]
        end
      end
      # 对过高 Boss（头顶出屏幕），也提供侧方贴头顶候选
      if hy < min_y + 10
        [v.stable_rect[0] + v.stable_rect[2] + 8, v.stable_rect[0] - bw - 8].each do |sx|
          [min_y + 4, min_y + 38, min_y + 72].each do |sy|
            cands << [sx.clamp(MIN_X, MAX_X - bw), sy.clamp(min_y, MAX_Y - bh)]
          end
        end
      end
      cands << [(fx - bw / 2).clamp(MIN_X, MAX_X - bw), (fy + 4).clamp(min_y, MAX_Y - bh)]
      cands.uniq!

      best_xy = nil
      best_cost = Float::INFINITY
      cands.each do |cx, cy|
        # 严格禁止与已放置血条互叠
        next if placed.any? { |px, py, pw, ph| overlap_area(cx - 2, cy - 2, bw + 4, bh + 4, px, py, pw, ph) > 0 }
        cost = (cx - ix).abs * 1.25 + (cy - iy).abs * 1.05
        # 避免压在他人身体上（尤其禁止压在另一敌人面部/头部！）
        body_boxes.each do |be, br|
          next unless br
          ov = overlap_area(cx, cy, bw, bh, br[0], br[1], br[2], br[3])
          if be.equal?(v.enemy)
            cost += ov * 0.12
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
        RB::UI::Type.draw(bmp, 6, 1, bw - 12, 13, ename, 0, size: 11, role: :heading, color: t::GOLD_TEXT, shadow: true)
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
