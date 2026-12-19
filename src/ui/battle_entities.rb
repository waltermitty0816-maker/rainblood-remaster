# frozen_string_literal: true
# 《雨血：死镇 Remastered》v0.4.2 统一战斗实体空间模型、Alpha掩码缓存、调试层与目标审计日志
# 所有战斗 UI（血条、选中反馈、鼠标命中、键盘空间选敌、伤害锚点、调试图层）共享同一几何数据源，
# 严格以 Game_Enemy 实例与 enemy.index（真实敌群序号）索引，彻底根除 Spriteset_Battle 逆序与 ox=2*fw 偏移。

module RB
  module BattleAudit
    MAX_EVENTS = 64
    @events = []
    class << self
      attr_reader :events
      def clear!; @events.clear; end
      def record(stage, data = {})
        @events << { frame: (defined?(Graphics) ? Graphics.frame_count : 0), stage: stage, data: data }
        @events.shift while @events.size > MAX_EVENTS
      end
      def last_for(stage)
        @events.reverse.find { |e| e[:stage] == stage }
      end
    end
  end

  module UI
    module BattleDebug
      @enabled = false
      class << self
        def enabled?
          @enabled || (defined?(RB) && RB.respond_to?(:option) && RB.option('BattleDebug', false))
        end
        def enabled=(v); @enabled = !!v; end
        def toggle!; @enabled = !@enabled; end
      end
    end

    module BattleAlphaCache
      CELL = 4 # 4×4 降采样 Alpha 点击掩码网格
      @cache = {}

      def self.clear!
        @cache.clear
      end

      def self.get(battler_name, battler_hue, bitmap, frame_count = 4)
        return nil unless bitmap && !bitmap.disposed?
        key = [battler_name.to_s, battler_hue.to_i, bitmap.width, bitmap.height, frame_count]
        return @cache[key] if @cache.key?(key)

        src = (bitmap.respond_to?(:hires) && bitmap.hires) ? bitmap.hires : bitmap
        scale = src.width.to_f / [bitmap.width, 1].max
        fw_lo = bitmap.width / [frame_count, 1].max
        fh_lo = bitmap.height
        return nil if fw_lo <= 0 || fh_lo <= 0

        raw = nil
        begin
          raw = src.raw_data if src.respond_to?(:raw_data)
        rescue StandardError
          raw = nil
        end

        entry = { fw: fw_lo, fh: fh_lo, frames: [], union: nil, masks: [] }
        sw = src.width
        sh = src.height
        expected = sw * sh * 4

        if raw.is_a?(String) && raw.bytesize >= expected
          # 仅在首次加载此贴图时扫描一次 CPU 字节流，绝不在热循环读 GPU 像素
          ux1 = fw_lo; uy1 = fh_lo; ux2 = -1; uy2 = -1
          frame_count.times do |f|
            fx0 = (f * fw_lo * scale).round
            fx1 = [((f + 1) * fw_lo * scale).round, sw].min
            min_x = fw_lo; min_y = fh_lo; max_x = -1; max_y = -1
            cols = (fw_lo + CELL - 1) / CELL
            rows = (fh_lo + CELL - 1) / CELL
            mask = Array.new(rows * cols, false)

            (0...fh_lo).step(2) do |ly|
              sy = (ly * scale).round.clamp(0, sh - 1)
              row_off = sy * sw * 4
              (0...fw_lo).step(2) do |lx|
                sx = (fx0 + lx * scale).round.clamp(0, sw - 1)
                a = raw.getbyte(row_off + sx * 4 + 3)
                next unless a && a > 28
                min_x = lx if lx < min_x
                min_y = ly if ly < min_y
                max_x = lx + 1 if lx + 1 > max_x
                max_y = ly + 1 if ly + 1 > max_y
                mr = ly / CELL
                mc = lx / CELL
                mask[mr * cols + mc] = true if mr < rows && mc < cols
              end
            end

            if max_x >= 0
              fb = [min_x, min_y, [max_x - min_x + 1, 1].max, [max_y - min_y + 1, 1].max]
              entry[:frames] << fb
              entry[:masks] << { cols: cols, rows: rows, bits: mask }
              ux1 = min_x if min_x < ux1
              uy1 = min_y if min_y < uy1
              ux2 = max_x if max_x > ux2
              uy2 = max_y if max_y > uy2
            else
              entry[:frames] << nil
              entry[:masks] << nil
            end
          end
          entry[:union] = ux2 >= 0 ? [ux1, uy1, ux2 - ux1 + 1, uy2 - uy1 + 1] : nil
        else
          # 无 raw_data 兜底：使用完整帧框
          fb = [0, 0, fw_lo, fh_lo]
          frame_count.times { entry[:frames] << fb; entry[:masks] << nil }
          entry[:union] = fb
        end

        @cache.shift if @cache.size >= 32
        @cache[key] = entry
      end
    end

    class BattleEntityView
      attr_reader :enemy, :troop_index, :sprite, :sprite_index, :frame_index,
                  :frame_rect, :visible_rect, :stable_rect,
                  :head_anchor, :body_center, :foot_anchor,
                  :draw_order, :has_visible_pixels, :alpha_mask, :mirror

      def initialize(enemy, sprite, sprite_index)
        @enemy = enemy
        @troop_index = enemy.index
        @sprite = sprite
        @sprite_index = sprite_index

        sr = sprite.src_rect
        bmp = sprite.bitmap
        fw = sr.width.to_i
        fh = sr.height.to_i
        @frame_index = (fw > 0 && bmp && !bmp.disposed?) ? (sr.x / fw).to_i.clamp(0, 3) : 0
        @mirror = !!sprite.mirror

        # 计入所属 viewport 偏移（含镜头震动 ox/oy）
        vp = sprite.viewport
        v_ox = vp ? (vp.rect.x - vp.ox) : 0
        v_oy = vp ? (vp.rect.y - vp.oy) : 0
        vp_z = vp ? vp.z.to_i : 0

        zx = (sprite.zoom_x || 1.0).to_f
        zy = (sprite.zoom_y || 1.0).to_f
        zx = 1.0 if zx <= 0.0
        zy = 1.0 if zy <= 0.0

        # 原版 Sprite_Battler (027.rb): ox = full_bitmap.width / 2 (= 2*fw), oy = height
        left = v_ox + sprite.x - sprite.ox * zx
        top  = v_oy + sprite.y - sprite.oy * zy
        w    = fw * zx
        h    = fh * zy
        @frame_rect = [left.round, top.round, w.round, h.round]

        meta = BattleAlphaCache.get(enemy.battler_name, enemy.battler_hue, bmp,
                                    (bmp && fw > 0) ? [bmp.width / fw, 1].max : 4)
        fb = meta && meta[:frames][@frame_index]
        ub = meta && meta[:union]
        @alpha_mask = meta && meta[:masks][@frame_index]
        @has_visible_pixels = !ub.nil?

        map_box = lambda do |box|
          return @frame_rect unless box
          bx, by, bw, bh = box
          mx = @mirror ? (fw - bx - bw) : bx
          [(left + mx * zx).round, (top + by * zy).round, [bw * zx, 1].max.round, [bh * zy, 1].max.round]
        end

        @visible_rect = fb ? map_box.call(fb) : @frame_rect
        @stable_rect  = ub ? map_box.call(ub) : @frame_rect
        @zx = zx; @zy = zy; @left = left; @top = top; @fw = fw; @fh = fh

        sx, sy, sw, sh = @stable_rect
        @head_anchor = [(sx + sw * 0.5).round, sy.round]
        @body_center = [(sx + sw * 0.5).round, (sy + sh * 0.48).round]
        @foot_anchor = [(sx + sw * 0.5).round, (sy + sh).round]
        @draw_order  = [vp_z, sprite.z.to_i, enemy.screen_y.to_i, -@sprite_index]
      end

      def selectable?
        @enemy && @enemy.exist? && !@enemy.hidden && @sprite && !@sprite.disposed? && @sprite.visible && @sprite.opacity > 0 && @has_visible_pixels
      end

      def db_point
        [@enemy.screen_x.to_i, @enemy.screen_y.to_i]
      end

      def sprite_origin
        vp = @sprite.viewport
        v_ox = vp ? (vp.rect.x - vp.ox) : 0
        v_oy = vp ? (vp.rect.y - vp.oy) : 0
        [(v_ox + @sprite.x).round, (v_oy + @sprite.y).round]
      end

      # 精确 Alpha 像素掩码点击测试（透明边缘绝不抢占点击）
      def hit_pixel?(mx, my)
        return false unless selectable?
        return false unless mx.between?(@frame_rect[0], @frame_rect[0] + @frame_rect[2]) &&
                            my.between?(@frame_rect[1], @frame_rect[1] + @frame_rect[3])
        if @alpha_mask
          lx = ((mx - @left) / @zx).floor
          ly = ((my - @top) / @zy).floor
          lx = @fw - 1 - lx if @mirror
          return false if lx < 0 || ly < 0 || lx >= @fw || ly >= @fh
          c = lx / BattleAlphaCache::CELL
          r = ly / BattleAlphaCache::CELL
          cols = @alpha_mask[:cols]
          rows = @alpha_mask[:rows]
          # 容忍 1 格 4px 软边点击，提高操作手感同时避开大块透明区
          bits = @alpha_mask[:bits]
          return true if r < rows && c < cols && bits[r * cols + c]
          return [[-1, 0], [1, 0], [0, -1], [0, 1]].any? do |dc, dr|
            nc = c + dc; nr = r + dr
            nc >= 0 && nr >= 0 && nc < cols && nr < rows && bits[nr * cols + nc]
          end
        end
        vx, vy, vw, vh = @visible_rect
        mx.between?(vx, vx + vw) && my.between?(vy, vy + vh)
      end
    end

    module BattleSpatial
      @bar_rects = {}
      @last_target_enemy_idx = nil

      class << self
        attr_accessor :last_target_enemy_idx

        def register_bar_rect(enemy, rect)
          @bar_rects[enemy] = rect
        end

        def clear_bar_rects
          @bar_rects.clear
        end

        def bar_rect_for(enemy)
          @bar_rects[enemy]
        end

        # 返回按 troop_index 排序的当前有效敌人视图列表
        def views(spriteset, include_hidden: false)
          return [] unless spriteset
          es = spriteset.instance_variable_get(:@enemy_sprites)
          return [] unless es.is_a?(Array)
          out = []
          es.each_with_index do |sp, si|
            next unless sp && !sp.disposed? && sp.bitmap && !sp.bitmap.disposed?
            b = sp.battler
            next unless b && b.is_a?(Game_Enemy)
            unless include_hidden
              next unless sp.visible && sp.opacity > 0 && b.exist? && !b.hidden && b.hp > 0 && b.maxhp > 0
            end
            out << BattleEntityView.new(b, sp, si)
          end
          out.sort_by { |v| v.troop_index }
        end

        # 精确鼠标命中：优先检测血条点击，其次按从前到后绘制顺序检测实体非透明像素
        def pick_at_mouse(spriteset, mx, my)
          vlist = views(spriteset).select(&:selectable?)
          return nil if vlist.empty?

          # 1. 点击血条直接选中对应敌人
          vlist.reverse_each do |v|
            br = @bar_rects[v.enemy]
            next unless br
            if mx.between?(br[0], br[0] + br[2]) && my.between?(br[1], br[1] + br[3])
              return [v, :bar]
            end
          end

          # 2. 按 draw_order 降序（最前面渲染者优先）进行 Alpha 像素命中测试
          front_first = vlist.sort_by { |v| v.draw_order }.reverse
          front_first.each do |v|
            return [v, :pixel] if v.hit_pixel?(mx, my)
          end
          nil
        end

        # 返回当前鼠标位置命中的所有重叠可选敌人（供滚轮切换）
        def all_at_mouse(spriteset, mx, my)
          vlist = views(spriteset).select(&:selectable?)
          vlist.sort_by { |v| v.draw_order }.reverse.select do |v|
            br = @bar_rects[v.enemy]
            (br && mx.between?(br[0], br[0] + br[2]) && my.between?(br[1], br[1] + br[3])) || v.hit_pixel?(mx, my)
          end
        end

        # 空间方向键盘导航：按屏幕 body_center 投影、夹角与距离择优，无目标则一致回绕
        def next_in_direction(spriteset, cur_troop_index, dir)
          cands = views(spriteset).select(&:selectable?)
          return nil if cands.empty?
          return cands.first.troop_index if cands.size == 1

          cur = cands.find { |v| v.troop_index == cur_troop_index } || cands.first
          dx, dy = case dir
                   when :left  then [-1.0, 0.0]
                   when :right then [1.0, 0.0]
                   when :up    then [0.0, -1.0]
                   when :down  then [0.0, 1.0]
                   else [1.0, 0.0]
                   end

          cx, cy = cur.body_center
          best = nil
          best_score = Float::INFINITY
          cands.each do |v|
            next if v.troop_index == cur.troop_index
            vx = v.body_center[0] - cx
            vy = v.body_center[1] - cy
            proj = vx * dx + vy * dy
            next if proj <= 2.0
            perp = (vx * dy - vy * dx).abs
            # 锥角惩罚 + 距离权重
            score = proj + perp * 2.2
            if score < best_score
              best_score = score
              best = v
            end
          end
          return best.troop_index if best

          # 一致回绕：左右按屏幕 X，上下按屏幕 Y
          ordered = if dir == :left || dir == :right
                      cands.sort_by { |v| [v.body_center[0], v.body_center[1], v.troop_index] }
                    else
                      cands.sort_by { |v| [v.body_center[1], v.body_center[0], v.troop_index] }
                    end
          ci = ordered.index { |v| v.troop_index == cur.troop_index } || 0
          step = (dir == :left || dir == :up) ? -1 : 1
          ordered[(ci + step) % ordered.size].troop_index
        end
      end
    end

    # 可开关的战斗坐标调试图层（默认 OFF，正式版关闭）
    class BattleDebugOverlay
      def initialize
        @sp = Sprite.new
        @sp.z = 32000
        @sp.bitmap = Bitmap.new(640, 480)
        @sp.visible = false
      end

      def dispose
        return unless @sp && !@sp.disposed?
        @sp.bitmap.dispose if @sp.bitmap && !@sp.bitmap.disposed?
        @sp.dispose
        @sp = nil
      end

      def update(spriteset, focused_enemy)
        return unless @sp && !@sp.disposed?
        unless BattleDebug.enabled?
          @sp.visible = false
          return
        end
        b = @sp.bitmap
        b.clear
        b.font.name = defined?(RB) ? RB.font : 'LXGW WenKai'
        b.font.size = 11

        draw_rect = lambda do |r, col|
          return unless r
          x, y, w, h = r
          b.fill_rect(x, y, w, 1, col)
          b.fill_rect(x, y + h - 1, w, 1, col)
          b.fill_rect(x, y, 1, h, col)
          b.fill_rect(x + w - 1, y, 1, h, col)
        end
        draw_cross = lambda do |pt, col|
          return unless pt
          x, y = pt
          b.fill_rect(x - 4, y, 9, 1, col)
          b.fill_rect(x, y - 4, 1, 9, col)
        end

        views = BattleSpatial.views(spriteset)
        views.each do |v|
          is_f = focused_enemy && v.enemy.equal?(focused_enemy)
          draw_rect.call(v.frame_rect, Color.new(120, 180, 255, 130))      # 蓝：当前帧矩形
          draw_rect.call(v.visible_rect, Color.new(60, 255, 140, 210))     # 绿：非透明像素 bbox
          draw_rect.call(v.stable_rect, Color.new(255, 220, 70, 175))      # 黄：4 帧稳定 bbox
          br = BattleSpatial.bar_rect_for(v.enemy)
          draw_rect.call(br, Color.new(255, 140, 0, 230)) if br            # 橙：血条矩形
          draw_cross.call(v.db_point, Color.new(255, 60, 60, 255))         # 红：DB 原始坐标
          draw_cross.call(v.sprite_origin, Color.new(255, 0, 255, 255))    # 紫：Sprite 原点
          draw_cross.call(v.head_anchor, Color.new(0, 255, 255, 255))      # 青：头顶锚点
          draw_cross.call(v.body_center, Color.new(255, 255, 255, 255))    # 白：身体中心

          lbl = "E#{v.troop_index}/S#{v.sprite_index}#{is_f ? ' *SEL*' : ''}"
          lx = v.stable_rect[0].clamp(4, 560)
          ly = (v.stable_rect[1] + 2).clamp(4, 460)
          b.fill_rect(lx, ly, 86, 13, Color.new(0, 0, 0, 190))
          b.font.color = is_f ? Color.new(255, 230, 80) : Color.new(190, 255, 210)
          b.draw_text(lx + 2, ly, 84, 13, lbl)
        end

        @sp.visible = true
      end
    end
  end
end
