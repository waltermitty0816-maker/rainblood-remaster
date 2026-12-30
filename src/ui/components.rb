# frozen_string_literal: true
# 《雨血：死镇 Remastered》v0.3.1 水墨残卷通用 UI 组件库
# 全面废除 1px 闭合方框、四角金标与全行亮红条，改用透明水墨材质与非对称开放构图
module RB
  module UI
    module Draw
      @ink_wash_cache = {}
      @ink_wash_order = []
      @ink_divider_cache = {}
      @ink_divider_order = []
      @bottom_mist_cache = {}

      def self.clear_caches
        [@ink_wash_cache, @ink_divider_cache, @bottom_mist_cache].each do |h|
          h.each_value { |b| b.dispose if b && !b.disposed? }
          h.clear
        end
        @ink_wash_order.clear
        @ink_divider_order.clear
      end

      # 无硬框水墨底（采用渐隐墨底或真实水墨云底，外缘软化，绝不画四边 1px 矩形框架；内置 LRU 缓存避免反复逐像素回读卡顿）
      def self.ink_wash(bmp, x, y, w, h, alpha: 218, accent: :none, torn: false)
        return if w < 8 || h < 8
        key = [w, h, alpha, accent, torn]
        cached = @ink_wash_cache[key]
        unless cached && !cached.disposed?
          cached = Bitmap.new(w, h)
          base_c = Theme::INK_BASE
          if torn && (tile = Assets.get("textures/ink_paper_tile.png"))
            # FB-06：消除 180 硬下限，按 alpha 合成公式反解底层墨色不透明度，
            # 确保 center composite alpha 严格匹配请求值 alpha（实测 ink_paper_tile 均值 alpha ≈ 214/255）
            tile_op = (alpha * 0.24).round.clamp(10, 62)
            a_tile = (tile_op / 255.0) * (214.0 / 255.0)
            a_target = alpha.clamp(0, 255) / 255.0
            ink_alpha = (((a_target - a_tile) / [1.0 - a_tile, 0.05].max) * 255.0).round.clamp(0, 255)
          else
            tile = nil
            tile_op = 0
            ink_alpha = alpha.clamp(0, 255)
          end
          edge_h = [h / 6, 8].min
          edge_w = [w / 10, 10].min
          cached.fill_rect(edge_w, edge_h, [w - edge_w * 2, 1].max, [h - edge_h * 2, 1].max,
                           Theme.with_alpha(base_c, ink_alpha))
          edge_h.times do |i|
            a = (ink_alpha * ((i + 1).to_f / (edge_h + 1)) ** 1.3).round
            col = Theme.with_alpha(base_c, a)
            cached.fill_rect(edge_w, i, [w - edge_w * 2, 1].max, 1, col)
            cached.fill_rect(edge_w, h - 1 - i, [w - edge_w * 2, 1].max, 1, col)
          end
          edge_w.times do |i|
            a = (ink_alpha * ((i + 1).to_f / (edge_w + 1)) ** 1.4).round
            col = Theme.with_alpha(base_c, a)
            cached.fill_rect(i, edge_h, 1, [h - edge_h * 2, 1].max, col)
            cached.fill_rect(w - 1 - i, edge_h, 1, [h - edge_h * 2, 1].max, col)
          end

          if tile && tile_op > 0
            tmp = Bitmap.new(w, h)
            begin
              tx = 0
              while tx < w
                ty = 0
                while ty < h
                  cw = [tile.width, w - tx].min
                  ch = [tile.height, h - ty].min
                  tmp.blt(tx, ty, tile, Rect.new(0, 0, cw, ch), tile_op)
                  ty += tile.height
                end
                tx += tile.width
              end
              fade_edges(tmp, 10, 8)
              cached.blt(0, 0, tmp, Rect.new(0, 0, w, h))
            ensure
              tmp.dispose
            end
          end

          case accent
          when :top
            ink_divider(cached, 12, 3, [w - 24, 16].max)
          when :left
            lh = [h - 14, 10].min
            cached.fill_rect(2, 8, 2, [h - 16, 8].max, Theme.with_alpha(Theme::ASH_CYAN, 130))
            cached.fill_rect(2, 8, 2, lh, Theme::VERMILION_DARK) if lh > 0
          end

          if @ink_wash_order.size >= 16
            old_k = @ink_wash_order.shift
            old_b = @ink_wash_cache.delete(old_k)
            old_b.dispose if old_b && !old_b.disposed?
          end
          @ink_wash_cache[key] = cached
          @ink_wash_order << key
        end
        bmp.blt(x, y, cached, Rect.new(0, 0, w, h))
      end

      def self.fade_edges(bmp, ex, ey, ex_right: nil)
        return unless bmp && !bmp.disposed?
        src = (bmp.respond_to?(:hires) && bmp.hires && !bmp.hires.disposed?) ? bmp.hires : bmp
        return unless src.respond_to?(:raw_data) && src.respond_to?(:raw_data=)
        w, h = src.width, src.height
        return if w <= 0 || h <= 0
        expected = w * h * 4
        raw = src.raw_data
        return unless raw && raw.bytesize == expected
        sc_x = w.to_f / [bmp.width, 1].max
        sc_y = h.to_f / [bmp.height, 1].max
        ex_l = (ex * sc_x).round.clamp(0, w / 2)
        ex_r = ((ex_right.nil? ? ex : ex_right) * sc_x).round.clamp(0, w / 2)
        ey_s = (ey * sc_y).round.clamp(0, h / 2)
        return if ex_l <= 0 && ex_r <= 0 && ey_s <= 0
        buf = raw.dup
        row_stride = w * 4
        ey_s.times do |y|
          sc = (y + 1).to_f / (ey_s + 1)
          row_top = y * row_stride
          row_bot = (h - 1 - y) * row_stride
          w.times do |x|
            i1 = row_top + x * 4 + 3
            a1 = buf.getbyte(i1)
            buf.setbyte(i1, (a1 * sc).to_i) if a1 > 0
            i2 = row_bot + x * 4 + 3
            a2 = buf.getbyte(i2)
            buf.setbyte(i2, (a2 * sc).to_i) if a2 > 0
          end
        end
        ex_l.times do |x|
          sc = (x + 1).to_f / (ex_l + 1)
          x_l = x * 4 + 3
          (ey_s...(h - ey_s)).each do |y|
            i1 = y * row_stride + x_l
            a1 = buf.getbyte(i1)
            buf.setbyte(i1, (a1 * sc).to_i) if a1 > 0
          end
        end
        ex_r.times do |x|
          sc = (x + 1).to_f / (ex_r + 1)
          x_r = (w - 1 - x) * 4 + 3
          (ey_s...(h - ey_s)).each do |y|
            i2 = y * row_stride + x_r
            a2 = buf.getbyte(i2)
            buf.setbyte(i2, (a2 * sc).to_i) if a2 > 0
          end
        end
        src.raw_data = buf
      end

      # 向下兼容旧接口名，内部已升级为无闭合边框的开放墨池风格
      def self.panel(bmp, x, y, w, h, bg: Theme::INK_PANEL, border: nil,
                     corners: false, accent: :none, shadow: false)
        ink_wash(bmp, x, y, w, h, alpha: bg.alpha, accent: accent, torn: corners)
      end

      # 底部或局部渐变墨雾（上半柔散过渡，下半文字区保持高对比暗底；缓存复用）
      def self.bottom_mist(bmp, x, y, w, h, max_alpha: 242)
        return if w <= 0 || h <= 0
        key = [w, h, max_alpha]
        cached = @bottom_mist_cache[key]
        unless cached && !cached.disposed?
          cached = Bitmap.new(w, h)
          h.times do |i|
            t = i.to_f / [h - 1, 1].max
            curve = t < 0.36 ? ((t / 0.36) ** 1.5) * 0.78 : (0.78 + ((t - 0.36) / 0.64) * 0.22)
            a = (max_alpha * curve).round.clamp(0, 255)
            cached.fill_rect(0, i, w, 1, Theme.with_alpha(Theme::INK_DEEP, a))
          end
          if @bottom_mist_cache.size >= 8
            @bottom_mist_cache.each_value { |b| b.dispose if b && !b.disposed? }
            @bottom_mist_cache.clear
          end
          @bottom_mist_cache[key] = cached
        end
        bmp.blt(x, y, cached, Rect.new(0, 0, w, h))
      end

      # 干笔飞白分隔线（FB-07：纤细 4px 画布居中笔锋，两端自然渐隐收笔，杜绝深灰矩形带）
      def self.ink_divider(bmp, x, y, w, opacity = 205)
        return if w <= 4
        tex = Assets.get("brushes/ink_divider.png")
        if tex && !tex.disposed?
          if w <= 36
            Assets.blit_fit(bmp, x, y + 1, w, 4, "brushes/ink_divider.png", opacity)
          else
            key = [w, opacity]
            cached = @ink_divider_cache[key]
            unless cached && !cached.disposed?
              cached = Bitmap.new(w, 4)
              cached.stretch_blt(Rect.new(0, 0, w, 4), tex, Rect.new(0, 0, tex.width, tex.height), opacity)
              fade_edges(cached, [w / 6, 22].min, 0)
              if @ink_divider_order.size >= 24
                old_k = @ink_divider_order.shift
                old_b = @ink_divider_cache.delete(old_k)
                old_b.dispose if old_b && !old_b.disposed?
              end
              @ink_divider_cache[key] = cached
              @ink_divider_order << key
            end
            bmp.blt(x, y + 1, cached, Rect.new(0, 0, w, 4))
          end
          return
        end
        half = w / 2
        w.times do |i|
          d = 1.0 - ((i - half).abs.to_f / [half, 1].max)
          a = (150 * (d ** 0.7)).round
          bmp.fill_rect(x + i, y + 2, 1, 1, Theme.with_alpha(Theme::ASH_CYAN, a))
        end
      end

      def self.divider(bmp, x, y, w, accent_w: 0)
        ink_divider(bmp, x, y, w)
        if accent_w > 0
          sword_scar(bmp, x, y + 1, [accent_w, w].min, 4, 180)
        end
      end

      # 血红剑痕 / 丝线细笔（仅限核心焦点或危险表达）
      def self.sword_scar(bmp, x, y, w, h = 5, opacity = 240)
        return if w <= 4
        return if Assets.blit_fit(bmp, x, y, w, h, "brushes/sword_scar_red.png", opacity)
        w.times do |i|
          t = i.to_f / [w - 1, 1].max
          a = (opacity * (1.0 - t ** 1.6)).round
          bmp.fill_rect(x + i, y + h / 2, 1, 2, Theme.with_alpha(Theme::VERMILION_CORE, a))
        end
      end

      # 枯笔焦点扫痕（替代机械红色大长条）：冷墨枯笔底 + 左侧小朱砂印 / 剑锋微标
      def self.brush_focus(bmp, x, y, w, h, danger: false, scar_w: nil)
        return if w < 12 || h < 8
        Assets.blit_fit(bmp, x, y, w, h, "brushes/focus_ink_sweep.png", 215)
        sw = scar_w || [w * 0.28, 72].min.round
        if danger
          sword_scar(bmp, x + 2, y + h - 5, sw, 5, 245)
        else
          sword_scar(bmp, x + 2, y + h - 4, sw, 4, 210)
        end
        seal(bmp, x + 4, y + (h - 12) / 2, 12, danger ? 240 : 205)
      end

      # 向下兼容 selection_wash 调用，严格禁止拉通全行红色渐变！
      def self.selection_wash(bmp, x, y, w, h, accent: true)
        return if w < 8 || h < 4
        Assets.blit_fit(bmp, x, y, w, h, "brushes/focus_ink_sweep.png", 210)
        if accent
          sw = [w * 0.26, 68].min.round
          sword_scar(bmp, x + 2, y + h - 4, sw, 4, 220)
          seal(bmp, x + 4, y + (h - 12) / 2, 12, 210)
        end
      end

      def self.seal(bmp, x, y, size = 14, opacity = 230)
        if Assets.blit_fit(bmp, x, y, size, size, "symbols/seal_tiny.png", opacity)
          # 在深墨底上提亮极细内缘以保辨识度，同时控制面积
          bmp.fill_rect(x + size / 3, y + size / 3, 2, 2, Theme.with_alpha(Theme::VERMILION_BRIGHT, [opacity, 200].min)) if size >= 11
          return true
        end
        bmp.fill_rect(x, y, size, size, Theme.with_alpha(Theme::VERMILION_CORE, opacity))
      end

      # 生命槽（手绘墨槽 + 浓血笔触填充） / 杀气槽（残剑剑气轮廓 + 冷青填锋）
      def self.bar(bmp, x, y, w, h, ratio, trail_ratio: nil, style: :hp)
        return if w < 12 || h < 6
        r = ratio.to_f.clamp(0.0, 1.0)
        if style == :sp
          Assets.blit_fit(bmp, x, y - 2, w, h + 6, "brushes/sp_blade_frame.png", 220)
          ix, iy, iw, ih = x + 6, y + 1, w - 12, [h - 1, 4].max
        else
          Assets.blit_fit(bmp, x, y - 2, w, h + 5, "brushes/hp_trough_ink.png", 230)
          ix, iy, iw, ih = x + 3, y + 1, w - 6, [h - 1, 4].max
        end
        return if iw <= 0 || ih <= 0
        if trail_ratio && trail_ratio > r
          tw = (iw * trail_ratio.to_f.clamp(0.0, 1.0)).round.clamp(0, iw)
          tc = (style == :sp ? Theme::SP_TRAIL : Theme::HP_TRAIL)
          bmp.fill_rect(ix, iy, tw, ih, tc) if tw > 0
        end
        fw = r > 0 ? (iw * r).round.clamp(1, iw) : 0
        fw = iw - 1 if r < 1.0 && fw == iw && iw > 1
        return if fw <= 0

        fill_tex = style == :sp ? Assets.get("brushes/sp_blade_fill.png") : Assets.get("brushes/hp_fill_blood.png")
        if fill_tex && !fill_tex.disposed?
          sw = [(fill_tex.width * r).round, 1].max
          bmp.stretch_blt(Rect.new(ix, iy, fw, ih), fill_tex, Rect.new(0, 0, sw, fill_tex.height))
        else
          col = style == :sp ? Theme::SP_MID : Theme::HP_MID
          bmp.fill_rect(ix, iy, fw, ih, col)
        end
        if fw > 1 && fw < iw
          tip = style == :sp ? Theme::PAPER_BRIGHT : Theme::VERMILION_BRIGHT
          bmp.fill_rect(ix + fw - 1, iy, 1, ih, tip)
        end
      end

      # 羽化融合式头像（去双层硬边框）
      def self.masked_portrait(bmp, x, y, w, h, src_path, crop_rect: nil, opacity: 255)
        masked = Assets.masked_portrait(src_path, w, h, crop_rect: crop_rect)
        if masked && !masked.disposed?
          bmp.blt(x, y, masked, Rect.new(0, 0, w, h), opacity)
          return true
        end
        false
      end

      # 保留兼容调用，内部不再画外围灰框与底红线
      def self.portrait_frame(bmp, x, y, w, h, head_bmp, src_rect: nil)
        return unless head_bmp && !head_bmp.disposed?
        sr = src_rect || Rect.new(0, 0, head_bmp.width, head_bmp.height)
        bmp.stretch_blt(Rect.new(x, y, w, h), head_bmp, sr)
      end

      # 非当前活动栏的次级选中底（冷青/旧金微衬，严禁朱砂抢焦点）
      def self.selected_wash(bmp, x, y, w, h)
        return if w < 12 || h < 8
        Assets.blit_fit(bmp, x, y, w, h, "brushes/focus_ink_sweep.png", 145)
        bmp.fill_rect(x + 2, y + 4, 2, [h - 8, 6].max, Theme::GOLD_MUTED)
      end

      # 统一绘制物品/技能图标（自动裁去原版 24×24 素材外圈 1px 亮灰方框，缺图时以克制水墨圆点兜底）
      def self.item_icon(bmp, x, y, icon_name, size: 24, opacity: 255, fallback_color: nil)
        ic = nil
        unless icon_name.to_s.strip.empty?
          begin
            ic = RPG::Cache.icon(icon_name)
          rescue StandardError
            ic = nil
          end
        end
        if ic && !ic.disposed? && ic.width >= 8 && ic.height >= 8
          pad = (ic.width >= 20 && ic.height >= 20) ? 1 : 0
          sr = Rect.new(pad, pad, ic.width - pad * 2, ic.height - pad * 2)
          bmp.stretch_blt(Rect.new(x + 1, y + 1, size - 2, size - 2), ic, sr, opacity)
          return true
        end
        cx = x + size / 2
        cy = y + size / 2
        col = Theme.with_alpha(fallback_color || Theme::ASH_MIST, [opacity, 185].min)
        bmp.fill_rect(cx - 5, cy - 5, 10, 10, Theme.with_alpha(Theme::INK_DEEP, [opacity, 180].min))
        bmp.fill_rect(cx - 3, cy - 3, 6, 6, col)
        bmp.fill_rect(cx - 1, cy - 1, 2, 2, Theme.with_alpha(Theme::PAPER_BRIGHT, [opacity, 205].min))
        false
      end

      # 克制键盘微标（去除方括号，采用旧金字符 + 淡墨微标）
      def self.key_hint(bmp, x, y, key, label, size: Type::SUB)
        kw = Type.measure(bmp, key.to_s, size: Type::MICRO, role: :num).width + 4
        Type.draw(bmp, x, y + 1, kw, 18, key.to_s, 0, size: Type::MICRO, role: :num, color: Theme::GOLD_MUTED)
        lw = Type.measure(bmp, label, size: size, role: :body).width + 6
        Type.draw(bmp, x + kw + 3, y, lw, 20, label, 0, size: size, role: :body, color: Theme::PAPER_MUTED)
        kw + 6 + lw
      end

      def self.badge(bmp, x, y, text, active: false, danger: false, color: nil)
        tw = Type.measure(bmp, text, size: Type::MICRO, role: :ui).width + 14
        bh = 18
        Assets.blit_fit(bmp, x, y, tw, bh, "brushes/focus_ink_sweep.png", active ? 185 : 130)
        if danger
          sword_scar(bmp, x + 1, y + bh - 4, [tw - 2, 24].min, 3, 225)
        elsif active
          bmp.fill_rect(x + 6, y + bh - 2, [tw - 12, 12].max, 1, Theme.with_alpha(Theme::GOLD_MUTED, 145))
        end
        fg = color || (active ? Theme::GOLD_TEXT : Theme::PAPER_MUTED)
        Type.draw(bmp, x, y, tw, bh, text, 1, size: Type::MICRO, role: :ui, color: fg)
        tw
      end
    end

    # 统一全屏宣纸暗墨景深底（只读读取 Save/shot.png，严禁修改或删除）
    class Backdrop
      def initialize(z = 20, use_shot: true, dim_alpha: 208)
        @sp = Sprite.new
        @sp.z = z
        b = Bitmap.new(640, 480)
        loaded = false
        if use_shot && FileTest.exist?("Save/shot.png")
          begin
            shot = Bitmap.new("Save/shot.png")
            b.stretch_blt(Rect.new(0, 0, 640, 480), shot, Rect.new(0, 0, shot.width, shot.height))
            shot.dispose
            loaded = true
          rescue StandardError
            loaded = false
          end
        end
        unless loaded
          # 标题或无快照场景回退：雨夜暗青灰素底
          b.fill_rect(0, 0, 640, 480, Theme::INK_DEEP)
        end
        b.fill_rect(0, 0, 640, 480, Theme.with_alpha(Theme::INK_DEEP, loaded ? dim_alpha : 120))
        Assets.blit_fit(b, 0, 0, 640, 480, "textures/rice_paper_tile.png", 22)
        Assets.blit_fit(b, 0, 0, 260, 480, "textures/ink_vignette_side.png", 95)
        @sp.bitmap = b
      end

      def dispose
        return unless @sp && !@sp.disposed?
        @sp.bitmap.dispose if @sp.bitmap && !@sp.bitmap.disposed?
        @sp.dispose
      end
    end

    # 按需缓存的无硬框水墨面板精灵
    class PanelSprite
      attr_reader :sprite

      def initialize(z = 2000, viewport = nil)
        @sprite = viewport ? Sprite.new(viewport) : Sprite.new
        @sprite.z = z
        @sprite.visible = false
        @key = nil
      end

      def set(x, y, w, h, bg: Theme::INK_PANEL, border: nil,
              corners: false, accent: :none, shadow: false)
        @sprite.x = x
        @sprite.y = y
        key = [w, h, bg.red, bg.green, bg.blue, bg.alpha, corners, accent]
        if @key != key || !@sprite.bitmap || @sprite.bitmap.disposed?
          @key = key
          bw = [w, 8].max
          bh = [h, 8].max
          if !@sprite.bitmap || @sprite.bitmap.disposed? || @sprite.bitmap.width != bw || @sprite.bitmap.height != bh
            @sprite.bitmap.dispose if @sprite.bitmap && !@sprite.bitmap.disposed?
            @sprite.bitmap = RB::UI::HiRes.bitmap(bw, bh)
          else
            @sprite.bitmap.clear
          end
          Draw.ink_wash(@sprite.bitmap, 0, 0, bw, bh, alpha: bg.alpha, accent: accent, torn: corners)
        end
        @sprite.visible = true
      end

      def opacity=(v); @sprite.opacity = v unless @sprite.disposed?; end
      def opacity; @sprite.disposed? ? 0 : @sprite.opacity; end
      def visible=(v); @sprite.visible = v unless @sprite.disposed?; end
      def visible; !@sprite.disposed? && @sprite.visible; end
      def z=(v); @sprite.z = v unless @sprite.disposed?; end

      def dispose
        return if !@sprite || @sprite.disposed?
        @sprite.bitmap.dispose if @sprite.bitmap && !@sprite.bitmap.disposed?
        @sprite.dispose
      end

      def disposed?; !@sprite || @sprite.disposed?; end
    end

    # 克制斜雨丝动态层
    class RainLayer
      COUNT = 18

      def initialize(z = 25, max_opacity = 54)
        @max_op = max_opacity
        @bmp = Bitmap.new(3, 28)
        28.times do |i|
          dx = 2 - (i * 2 / 27.0).round
          a = (Math.sin(i * Math::PI / 27.0) * 185).round
          @bmp.fill_rect(dx, i, 1, 1, Color.new(188, 200, 204, a))
        end
        @drops = Array.new(COUNT) do |i|
          sp = Sprite.new
          sp.bitmap = @bmp
          sp.z = z
          sp.x = (i * 43 + 17) % 640
          sp.y = (i * 67 + 29) % 480
          sp.opacity = (max_opacity * (0.45 + 0.55 * ((i % 4) / 3.0))).round
          [sp, 5.2 + (i % 3) * 1.3, (i % 4)]
        end
      end

      def update(alpha_scale = 1.0)
        anim = Anim.enabled?
        env = defined?(RB) && RB.respond_to?(:setting) ? RB.setting('EnvFx', 'high') : 'high'
        off = (env == 'off')
        low = (env == 'low')
        @drops.each_with_index do |entry, idx|
          sp, vy, tier = entry
          next if sp.disposed?
          if off || (low && idx.odd?)
            sp.visible = false
            next
          end
          sp.visible = true
          if anim
            sp.y += vy
            sp.x -= vy * 0.14
            if sp.y > 480
              sp.y = -30 - rand(40)
              sp.x = rand(660)
            end
            sp.x += 660 if sp.x < -10
          end
          base = @max_op * (0.45 + 0.55 * (tier / 3.0))
          sp.opacity = (base * alpha_scale * (low ? 0.65 : 1.0)).round.clamp(0, 255)
        end
      end

      def dispose
        @drops.each { |sp, *| sp.dispose if sp && !sp.disposed? }
        @drops.clear
        @bmp.dispose if @bmp && !@bmp.disposed?
        @bmp = nil
      end
    end

    # 去 SaaS 化确认弹窗（无硬方框与胶囊按钮，使用残卷墨底 + 行楷题字 + 剑痕焦点）
    class ModalConfirm
      def initialize(title, message, confirm_label = "确认", cancel_label = "取消", z = 26000)
        @title = title.to_s
        @message = message.to_s
        if confirm_label.is_a?(Array)
          z = cancel_label.is_a?(Numeric) ? cancel_label.to_i : z
          @labels = [confirm_label[0].to_s, (confirm_label[1] || "取消").to_s]
        else
          @labels = [confirm_label.to_s, cancel_label.to_s]
        end
        @index = 1
        @result = nil
        @dim = Sprite.new
        @dim.z = z
        @dim.bitmap = Bitmap.new(640, 480)
        @dim.bitmap.fill_rect(0, 0, 640, 480, Theme::INK_OVERLAY)

        @w = 356
        @h = 160
        @x = (640 - @w) / 2
        @y = (480 - @h) / 2
        @box = Sprite.new
        @box.z = z + 1
        @box.x = @x
        @box.y = @y
        @box.bitmap = RB::UI::HiRes.bitmap(@w, @h)
        redraw
      end

      def run
        loop do
          Graphics.update
          Input.update
          update
          return @result unless @result.nil?
        end
      ensure
        dispose
      end

      def update
        if Input.trigger?(Input::LEFT) || Input.trigger?(Input::UP)
          play_cursor; @index = 0; redraw
        elsif Input.trigger?(Input::RIGHT) || Input.trigger?(Input::DOWN)
          play_cursor; @index = 1; redraw
        elsif Input.trigger?(Input::B)
          $game_system.se_play($data_system.cancel_se) if $game_system && $data_system
          @result = false
        elsif Input.trigger?(Input::C)
          decide(@index == 0)
        elsif RB.option('Mouse', true) && Input.rb_mouse_in?
          mx, my = Input.mouse_x - @x, Input.mouse_y - @y
          2.times do |i|
            bx = 56 + i * 136
            by = @h - 46
            if mx.between?(bx, bx + 108) && my.between?(by, by + 30)
              if @index != i && Input.rb_mouse[2]
                play_cursor; @index = i; redraw
              end
              if RB.mouse_click?
                RB.consume_click
                decide(i == 0)
              end
            end
          end
        end
      end

      def dispose
        [@box, @dim].each do |sp|
          next unless sp && !sp.disposed?
          sp.bitmap.dispose if sp.bitmap && !sp.bitmap.disposed?
          sp.dispose
        end
      end

      private

      def play_cursor
        $game_system.se_play($data_system.cursor_se) if $game_system && $data_system
      end

      def decide(ok)
        if ok
          $game_system.se_play($data_system.decision_se) if $game_system && $data_system
        else
          $game_system.se_play($data_system.cancel_se) if $game_system && $data_system
        end
        @result = ok
      end

      def redraw
        b = @box.bitmap
        b.clear
        Draw.ink_wash(b, 0, 0, @w, @h, alpha: 210, accent: :top, torn: true)
        Type.draw(b, 26, 16, @w - 52, 28, @title, 0, size: 22, role: :inscription, color: Theme::PAPER_BRIGHT)
        Draw.ink_divider(b, 24, 48, @w - 48)
        Type.draw(b, 26, 58, @w - 52, 42, @message, 0, size: Type::UI, role: :body, color: Theme::PAPER_WHITE)
        2.times do |i|
          bx = 56 + i * 136
          by = @h - 46
          sel = (@index == i)
          if sel
            Assets.blit_fit(b, bx, by, 108, 30, "brushes/focus_ink_sweep.png", 210)
            Draw.sword_scar(b, bx + 8, by + 26, 92, 4, i == 0 ? 240 : 190)
            Draw.seal(b, bx + 6, by + 9, 12, 215)
          end
          col = sel ? (i == 0 ? Theme::VERMILION_TEXT : Theme::PAPER_BRIGHT) : Theme::PAPER_MUTED
          Type.draw(b, bx, by + 2, 108, 26, @labels[i], 1,
                    size: sel ? 20 : 16, role: sel ? :inscription : :ui, color: col)
        end
      end
    end

    # 非对称水墨古卷设置浮层（替代 alpha1 居中 SaaS 模态弹窗）
    class QuickSettingsModal
      SCREENS = %w[auto 1 2 3 full].freeze
      SCREEN_NAMES = { 'auto' => '自动等比', '1' => '1× (640×480)', '2' => '2× (1280×960)', '3' => '3× (1920×1440)', 'full' => '全屏等比' }.freeze
      TEXT_SPEEDS = { '0' => '瞬间显现', '1' => '疾速逐字', '2' => '缓叙逐字' }.freeze

      ITEMS = [
        [:screen, '显示模式'],
        [:font,   '界面字体'],
        [:bgm,    '音乐音量'],
        [:se,     '音效音量'],
        [:bspd,   '战斗倍速'],
        [:tspd,   '对白速度'],
        [:auto,   '切换地图自动存档'],
        [:run,    '默认奔跑'],
        [:mouse,  '鼠标操作'],
        [:anim,   '界面动效'],
        [:close,  '合卷返回']
      ].freeze

      def initialize(z = 24000)
        @index = 0
        @done = false
        @dim = Sprite.new
        @dim.z = z
        @dim.bitmap = Bitmap.new(640, 480)
        @dim.bitmap.fill_rect(0, 0, 640, 480, Theme::INK_OVERLAY)
        # 右偏非对称墨云卷轴展开（x>=292 严格避让左侧竖排“雨血之死镇”题字）
        @w, @h = 336, 428
        @x, @y = 292, 26
        @sp = Sprite.new
        @sp.z = z + 1
        @sp.x, @sp.y = @x, @y
        @sp.bitmap = RB::UI::HiRes.bitmap(@w, @h)
        redraw
      end

      def run
        loop do
          Graphics.update
          Input.update
          update
          break if @done
        end
      ensure
        dispose
      end

      def update
        if Input.repeat?(Input::UP)
          play_cursor; @index = (@index - 1) % ITEMS.size; redraw
        elsif Input.repeat?(Input::DOWN)
          play_cursor; @index = (@index + 1) % ITEMS.size; redraw
        elsif Input.repeat?(Input::LEFT)
          adjust(@index, -1)
        elsif Input.repeat?(Input::RIGHT)
          adjust(@index, 1)
        elsif Input.trigger?(Input::C)
          if ITEMS[@index][0] == :close
            close_modal
          else
            adjust(@index, 1)
          end
        elsif Input.trigger?(Input::B)
          close_modal
        elsif RB.option('Mouse', true) && Input.rb_mouse_in?
          mx, my = Input.mouse_x - @x, Input.mouse_y - @y
          row = (my - 76) / 28
          if mx.between?(18, @w - 18) && row.between?(0, ITEMS.size - 1)
            if @index != row && Input.rb_mouse[2]
              play_cursor; @index = row; redraw
            end
            if RB.mouse_click?
              RB.consume_click
              if ITEMS[row][0] == :close
                close_modal
              else
                dir = mx < @w - 110 ? -1 : 1
                dir = 1 if mx < 190
                @index = row
                adjust(row, dir)
              end
            end
          elsif RB.mouse_click? && (!mx.between?(0, @w) || !my.between?(0, @h))
            RB.consume_click
            close_modal
          end
        end
      end

      def dispose
        [@sp, @dim].each do |sp|
          next unless sp && !sp.disposed?
          sp.bitmap.dispose if sp.bitmap && !sp.bitmap.disposed?
          sp.dispose
        end
      end

      private

      def play_cursor
        $game_system.se_play($data_system.cursor_se) if $game_system && $data_system
      end

      def close_modal
        RB.save_settings
        RB::FX.reload if defined?(RB::FX) && RB::FX.respond_to?(:reload)
        $game_system.se_play($data_system.decision_se) if $game_system && $data_system
        @done = true
      end

      def adjust(idx, dir)
        key = ITEMS[idx][0]
        case key
        when :screen
          cur = RB.setting('Screen', 'auto')
          pos = SCREENS.index(cur) || 0
          nxt = SCREENS[(pos + dir) % SCREENS.size]
          RB.set_setting('Screen', nxt)
          RB.screen if RB.respond_to?(:screen)
        when :font
          # 字体已全游戏统一为霞鹜文楷，旧槽位不再切换字体族
          Type.clear_cache
        when :bgm
          v = (RB.setting('BGM', '80').to_i + dir * 10).clamp(0, 100)
          RB.set_setting('BGM', v.to_s)
          RB::FX.reload if defined?(RB::FX)
          $game_system.bgm_play($game_system.playing_bgm) if $game_system && $game_system.playing_bgm
        when :se
          v = (RB.setting('SE', '90').to_i + dir * 10).clamp(0, 100)
          RB.set_setting('SE', v.to_s)
          RB::FX.reload if defined?(RB::FX)
        when :bspd
          v = ((RB.setting('BattleSpeed', '1').to_i - 1 + dir) % 3) + 1
          RB.set_setting('BattleSpeed', v.to_s)
          RB::FX.speed = v if defined?(RB::FX)
        when :tspd
          v = (RB.setting('TextSpeed', '0').to_i + dir) % 3
          RB.set_setting('TextSpeed', v.to_s)
        when :auto
          RB.set_setting('AutoSave', RB.option('AutoSave', true) ? '0' : '1')
        when :run
          RB.set_setting('AlwaysRun', RB.option('AlwaysRun', false) ? '0' : '1')
        when :mouse
          nv = RB.option('Mouse', true) ? '0' : '1'
          RB.set_setting('Mouse', nv)
          Graphics.show_cursor = (nv == '1')
        when :anim
          RB.set_setting('UIAnim', RB.option('UIAnim', true) ? '0' : '1')
        end
        play_cursor
        redraw
      end

      def value_label(key)
        case key
        when :screen then SCREEN_NAMES[RB.setting('Screen', 'auto')] || '自动等比'
        when :font   then '霞鹜文楷'
        when :bgm    then "#{RB.setting('BGM', '80').to_i}%"
        when :se     then "#{RB.setting('SE', '90').to_i}%"
        when :bspd   then "#{RB.setting('BattleSpeed', '1').to_i}×"
        when :tspd   then TEXT_SPEEDS[RB.setting('TextSpeed', '0')] || '瞬间显现'
        when :auto   then RB.option('AutoSave', true) ? '开启' : '关闭'
        when :run    then RB.option('AlwaysRun', false) ? '开启' : '关闭'
        when :mouse  then RB.option('Mouse', true) ? '开启' : '关闭'
        when :anim   then RB.option('UIAnim', true) ? '开启' : '关闭'
        else ''
        end
      end

      def redraw
        b = @sp.bitmap
        b.clear
        Draw.ink_wash(b, 0, 0, @w, @h, alpha: 244, accent: :top, torn: true)
        Type.draw(b, 24, 18, 200, 30, '卷宗 · 设置', 0, size: 24, role: :inscription, color: Theme::PAPER_BRIGHT)
        Type.draw(b, 200, 26, @w - 222, 20, '与启动器同步', 2, size: Type::MICRO, role: :body, color: Theme::PAPER_DIM)
        Draw.ink_divider(b, 22, 56, @w - 44)
        ITEMS.each_with_index do |(key, label), i|
          ry = 76 + i * 28
          sel = (@index == i)
          if sel
            Draw.brush_focus(b, 18, ry - 1, @w - 36, 26, scar_w: 76)
          end
          if key == :close
            Draw.ink_divider(b, 24, ry - 5, @w - 48)
            Type.draw(b, 38, ry + 1, @w - 76, 24, label, 0,
                      size: sel ? 20 : 17, role: sel ? :inscription : :heading,
                      color: sel ? Theme::PAPER_BRIGHT : Theme::GOLD_MUTED)
          else
            Type.draw(b, 38, ry + 2, 146, 22, label, 0,
                      size: 15, role: :body,
                      color: sel ? Theme::PAPER_BRIGHT : Theme::PAPER_WHITE)
            if key == :bgm || key == :se
              pct = RB.setting(key == :bgm ? 'BGM' : 'SE', key == :bgm ? '80' : '90').to_i.clamp(0, 100)
              sx = @w - 134
              b.fill_rect(sx, ry + 11, 56, 4, Theme::INK_DEEP)
              b.fill_rect(sx + 1, ry + 12, (54 * pct / 100.0).round, 2, sel ? Theme::GOLD_TEXT : Theme::ASH_MIST)
              Type.draw(b, sx + 60, ry + 2, 50, 22, "#{pct}%", 2,
                        size: 14, role: :num, color: sel ? Theme::GOLD_TEXT : Theme::PAPER_MUTED)
            else
              val = value_label(key)
              val_text = sel ? "<  #{val}  >" : val
              Type.draw(b, 174, ry + 2, @w - 198, 22, val_text, 2,
                        size: 14, role: :num,
                        color: sel ? Theme::GOLD_TEXT : Theme::PAPER_MUTED)
            end
          end
        end
        Draw.ink_divider(b, 24, @h - 38, @w - 48)
        x = 24
        x += Draw.key_hint(b, x, @h - 28, '↑↓', '择项') + 10
        x += Draw.key_hint(b, x, @h - 28, '←→', '调校') + 10
        Draw.key_hint(b, x, @h - 28, 'Esc', '合卷')
      end
    end
  end
end

# 统一所有原生 Window 派生类的主题色系，避免旧版高饱和蓝/黄/红残留
class Window_Base
  def normal_color; RB::UI::Theme::PAPER_WHITE; end
  def disabled_color; RB::UI::Theme::PAPER_DIM; end
  def system_color; RB::UI::Theme::GOLD_MUTED; end
  def crisis_color; RB::UI::Theme::CRISIS_AMBER; end
  def knockout_color; RB::UI::Theme::VERMILION_TEXT; end
  def text_color(n); RB::UI::Theme.text_color(n); end
end
