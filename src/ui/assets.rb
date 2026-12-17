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

      # 对人物头像应用外缘水墨渐隐羽化，消除生硬矩形套框（带小型 LRU 缓存）
      def self.masked_portrait(src_path, w, h, crop_rect: nil)
        return nil unless src_path && FileTest.exist?(src_path)
        c_key = crop_rect ? [crop_rect.x, crop_rect.y, crop_rect.width, crop_rect.height] : nil
        key = [src_path, w, h, c_key]
        cached = @portrait_cache[key]
        return cached if cached && !cached.disposed?

        raw = Bitmap.new(src_path)
        out = Bitmap.new(w, h)
        begin
          sr = crop_rect || (raw.width > 12 && raw.height > 12 ? Rect.new(2, 2, raw.width - 4, raw.height - 4) : Rect.new(0, 0, raw.width, raw.height))
          out.stretch_blt(Rect.new(0, 0, w, h), raw, sr)
        ensure
          raw.dispose
        end

        mask = get("frames/portrait_ink_mask.png")
        if mask && !mask.disposed?
          # 在目标尺寸上按外围 18% 区域混合 mask 透明通道，保持面部中心区域完全锐利
          mw, mh = mask.width, mask.height
          ex = [w * 0.18, 12].max.to_i
          ey = [h * 0.18, 14].max.to_i
          w.times do |x|
            mx = (x * mw / w).clamp(0, mw - 1)
            edge_x = x < ex || x >= w - ex
            h.times do |y|
              next unless edge_x || y < ey || y >= h - ey
              my = (y * mh / h).clamp(0, mh - 1)
              ma = mask.get_pixel(mx, my).alpha
              next if ma >= 250
              px = out.get_pixel(x, y)
              next if px.alpha == 0
              na = (px.alpha * ma / 255).to_i
              out.set_pixel(x, y, Color.new(px.red, px.green, px.blue, na))
            end
          end
        else
          # 无外部遮罩时的优雅外缘渐隐兜底
          4.times do |ring|
            a_scale = (ring + 1) * 0.2
            [ring, w - 1 - ring].each do |rx|
              h.times do |ry|
                px = out.get_pixel(rx, ry)
                out.set_pixel(rx, ry, Color.new(px.red, px.green, px.blue, (px.alpha * a_scale).to_i))
              end
            end
            [ring, h - 1 - ring].each do |ry|
              w.times do |rx|
                px = out.get_pixel(rx, ry)
                out.set_pixel(rx, ry, Color.new(px.red, px.green, px.blue, (px.alpha * a_scale).to_i))
              end
            end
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
