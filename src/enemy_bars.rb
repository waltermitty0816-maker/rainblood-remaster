unless defined?(RB); module RB; end; end
class RB::EnemyBars
  W = 80; H = 24; MIN_X = 4; MAX_X = 636 - W; MIN_Y = 42; MAX_Y = 358 - H
  CMD_X = 92; CMD_Y = 168; SX = W + 4; SY = H + 3
  DXS = [0, -22, 22, -44, 44, -72, 72].freeze
  OUT = [[-1, 0], [1, 0], [0, -1], [0, 1], [1, 1]].freeze
  C_OUT = Color.new(16, 12, 12, 225);  C_TXT = Color.new(244, 236, 220, 255); C_SHD = Color.new(10, 8, 8, 125)
  C_FRM = Color.new(28, 20, 20, 240);  C_BG  = Color.new(30, 24, 24, 195);    C_GRV = Color.new(16, 12, 12, 210)
  C_HI  = Color.new(222, 86, 68, 250); C_MID = Color.new(184, 38, 32, 252);   C_LO  = Color.new(124, 22, 22, 252)
  C_DM  = Color.new(154, 30, 28, 252); C_DL  = Color.new(102, 18, 20, 252);   C_TIP = Color.new(246, 204, 180, 240)
  def initialize; @bars = {}; @disposed = false; end
  def update(spriteset)
    return if @disposed
    sprites = spriteset && spriteset.instance_variable_get(:@enemy_sprites)
    return @bars.each_value { |e| e[0].visible = false if e[0] && !e[0].disposed? } unless sprites.is_a?(Array)
    active = []
    sprites.each_with_index do |sp, idx|
      next unless sp && !sp.disposed? && sp.visible && sp.opacity > 0 && sp.bitmap && !sp.bitmap.disposed?
      b = sp.battler; next unless b && b.exist? && !b.hidden && b.hp > 0 && b.maxhp > 0
      sr = sp.src_rect; fw = sr.width.to_i; fh = sr.height.to_i; next if fw <= 0 || fh <= 0
      left = (sp.x - sp.ox).to_i; top = (sp.y - sp.oy).to_i; bottom = [sp.y.to_i, top + fh].max
      next if left + fw <= 0 || left >= 640 || bottom <= 0 || top >= 480
      active << [b, b.hp.to_i, b.maxhp.to_i, sp.opacity, left + fw / 2, top, bottom, left, left + fw, idx]
    end
    active.sort_by! { |e| [-e[5], e[9]] }
    layout = active.map { |e| [e[0], e[4], e[5], e[6], e[7], e[8]] }
    refresh = @layout != layout
    @layout = layout
    boxes = active.map { |e| [e[7], e[5], e[8], e[6]] }
    placed = []; seen = {}
    active.each do |b, hp, maxhp, op, cx, top, bottom, *|
      seen[b] = true
      if refresh
        bx, by = place(cx, top, bottom, placed, boxes)
        placed << [bx, by]
      end
      e = @bars[b]
      if !e || e[0].disposed? || !e[0].bitmap || e[0].bitmap.disposed?
        e[0].dispose if e && e[0] && !e[0].disposed?
        e = @bars[b] = make_bar
      end
      redraw(e[0].bitmap, e[1] = hp, e[2] = maxhp) if e[1] != hp || e[2] != maxhp
      sp = e[0]; sp.x = bx if refresh; sp.y = by if refresh; sp.opacity = op; sp.visible = true
    end
    @bars.each { |b, e| e[0].visible = false if !seen[b] && e[0] && !e[0].disposed? }
  end
  def dispose
    return if @disposed
    @bars.each_value do |e|
      sp = e[0]; next unless sp && !sp.disposed?
      sp.bitmap.dispose if sp.bitmap && !sp.bitmap.disposed?; sp.dispose
    end
    @bars.clear; @disposed = true
  end
  private
  def make_bar
    sp = Sprite.new; sp.z = 2500; sp.visible = false; bmp = Bitmap.new(W, H)
    fn = defined?(RB) && RB.respond_to?(:font) ? RB.font : nil
    fn = fn.name if fn.is_a?(Font)
    bmp.font.name = fn if fn && fn != "" && fn != []
    bmp.font.size = 12; bmp.font.bold = bmp.font.italic = false
    sp.bitmap = bmp; [sp, nil, nil]
  end
  def place(cx, top, bottom, placed, boxes)
    ix = (cx - W / 2).clamp(MIN_X, MAX_X); iy = (top - H - 4).clamp(MIN_Y, MAX_Y); fy = (bottom + 4).clamp(MIN_Y, MAX_Y)
    xs = DXS.map { |d| ix + d } << CMD_X
    ys = [iy, iy - SY, iy - SY * 2, iy - SY * 3, iy + SY, CMD_Y - H, fy, fy + SY, MIN_Y]
    placed.each { |px, py| xs.push(px - SX, px + SX); ys.push(py - SY, py + SY) }
    xs = xs.map { |v| v.clamp(MIN_X, MAX_X) }.uniq; ys = ys.map { |v| v.clamp(MIN_Y, MAX_Y) }.uniq
    bx = (ix < CMD_X && iy + H > CMD_Y ? CMD_X : ix); by = iy; best = Float::INFINITY
    ys.each do |y|
      xs.each do |x|
        next if (x < CMD_X && y + H > CMD_Y) || placed.any? { |px, py| x < px + SX && x + SX > px && y < py + SY && y + SY > py }
        s = (x - ix).abs * 1.4 + (y - iy).abs + (y > iy ? 12 : 0)
        boxes.each { |l, t, r, f| s += 28 if x < r && x + W > l && y < f && y + H > t }
        best, bx, by = s, x, y if s < best
      end
    end
    [bx, by]
  end
  def redraw(bmp, hp, maxhp)
    bmp.clear; txt = maxhp >= 100_000 ? "#{[hp * 100 / maxhp, 1].max}%" : "#{hp}/#{maxhp}"
    bmp.font.color = C_OUT; OUT.each { |ox, oy| bmp.draw_text(1 + ox, 1 + oy, W - 2, 14, txt, 1) }
    bmp.font.color = C_TXT; bmp.draw_text(1, 1, W - 2, 14, txt, 1)
    by = 16; iw = W - 6
    bmp.fill_rect(3, by + 7, W - 4, 1, C_SHD); bmp.fill_rect(1, by + 3, 1, 1, C_FRM); bmp.fill_rect(W - 2, by + 3, 1, 1, C_FRM)
    bmp.fill_rect(2, by, W - 4, 7, C_FRM); bmp.fill_rect(3, by + 1, iw, 5, C_BG); bmp.fill_rect(3, by + 1, iw, 1, C_GRV)
    fw = (iw * hp.to_f / maxhp).round.clamp(1, iw); fw = iw - 1 if hp < maxhp && fw == iw && iw > 1
    bmp.fill_rect(3, by + 1, fw, 1, C_HI); bmp.fill_rect(3, by + 2, fw, 2, C_MID); bmp.fill_rect(3, by + 4, fw, 2, C_LO)
    if fw >= 8; q = fw / 4; bmp.fill_rect(3, by + 2, q, 2, C_DM); bmp.fill_rect(3, by + 4, q, 2, C_DL); end
    bmp.fill_rect(2 + fw, by + 1, 1, 5, C_TIP) if fw > 1 && fw < iw
  end
end
