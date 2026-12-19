# frozen_string_literal: true
# 《雨血：死镇 Remastered》v0.3.1 原创透明水墨美术素材缓存与头像羽化器
module RB
  module UI
    module Assets
      @cache = {}
      @portrait_cache = {}
      @portrait_order = []
      @mask_rows = nil

      def self.get(rel_path)
        bmp = @cache[rel_path]
        return bmp if bmp && !bmp.disposed?
        full = "Graphics/UI/#{rel_path}"
        return nil unless FileTest.exist?(full)
        bmp = Bitmap.new(full)
        @cache[rel_path] = bmp
        bmp
      rescue StandardError
        nil
      end

      def self.blit_fit(dst, dx, dy, dw, dh, rel_path, opacity = 255)
        src = get(rel_path)
        return false unless src && !src.disposed? && dw > 0 && dh > 0
        dst.stretch_blt(Rect.new(dx, dy, dw, dh), src, Rect.new(0, 0, src.width, src.height), opacity)
        true
      end

      # 对人物头像应用外缘水墨渐隐羽化，消除生硬矩形套框（支持 2× 真高分位图与小型 LRU 缓存）
      def self.masked_portrait(src_path, w, h, crop_rect: nil)
        return nil unless src_path && FileTest.exist?(src_path)
        s = defined?(RB::UI::HiRes) ? RB::UI::HiRes.scale : 1
        c_key = crop_rect ? [crop_rect.x, crop_rect.y, crop_rect.width, crop_rect.height] : nil
        key = [src_path, w, h, c_key, s]
        cached = @portrait_cache[key]
        return cached if cached && !cached.disposed?

        raw = Bitmap.new(src_path)
        out = defined?(RB::UI::HiRes) ? RB::UI::HiRes.bitmap(w, h) : Bitmap.new(w, h)
        target = out.respond_to?(:rb_hires_backing) && out.rb_hires_backing ? out.rb_hires_backing : out
        pw, ph = target.width, target.height
        begin
          sr = crop_rect || (raw.width > 20 && raw.height > 20 ? Rect.new(1, 1, raw.width - 2, raw.height - 2) : Rect.new(0, 0, raw.width, raw.height))
          target.stretch_blt(Rect.new(0, 0, pw, ph), raw, sr)
        ensure
          raw.dispose
        end

        dst = (target.respond_to?(:hires) && target.hires && !target.hires.disposed?) ? target.hires : target
        if dst.respond_to?(:raw_data) && dst.respond_to?(:raw_data=)
          dw, dh = dst.width, dst.height
          raw_dst = dst.raw_data
          if raw_dst && raw_dst.bytesize == dw * dh * 4
            buf = raw_dst.dup
            scale = dw.to_f / [w, 1].max
            row_stride = dw * 4
            mask = get("frames/portrait_ink_mask.png")
            mask_src = (mask && !mask.disposed? && mask.respond_to?(:hires) && mask.hires && !mask.hires.disposed?) ? mask.hires : mask
            raw_mask = (mask_src && !mask_src.disposed? && mask_src.respond_to?(:raw_data)) ? mask_src.raw_data : nil
            if raw_mask && raw_mask.bytesize == mask_src.width * mask_src.height * 4
              # 仅在外围 10%（上限 14%）区域做柔和边缘羽化，最外 3px 自然淡出消除硬矩形框，五官发梢保持锐利
              mw, mh = mask_src.width, mask_src.height
              mask_stride = mw * 4
              ex = [[dw * 0.10, (5 * scale).round].max.to_i, [dw / 7, (14 * scale).round].min].min
              ey = [[dh * 0.10, (5 * scale).round].max.to_i, [dh / 7, (14 * scale).round].min].min
              edge_ring = [(3 * scale).round, 2].max
              dw.times do |x|
                mx = (x * mw / dw).clamp(0, mw - 1)
                edge_x = x < ex || x >= dw - ex
                dist_x = [x, dw - 1 - x].min
                x_off = x * 4 + 3
                mx_off = mx * 4 + 3
                dh.times do |y|
                  dist_y = [y, dh - 1 - y].min
                  next unless edge_x || y < ey || y >= dh - ey
                  idx = y * row_stride + x_off
                  pa = buf.getbyte(idx)
                  next if pa == 0
                  my = (y * mh / dh).clamp(0, mh - 1)
                  ma = raw_mask.getbyte(my * mask_stride + mx_off)
                  d_edge = [dist_x, dist_y].min
                  eff_ma = if d_edge < edge_ring
                             (ma * (d_edge + 1) / (edge_ring + 1.0)).round
                           else
                             [ma, 110].max
                           end
                  next if eff_ma >= 250
                  buf.setbyte(idx, (pa * eff_ma / 255).to_i)
                end
              end
            else
              # 无外部遮罩时的优雅外缘渐隐兜底（纯 CPU raw_data，杜绝 GPU 回读泄漏）
              rings = [(4 * scale).round, 2].max.clamp(1, [dw / 2, dh / 2].min)
              rings.times do |ring|
                a_scale = (ring + 1).to_f / (rings + 1)
                xl = ring * 4 + 3
                xr = (dw - 1 - ring) * 4 + 3
                dh.times do |ry|
                  row = ry * row_stride
                  al = buf.getbyte(row + xl)
                  buf.setbyte(row + xl, (al * a_scale).to_i) if al > 0
                  ar = buf.getbyte(row + xr)
                  buf.setbyte(row + xr, (ar * a_scale).to_i) if ar > 0
                end
                rt = ring * row_stride
                rb = (dh - 1 - ring) * row_stride
                (rings...(dw - rings)).each do |rx|
                  xo = rx * 4 + 3
                  at = buf.getbyte(rt + xo)
                  buf.setbyte(rt + xo, (at * a_scale).to_i) if at > 0
                  ab = buf.getbyte(rb + xo)
                  buf.setbyte(rb + xo, (ab * a_scale).to_i) if ab > 0
                end
              end
            end
            dst.raw_data = buf
          end
        end

        if @portrait_order.size >= 16
          old_k = @portrait_order.shift
          old_b = @portrait_cache.delete(old_k)
          old_b.dispose if old_b && !old_b.disposed?
        end
        @portrait_cache[key] = out
        @portrait_order << key
        out
      rescue StandardError
        nil
      end

      def self.dispose_all
        @cache.each_value { |b| b.dispose if b && !b.disposed? }
        @cache.clear
        @portrait_cache.each_value { |b| b.dispose if b && !b.disposed? }
        @portrait_cache.clear
        @portrait_order.clear
      end
    end

    def self.map_infos
      @map_infos ||= begin
        load_data("Data/MapInfos.rxdata")
      rescue StandardError
        {}
      end
    end

    def self.map_name(map_id)
      info = map_infos[map_id]
      name = info ? info.name.to_s.strip : ""
      name.empty? ? "死镇 · 第#{map_id}境" : name
    end

    def self.playtime_str
      sec = Graphics.frame_count / [Graphics.frame_rate, 1].max
      format("%02d:%02d:%02d", sec / 3600, (sec / 60) % 60, sec % 60)
    end

    def self.actor_portrait_path(actor)
      return nil unless actor
      [
        "Graphics/HD/portraits/#{actor.id}_4x.png",
        "Graphics/Heads/#{actor.id}.png",
        "Graphics/Battlers/#{actor.name}_head.png",
        "Graphics/Battlers/#{actor.name}_Head.png"
      ].find { |p| FileTest.exist?(p) }
    end
  end
end
