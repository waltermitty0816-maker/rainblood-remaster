# frozen_string_literal: true
# 《雨血：死镇 Remastered》v0.4.2 统一排版与中文智能断行引擎
# 全游戏（除原画《雨血之死镇》题字）统一使用标准比例霞鹜文楷 (LXGW WenKai, SIL OFL-1.1)：
#   Regular: 正文 / 对白 / 说明 / 提示 / 常规数字
#   Medium:  标题 / 小标题 / 伤害数字 / 重点强调（同字体族字重分层，绝不混用楷/宋/黑/行书）
module RB
  module UI
    module Type
      # 640×480 逻辑基准字号层级
      TITLE_LG = 26
      TITLE    = 22
      BODY     = 17
      DIALOGUE = 18
      UI       = 16
      SUB      = 14
      CAPTION  = 14
      MICRO    = 12

      # CJK 避头/避尾标点禁则
      NO_HEAD_PUNCT = "、。，．！？；：」』）】》”’…—·.,!?;:)]}".freeze
      NO_TAIL_PUNCT = "（「『【《“‘([{".freeze
      TERM_PUNCT    = "。！？!?…”』】》".freeze

      # 尽量不从中间拆开的常用角色名与术语
      PROTECTED_TERMS = %w[
        年纪相近 那个人 景炀轩 雷当 左殇 黑伤 冥使 庞镇 玉儿 毒心之术 死镇
        锯者 力者 影之境 魔煞 蛇屋 药房 鬼差 丙级鬼差 血战 雨夜 杀气
        黑羚飞萤 黑之心 组织 冥主
      ].freeze

      @role_cache = {}
      @last_font_size = nil

      def self.clear_cache
        @role_cache.clear
        @last_font_size = nil
      end

      def self.font_size_mode
        raw = defined?(RB) && RB.respond_to?(:setting) ? RB.setting("FontSize", "standard").to_s.downcase : "standard"
        case raw
        when "small" then "small"
        when "large" then "large"
        else "standard"
        end
      end

      def self.size_scale
        case font_size_mode
        when "small" then 0.90
        when "large" then 1.11
        else 1.0
        end
      end

      # 统一角色 -> 同字体族权重解析
      def self.font_name(role = :body)
        reg = defined?(RB) && RB.respond_to?(:font) ? RB.font : "LXGW WenKai"
        med = defined?(RB) && RB.respond_to?(:font_medium) ? RB.font_medium : reg
        key = [role, reg, med]
        return @role_cache[key] if @role_cache.key?(key)

        chosen = case role
                 when :title, :inscription, :heading, :damage
                   med
                 else
                   reg
                 end
        @role_cache[key] = chosen
      end

      def self.role_bold?(role)
        # LXGW WenKai Medium 本身字重适中，避免 FreeType 伪粗体发糊
        false
      end

      def self.effective_size(size, role = :body)
        return size.to_i if role == :number || role == :num
        sc = size_scale
        return size.to_i if (sc - 1.0).abs < 0.01
        [(size * sc).round, 11].max
      end

      # 语义化样式入口（共享 LXGW WenKai 字体族）
      def self.style(name)
        case name
        when :title, :inscription then { role: :title, size: TITLE_LG }
        when :heading             then { role: :heading, size: TITLE }
        when :dialogue            then { role: :dialogue, size: DIALOGUE }
        when :body                then { role: :body, size: BODY }
        when :caption, :label     then { role: :caption, size: CAPTION }
        when :number, :num        then { role: :number, size: UI }
        when :damage              then { role: :damage, size: 24 }
        when :hint, :micro        then { role: :hint, size: CAPTION }
        else { role: :body, size: UI }
        end
      end

      def self.apply(bmp, size: UI, color: Theme::PAPER_WHITE, bold: nil, role: :ui)
        bmp.font.name = font_name(role)
        bmp.font.size = effective_size(size, role)
        bmp.font.color = color
        bmp.font.bold = bold.nil? ? role_bold?(role) : bold
        bmp.font.italic = false
      end

      # 轻量克制墨影，保留霞鹜文楷利落笔锋（不使用重黑描边）
      def self.draw(bmp, x, y, w, h, str, align = 0, size: UI, color: Theme::PAPER_WHITE,
                    bold: nil, shadow: true, role: :ui, wrap: false)
        return if str.nil? || w <= 0 || h <= 0
        s_txt = str.to_s
        return if s_txt.empty?
        eff = effective_size(size, role)
        hi = bmp.respond_to?(:rb_hires_backing) ? bmp.rb_hires_backing : nil
        s = hi ? bmp.rb_ui_scale : 1
        sh_col = Theme.with_alpha(Theme::INK_DEEP, 155)

        if wrap
          lines = self.wrap(bmp, s_txt.gsub(/\\[Cc]\[\d+\]/, ""), w, size: size, role: role, balance: true)
          lh = eff + 5
          cy = y
          lines.each do |ln|
            break if cy + eff > y + h + 2
            apply(bmp, size: size, color: color, bold: bold, role: role)
            if hi
              bmp.rb_sync_hires_font(hi, s)
              if shadow
                hi.font.color = sh_col
                hi.draw_text(Rect.new((x * s).round + 1, (cy * s).round + 1, (w * s).round, (lh * s).round), ln, align)
                hi.font.color = color
              end
              hi.draw_text(Rect.new((x * s).round, (cy * s).round, (w * s).round, (lh * s).round), ln, align)
            else
              if shadow
                bmp.font.color = sh_col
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
        if hi
          bmp.rb_sync_hires_font(hi, s)
          if shadow
            hi.font.color = sh_col
            hi.draw_text(Rect.new((x * s).round + 1, (y * s).round + 1, (w * s).round, (h * s).round), s_txt, align)
            hi.font.color = color
          end
          hi.draw_text(Rect.new((x * s).round, (y * s).round, (w * s).round, (h * s).round), s_txt, align)
        else
          if shadow
            bmp.font.color = sh_col
            bmp.draw_text(Rect.new(x + 1, y + 1, w, h), s_txt, align)
            bmp.font.color = color
          end
          bmp.draw_text(Rect.new(x, y, w, h), s_txt, align)
        end
      end

      def self.measure(bmp, str, size: UI, bold: nil, role: :ui)
        apply(bmp, size: size, color: Theme::PAPER_WHITE, bold: bold, role: role)
        bmp.text_size(str.to_s)
      end

      # 识别并重排原版旧固定窗口的强行手动断行，保留具有叙事意义的空行与停顿
      # 严格保证：绝不删改任何可见字符与 \C[n]/\G 控制符
      def self.reflow_paragraphs(raw_text)
        return [] if raw_text.nil? || raw_text.empty?
        lines = raw_text.to_s.gsub("\r\n", "\n").gsub("\r", "\n").split("\n", -1)
        lines.pop while lines.size > 1 && lines.last.empty?
        return [] if lines.empty?

        paras = []
        buf = nil
        lines.each do |ln|
          plain = ln.gsub(/\\[Cc]\[\d+\]|\\[Gg]/, "")
          if plain.strip.empty?
            paras << buf if buf
            buf = nil
            paras << ""
            next
          end
          if buf.nil?
            buf = ln.dup
          else
            prev_plain = buf.gsub(/\\[Cc]\[\d+\]|\\[Gg]/, "").rstrip
            cur_plain = plain.lstrip
            # 以下情形保留原换行（叙事停顿 / 破折号分段 / 冒号台词 / 明显短句结尾）
            keep_break = prev_plain.end_with?("。", "！", "？", "!", "?", "……", "—", "：", ":") &&
                         prev_plain.length <= 16
            keep_break ||= cur_plain.start_with?("——", "……", "“", "「", "【") && prev_plain.end_with?(*TERM_PUNCT.chars)
            keep_break ||= prev_plain.end_with?("”", "」", "』", "】", "》") && prev_plain.length <= 14
            if keep_break
              paras << buf
              buf = ln.dup
            else
              buf << ln
            end
          end
        end
        paras << buf if buf
        paras
      end

      # 将含 \C[n]/\G 控制符的文本拆分为排版原子（保护成对 ……/——、词组边界与控制符）
      def self.tokenize_cjk(text)
        atoms = []
        i = 0
        len = text.length
        while i < len
          ch = text[i]
          if ch == "\\" && i + 1 < len
            nxt = text[i + 1]
            if (nxt == "c" || nxt == "C") && text[i..-1] =~ /\A\\[Cc]\[(\d+)\]/
              tok = $&
              atoms << [:color, tok, $1.to_i]
              i += tok.length
              next
            elsif nxt == "g" || nxt == "G"
              atoms << [:ctrl, "\\#{nxt}"]
              i += 2
              next
            elsif nxt == "\\"
              atoms << [:text, "\\\\"]
              i += 2
              next
            end
          end
          # 成对省略号与破折号不可拆分
          if (ch == "…" && text[i + 1] == "…") || (ch == "—" && text[i + 1] == "—")
            atoms << [:text, text[i, 2]]
            i += 2
            next
          end
          atoms << [:text, ch]
          i += 1
        end
        atoms
      end

      # 统计一行中可见字符数（排除控制符）
      def self.visible_length(str)
        str.to_s.gsub(/\\[Cc]\[\d+\]|\\[Gg]/, "").gsub("\\\\", "\\").length
      end

      # 检查断点是否落在受保护词组中间（尽量避免拆开“年纪相近”、“黑伤”等）
      def self.inside_protected_term?(plain_text, char_idx)
        return false if char_idx <= 0 || char_idx >= plain_text.length
        PROTECTED_TERMS.each do |term|
          tlen = term.length
          lo = [char_idx - tlen + 1, 0].max
          hi = [char_idx, plain_text.length - tlen + 1].min
          (lo...hi).each do |pos|
            return true if plain_text[pos, tlen] == term
          end
        end
        false
      end

      # 按像素宽度智能自动换行（避头/避尾、成对符号保护、词组保护、防孤字、跨行延续 \C[n]）
      def self.wrap(bmp, raw_text, max_w, size: BODY, role: :dialogue, reflow: false, balance: false)
        return [] if raw_text.nil? || raw_text.empty?
        apply(bmp, size: size, color: Theme::PAPER_WHITE, role: role)
        cw = {}
        measure_tok = lambda do |tok|
          key = (tok == "\\\\") ? "\\" : tok
          cw[key] ||= bmp.text_size(key).width
        end

        paragraphs = if reflow
                       reflow_paragraphs(raw_text)
                     else
                       ps = raw_text.to_s.split("\n", -1)
                       ps.pop if ps.size > 1 && ps.last.empty?
                       ps
                     end

        out = []
        active_color = nil

        paragraphs.each do |para|
          if para.empty?
            out << ""
            next
          end

          atoms = tokenize_cjk(para)
          plain = +""
          atoms.each { |a| plain << (a[1] == "\\\\" ? "\\" : a[1]) if a[0] == :text }

          # 构建带字宽与纯文本索引的 token 列表
          items = []
          pidx = 0
          atoms.each do |a|
            if a[0] == :text
              tlen = (a[1] == "\\\\") ? 1 : a[1].length
              items << { kind: :text, raw: a[1], plain: (a[1] == "\\\\" ? "\\" : a[1]), w: measure_tok.call(a[1]), pidx: pidx, pend: pidx + tlen }
              pidx += tlen
            elsif a[0] == :color
              items << { kind: :color, raw: a[1], color_id: a[2], w: 0, pidx: pidx, pend: pidx }
            else
              items << { kind: :ctrl, raw: a[1], w: 0, pidx: pidx, pend: pidx }
            end
          end

          lines = []
          line_colors = []
          idx = 0
          while idx < items.size
            start_idx = idx
            w = 0
            cur_end = idx
            last_good_break = nil
            last_term_break = nil
            last_punct_break = nil
            c_state = active_color

            while idx < items.size
              it = items[idx]
              if it[:kind] != :text
                c_state = it[:color_id] if it[:kind] == :color
                idx += 1
                cur_end = idx
                next
              end
              kw = it[:w]
              if w > 0 && w + kw > max_w
                # 触发换行前检查禁则
                if NO_HEAD_PUNCT.include?(it[:plain][0])
                  # 避头：允许标点留在行尾略微超宽（仅限标点本身）
                  w += kw
                  idx += 1
                  cur_end = idx
                  next
                end
                # 选择最优断点：语义停顿标点 > 非词组内部/非避尾 > 当前位置
                break_at = idx
                if last_punct_break && last_punct_break > start_idx
                  # 若行已超过 62% 宽，优先停顿标点换行
                  pw = items[start_idx...last_punct_break].sum { |x| x[:w] }
                  break_at = last_punct_break if pw >= max_w * 0.62
                end
                if break_at == idx && last_term_break && last_term_break > start_idx
                  tw = items[start_idx...last_term_break].sum { |x| x[:w] }
                  break_at = last_term_break if tw >= max_w * 0.72
                end
                if break_at == idx && last_good_break && last_good_break > start_idx
                  break_at = last_good_break
                end
                # 避尾检查：如果前一个可见字符是左引号/左括号，回退到其前
                bt = break_at - 1
                while bt > start_idx && items[bt][:kind] != :text
                  bt -= 1
                end
                if bt > start_idx && NO_TAIL_PUNCT.include?(items[bt][:plain][-1])
                  break_at = bt
                end
                cur_end = [break_at, start_idx + 1].max
                break
              end

              w += kw
              idx += 1
              cur_end = idx

              # 记录候选断点（紧随本 token 之后）
              nxt_plain = nil
              ni = idx
              while ni < items.size && items[ni][:kind] != :text
                ni += 1
              end
              nxt_plain = items[ni][:plain] if ni < items.size
              if nxt_plain && !NO_HEAD_PUNCT.include?(nxt_plain[0]) && !NO_TAIL_PUNCT.include?(it[:plain][-1])
                last_good_break = idx
                if !inside_protected_term?(plain, it[:pend])
                  last_term_break = idx
                end
                if "，。！？；：、…—".include?(it[:plain][-1])
                  last_punct_break = idx
                end
              end
            end

            # 组装本行字符串，跨行延续 \C[n]
            seg = active_color ? "\\C[#{active_color}]" : +""
            items[start_idx...cur_end].each do |x|
              seg << x[:raw]
              active_color = x[:color_id] if x[:kind] == :color
            end
            lines << seg
            line_colors << active_color
            idx = cur_end
            # 若刚切在控制符后面且剩余全是控制符，收尾并更新 active_color
            if idx < items.size && items[idx..-1].all? { |x| x[:kind] != :text }
              items[idx..-1].each do |x|
                lines.last << x[:raw]
                active_color = x[:color_id] if x[:kind] == :color
              end
              break
            end
          end

          # 防孤字平衡：如果最后一行可见字符 ≤ 2 且前一行较长，从前一行借 1–2 个字下来（尊重禁则）
          if balance && lines.size >= 2
            last_v = visible_length(lines[-1])
            prev_v = visible_length(lines[-2])
            if last_v <= 2 && prev_v >= 6
              prev_atoms = tokenize_cjk(lines[-2])
              # 去掉前导自动补的 \C[n] 后寻找可借尾字
              cut = prev_atoms.size - 1
              borrowed = []
              steps = 0
              # CR-07：借出原子时立即递减 cut，保证 prev_atoms[0..cut] 与 borrowed 严格无交集完备划分
              while cut > 2 && steps < 2
                a = prev_atoms[cut]
                if a[0] == :text
                  break if NO_TAIL_PUNCT.include?(a[1][-1])
                  break if NO_HEAD_PUNCT.include?(a[1][0]) && steps == 0
                  borrowed.unshift(a)
                  cut -= 1
                  steps += 1
                  # 避免把前一行尾标点留作新行头
                  prev_t = prev_atoms[0..cut].reverse.find { |x| x[0] == :text }
                  break if prev_t && !NO_TAIL_PUNCT.include?(prev_t[1][-1]) && steps >= 2
                else
                  borrowed.unshift(a)
                  cut -= 1
                end
              end
              if steps > 0 && cut >= 2
                new_prev = prev_atoms[0..cut].map { |x| x[1] }.join
                # 禁则校验：借完后前一行末尾不能是左引号/左括号，末行开头不能是避头标点
                p_last_txt = prev_atoms[0..cut].reverse.find { |x| x[0] == :text }
                b_first_txt = borrowed.find { |x| x[0] == :text }
                if p_last_txt && b_first_txt &&
                   !NO_TAIL_PUNCT.include?(p_last_txt[1][-1]) &&
                   !NO_HEAD_PUNCT.include?(b_first_txt[1][0])
                  p_col = nil
                  prev_atoms[0..cut].each { |x| p_col = x[2] if x[0] == :color }
                  b_str = borrowed.map { |x| x[1] }.join
                  last_body = lines[-1].sub(/\A\\C\[\d+\]/, "")
                  last_prefix = p_col ? "\\C[#{p_col}]" : ""
                  lines[-2] = new_prev
                  lines[-1] = "#{last_prefix}#{b_str}#{last_body}"
                end
              end
            end
          end

          out.concat(lines)
        end
        out
      end
    end
  end
end
