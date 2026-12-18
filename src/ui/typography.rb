# frozen_string_literal: true
# 《雨血：死镇 Remastered》v0.3.1 多字体层级排版与自动换行器
# 严格分离：题字(STXingkai) / 二级(KaiTi, STFangsong) / 正文(STSong, KaiTi) / 数字(SimHei)
module RB
  module UI
    module Type
      TITLE_LG = 28
      TITLE    = 21
      BODY     = 18
      UI       = 16
      SUB      = 14
      MICRO    = 12

      NO_HEAD_PUNCT = "、。，．！？；：」』）】》…—".freeze

      @role_cache = {}

      def self.clear_cache
        @role_cache.clear
      end

      def self.pick_font(candidates, fallback)
        candidates.each do |name|
          return name if Font.exist?(name)
        end
        fallback
      end

      def self.font_name(role = :body)
        base = defined?(RB) && RB.respond_to?(:font) ? RB.font : "SimHei"
        hei_pref = defined?(RB) && RB.respond_to?(:setting) && RB.setting("Font", "kaiti") == "hei"
        key = [role, hei_pref, base]
        return @role_cache[key] if @role_cache.key?(key)

        chosen = case role
                 when :inscription
                   pick_font(%w[STXingkai KaiTi], base)
                 when :heading
                   hei_pref ? pick_font(%w[SimHei KaiTi], base) : pick_font(%w[KaiTi STFangsong], base)
                 when :archive
                   pick_font(%w[STFangsong STSong KaiTi], base)
                 when :body
                   hei_pref ? pick_font(%w[SimHei STSong], base) : pick_font(%w[STSong KaiTi], base)
                 when :dialogue
                   hei_pref ? pick_font(%w[SimHei KaiTi], base) : pick_font(%w[KaiTi STSong], base)
                 when :ui
                   hei_pref ? pick_font(%w[SimHei KaiTi], base) : pick_font(%w[KaiTi STSong], base)
                 when :num
                   pick_font(%w[SimHei STSong], base)
                 else
                   base
                 end
        @role_cache[key] = chosen
      end

      def self.effective_size(size, role)
        return size if role == :num || role == :inscription
        if defined?(RB) && RB.respond_to?(:setting) && RB.setting("FontSize", "standard") == "large"
          [(size * 1.08).round, size + 2].min
        else
          size
        end
      end

      def self.apply(bmp, size: UI, color: Theme::PAPER_WHITE, bold: false, role: :ui)
        bmp.font.name = font_name(role)
        bmp.font.size = effective_size(size, role)
        bmp.font.color = color
        bmp.font.bold = bold
        bmp.font.italic = false
      end

      # 使用 Rect 参数签名绘制文本与 1px 物理墨影，支持可选自动折行 (wrap: true)
      def self.draw(bmp, x, y, w, h, str, align = 0, size: UI, color: Theme::PAPER_WHITE,
                    bold: false, shadow: true, role: :ui, wrap: false)
        return if str.nil? || w <= 0 || h <= 0
        s_txt = str.to_s
        return if s_txt.empty?
        eff = effective_size(size, role)
        hi = bmp.respond_to?(:rb_hires_backing) ? bmp.rb_hires_backing : nil
        s = hi ? bmp.rb_ui_scale : 1

        if wrap
          lines = self.wrap(bmp, str.to_s.gsub(/\\[Cc]\[\d+\]/, ""), w, size: eff, role: role)
          lh = eff + 5
          cy = y
          lines.each do |ln|
            break if cy + eff > y + h + 2
            apply(bmp, size: size, color: color, bold: bold, role: role)
            if hi
              bmp.rb_sync_hires_font(hi, s)
              if shadow
                hi.font.color = Theme::SHADOW
                hi.draw_text(Rect.new((x * s).round + 1, (cy * s).round + 1, (w * s).round, (lh * s).round), ln, align)
                hi.font.color = color
              end
              hi.draw_text(Rect.new((x * s).round, (cy * s).round, (w * s).round, (lh * s).round), ln, align)
            else
              if shadow
                bmp.font.color = Theme::SHADOW
                bmp.draw_text(Rect.new(x + 1, cy + 1, w, lh), ln, align)
                bmp.font.color = color
              end
              bmp.draw_text(Rect.new(x, cy, w, lh), ln, align)
            end
            cy += lh
          end
          return
        end

        apply(bmp, size: size, color: color, bold: bold, role: role)
        s_txt = str.to_s
        if hi
          bmp.rb_sync_hires_font(hi, s)
          if shadow
            hi.font.color = Theme::SHADOW
            hi.draw_text(Rect.new((x * s).round + 1, (y * s).round + 1, (w * s).round, (h * s).round), s_txt, align)
            hi.font.color = color
          end
          hi.draw_text(Rect.new((x * s).round, (y * s).round, (w * s).round, (h * s).round), s_txt, align)
        else
          if shadow
            bmp.font.color = Theme::SHADOW
            bmp.draw_text(Rect.new(x + 1, y + 1, w, h), s_txt, align)
            bmp.font.color = color
          end
          bmp.draw_text(Rect.new(x, y, w, h), s_txt, align)
        end
      end

      def self.measure(bmp, str, size: UI, bold: false, role: :ui)
        apply(bmp, size: size, color: Theme::PAPER_WHITE, bold: bold, role: role)
        bmp.text_size(str.to_s)
      end

      # 按像素宽度将含控制符的文本自动换行，并跨行延续 \C[n] 状态
      def self.wrap(bmp, raw_text, max_w, size: BODY, role: :dialogue)
        return [] if raw_text.nil? || raw_text.empty?
        apply(bmp, size: size, color: Theme::PAPER_WHITE, role: role)
        cw = {}
        out = []
        active_color = nil
        paragraphs = raw_text.to_s.split("\n", -1)
        paragraphs.pop if paragraphs.size > 1 && paragraphs.last.empty?
        paragraphs.each do |para|
          if para.empty?
            out << ""
            next
          end
          cur = active_color ? "\\C[#{active_color}]" : +""
          w = 0
          i = 0
          chars = para.chars
          while i < chars.length
            ch = chars[i]
            if ch == "\\" && i + 1 < chars.length
              nxt = chars[i + 1]
              if (nxt == "c" || nxt == "C") && para[i..-1] =~ /\A\\[Cc]\[(\d+)\]/
                tok = $&
                active_color = $1.to_i
                cur << tok
                i += tok.length
                next
              elsif (nxt == "g" || nxt == "G")
                cur << "\\#{nxt}"
                i += 2
                next
              elsif nxt == "\\"
                kw = (cw["\\"] ||= bmp.text_size("\\").width)
                if w > 0 && w + kw > max_w
                  out << cur
                  cur = active_color ? "\\C[#{active_color}]\\\\" : +"\\\\"
                  w = kw
                else
                  cur << "\\\\"
                  w += kw
                end
                i += 2
                next
              end
            end
            kw = (cw[ch] ||= bmp.text_size(ch).width)
            if w > 0 && w + kw > max_w && !NO_HEAD_PUNCT.include?(ch)
              out << cur
              cur = active_color ? "\\C[#{active_color}]#{ch}" : ch.dup
              w = kw
            else
              cur << ch
              w += kw
            end
            i += 1
          end
          out << cur
        end
        out
      end
    end
  end
end
