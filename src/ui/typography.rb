# frozen_string_literal: true
# 《雨血：死镇 Remastered》统一字体排版与自动换行器
module RB
  module UI
    module Type
      TITLE_LG = 24
      TITLE    = 20
      BODY     = 19
      UI       = 16
      SUB      = 14
      MICRO    = 12

      NO_HEAD_PUNCT = "、。，．！？；：」』）】》…—".freeze

      def self.font_name
        defined?(RB) && RB.respond_to?(:font) ? RB.font : "SimHei"
      end

      def self.apply(bmp, size: UI, color: Theme::PAPER_WHITE, bold: false)
        bmp.font.name = font_name
        bmp.font.size = size
        bmp.font.color = color
        bmp.font.bold = bold
        bmp.font.italic = false
      end

      # 使用 Rect 参数签名绘制文本与 1px 墨影，避免污染 5 参数字符测试钩子
      def self.draw(bmp, x, y, w, h, str, align = 0, size: UI, color: Theme::PAPER_WHITE, bold: false, shadow: true)
        return if str.nil? || str.empty? || w <= 0 || h <= 0
        apply(bmp, size: size, color: color, bold: bold)
        s = str.to_s
        if shadow
          bmp.font.color = Theme::SHADOW
          bmp.draw_text(Rect.new(x + 1, y + 1, w, h), s, align)
          bmp.font.color = color
        end
        bmp.draw_text(Rect.new(x, y, w, h), s, align)
      end

      def self.measure(bmp, str, size: UI, bold: false)
        apply(bmp, size: size, color: Theme::PAPER_WHITE, bold: bold)
        bmp.text_size(str.to_s)
      end

      # 按像素宽度将含控制符的文本自动换行，并跨行延续 \C[n] 状态
      def self.wrap(bmp, raw_text, max_w, size: BODY)
        return [] if raw_text.nil? || raw_text.empty?
        apply(bmp, size: size, color: Theme::PAPER_WHITE)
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
