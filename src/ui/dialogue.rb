# frozen_string_literal: true
# 《雨血：死镇 Remastered》v0.4.2 联合对白布局与排版系统
# 核心特性：
#   1. DialogueGroup 统一布局单元：联合计算 Portrait / SpeakerName / Background / Text / Choice / Tail，
#      杜绝头像负 X 裁切、背景越界、图文重叠或拉伸变形；
#   2. 4+ 候选布局 (above_left / above_right / below_left / below_right / bottom_compact) +
#      遮挡避让评分 + 同说话者连续性防跳动；
#   3. 内容驱动紧凑尺寸分级（短句 100~220 / 普通 220~320 / 长句 300~380 逻辑宽）+
#      CJK 智能重排（合并旧版固定窗口硬换行、避头避尾、防孤字、词组保护）；
#   4. 保留 tests/dialogue.rb 契约：正文逐字 5 参数 draw_text、阴影 2 参数 Rect、\C[6] blue==128。

module RB
  module UI
    module DialogueDebug
      @enabled = false
      class << self
        def enabled?; @enabled; end
        def enabled=(v); @enabled = !!v; end
      end
    end

    module DialogueGroup
      SAFE_L = 8
      SAFE_T = 8
      SAFE_R = 632
      SAFE_B = 472
      SAFE_W = SAFE_R - SAFE_L
      SAFE_H = SAFE_B - SAFE_T

      def self.rect_overlap_area(a, b)
        return 0 if a.nil? || b.nil?
        ix = [a[0] + a[2], b[0] + b[2]].min - [a[0], b[0]].max
        iy = [a[1] + a[3], b[1] + b[3]].min - [a[1], b[1]].max
        (ix > 0 && iy > 0) ? (ix * iy) : 0
      end

      def self.clamp_group(x, y, w, h)
        cw = [w, SAFE_W].min
        ch = [h, SAFE_H].min
        cx = x.clamp(SAFE_L, SAFE_R - cw)
        cy = y.clamp(SAFE_T, SAFE_B - ch)
        [cx, cy, cw, ch]
      end

      def self.build_candidate(mode, side, gx, gy, win_w, win_h, pw, ph, pgap, name_h, has_portrait)
        gw = has_portrait ? (pw + pgap + win_w) : win_w
        gh = [win_h, has_portrait ? ph : 0].max + name_h
        raw_x, raw_y = gx, gy
        oob_penalty = 0
        oob_penalty += (SAFE_L - raw_x) * 200 if raw_x < SAFE_L
        oob_penalty += (raw_x + gw - SAFE_R) * 200 if raw_x + gw > SAFE_R
        oob_penalty += (SAFE_T - raw_y) * 200 if raw_y < SAFE_T
        oob_penalty += (raw_y + gh - SAFE_B) * 200 if raw_y + gh > SAFE_B

        cx, cy, cw, ch = clamp_group(raw_x, raw_y, gw, gh)

        # 内容区与头像区严格在 group_rect 内联计算（保证短气泡 ph > win_h 时亦绝不越界）
        body_y = cy + name_h
        if has_portrait
          if side == :left
            px = cx
            wx = cx + pw + pgap
          else
            wx = cx
            px = cx + win_w + pgap
          end
          px = px.clamp(SAFE_L, SAFE_R - pw)
          py = (body_y + [(win_h - ph) / 2, 0].max).clamp(SAFE_T, SAFE_B - ph)
          wx = wx.clamp(SAFE_L, SAFE_R - win_w)
          wy = (body_y + [(ph - win_h) / 2, 0].max).clamp(SAFE_T, SAFE_B - win_h)
          portrait_rect = [px, py, pw, ph]
          # 回填真实联合包络，确保 portrait_rect 与 win_rect 全部严格位于 group_rect 内
          ux = [px, wx].min
          uy = [py, wy].min
          ur = [px + pw, wx + win_w].max
          ub = [py + ph, wy + win_h].max
          cx, cy, cw, ch = ux, [uy - name_h, SAFE_T].max, ur - ux, ub - [uy - name_h, SAFE_T].max
        else
          wx = cx.clamp(SAFE_L, SAFE_R - win_w)
          wy = body_y.clamp(SAFE_T, SAFE_B - win_h)
          portrait_rect = nil
          cx, cy, cw, ch = wx, [wy - name_h, SAFE_T].max, win_w, win_h + name_h
        end

        tail_dir = case mode
                   when :above_left, :above_right then :down
                   when :below_left, :below_right then :up
                   else nil
                   end

        {
          mode: mode,
          side: side,
          tail_dir: tail_dir,
          group_rect: [cx, cy, cw, ch],
          win_rect: [wx, wy, win_w, win_h],
          portrait_rect: portrait_rect,
          oob_penalty: oob_penalty
        }
      end

      def self.collect_obstacles(speaker_char)
        obs = { speaker: nil, player: nil, others: [], center: [220, 180, 200, 140] }
        return obs unless $game_map
        char_rect = lambda do |ch|
          return nil unless ch
          sx = (ch.real_x - $game_map.display_x + 64) * 32 / 128
          sy = (ch.real_y - $game_map.display_y + 64) * 32 / 128
          [sx - 18, sy - 50, 36, 54]
        end
        obs[:speaker] = char_rect.call(speaker_char) if speaker_char
        if $game_player && $game_player != speaker_char
          obs[:player] = char_rect.call($game_player)
        end
        if $game_map.events
          $game_map.events.each_value do |ev|
            next unless ev && ev != speaker_char && ev != $game_player
            next if ev.instance_variable_get(:@erased)
            next if ev.character_name.nil? || ev.character_name.empty?
            r = char_rect.call(ev)
            next unless r
            next if r[0] + r[2] < 0 || r[0] > 640 || r[1] + r[3] < 0 || r[1] > 480
            obs[:others] << r
          end
        end
        obs
      end

      def self.solve(win_w:, win_h:, has_portrait:, pw:, ph:, pgap:, name_h:,
                     speaker_char:, has_tail:, book_mode:, layout_pref:, prev_state:, force_pos: nil)
        if book_mode
          gw = win_w
          gh = win_h
          gx = (640 - gw) / 2
          gy = (480 - gh) / 2
          return build_candidate(:book, :left, gx, gy, win_w, win_h, 0, 0, 0, 0, false)
        end

        gw = has_portrait ? (pw + pgap + win_w) : win_w
        gh = [win_h, has_portrait ? ph : 0].max + name_h

        # 非气泡（旁白/系统/底部模式）或无说话者角色：使用紧凑底部对白栏
        if layout_pref == 'bottom' || !has_tail || speaker_char.nil?
          pos = force_pos || ($game_system ? $game_system.message_position : 2)
          gx = (640 - gw) / 2
          gy = case pos
               when 0 then SAFE_T + 8
               when 1 then (480 - gh) / 2
               else SAFE_B - gh - 6
               end
          side = (prev_state && prev_state[:side]) ? prev_state[:side] : :left
          return build_candidate(:bottom_compact, side, gx, gy, win_w, win_h, pw, ph, pgap, name_h, has_portrait)
        end

        scx = (speaker_char.real_x - $game_map.display_x + 64) * 32 / 128
        scy = (speaker_char.real_y - $game_map.display_y + 64) * 32 / 128
        obs = collect_obstacles(speaker_char)

        # 生成至少 5 个候选布局：A above_left / B above_right / C below_left / D below_right / E bottom_compact
        candidates = []
        gap_y_above = 56
        gap_y_below = 20

        # 尽量让文本框水平中心对齐说话者，同时整体包进安全区
        def_left_x  = has_portrait ? (scx - pw - pgap - win_w / 2) : (scx - gw / 2)
        def_right_x = has_portrait ? (scx - win_w / 2) : (scx - gw / 2)
        # 左边缘说话者额外提供靠左贴合变体
        alt_left_x  = (scx - gw / 2).clamp(SAFE_L, SAFE_R - gw)

        candidates << build_candidate(:above_left,  :left,  def_left_x,  scy - gap_y_above - gh, win_w, win_h, pw, ph, pgap, name_h, has_portrait)
        candidates << build_candidate(:above_right, :right, def_right_x, scy - gap_y_above - gh, win_w, win_h, pw, ph, pgap, name_h, has_portrait)
        candidates << build_candidate(:above_right, :right, alt_left_x,  scy - gap_y_above - gh, win_w, win_h, pw, ph, pgap, name_h, has_portrait)
        candidates << build_candidate(:below_left,  :left,  def_left_x,  scy + gap_y_below,      win_w, win_h, pw, ph, pgap, name_h, has_portrait)
        candidates << build_candidate(:below_right, :right, def_right_x, scy + gap_y_below,      win_w, win_h, pw, ph, pgap, name_h, has_portrait)
        candidates << build_candidate(:bottom_compact, (scx <= 320 ? :right : :left), (640 - gw) / 2, SAFE_B - gh - 6, win_w, win_h, pw, ph, pgap, name_h, has_portrait)

        # 如果角色靠近左半屏且未指定特殊偏好，略微偏好头像在右侧（远离左边界且面向文字中心）
        best = nil
        best_score = Float::INFINITY
        candidates.each do |c|
          gr = c[:group_rect]
          score = c[:oob_penalty].to_f

          # 遮挡评分
          sp_ov = rect_overlap_area(gr, obs[:speaker])
          pl_ov = rect_overlap_area(gr, obs[:player])
          ot_ov = obs[:others].sum { |r| rect_overlap_area(gr, r) }
          ct_ov = rect_overlap_area(gr, obs[:center])
          score += sp_ov * 18.0 + pl_ov * 7.0 + ot_ov * 3.0 + ct_ov * 0.9

          # 与说话者距离评分（bottom_compact 适当降低距离惩罚作为优雅兜底）
          gcx = gr[0] + gr[2] * 0.5
          gcy = gr[1] + gr[3] * 0.5
          dist = Math.hypot(gcx - scx, gcy - (scy - 24))
          if c[:mode] == :bottom_compact
            score += 950.0 # 若上方/下方气泡无明显遮挡，优先气泡；有遮挡则自动落到 bottom_compact
          else
            score += dist * 0.45
          end

          # 上方气泡略优（符合经典漫画/武侠阅读习惯）
          score -= 180.0 if c[:mode] == :above_left || c[:mode] == :above_right
          # 靠左边缘角色偏好头像在右，靠右边缘角色偏好头像在左（避免挤压屏幕外沿）
          if has_portrait
            score -= 65.0 if scx < 210 && c[:side] == :right
            score -= 65.0 if scx > 430 && c[:side] == :left
          end

          # 同说话者连续对白位置连续性评分（减少左右跳跃）
          if prev_state && prev_state[:char_id] == speaker_char.id
            jump = Math.hypot(gcx - prev_state[:cx], gcy - prev_state[:cy])
            score += jump * 0.35
            score += 240.0 if c[:side] != prev_state[:side]
          end

          if score < best_score
            best_score = score
            best = c
          end
        end

        best
      end
    end

    module DialogueHelper
      PAD_X      = 16
      PAD_Y      = 16
      LINE_H     = 26
      CHOICE_H   = 28
      FONT_SIZE  = 18
      PORTRAIT_GAP = 0

      @size_cache = {}
      @last_group_state = nil

      def self.last_group_state; @last_group_state; end
      def self.last_group_state=(v); @last_group_state = v; end

      def self.layout_pref
        raw = defined?(RB) && RB.respond_to?(:setting) ? RB.setting('DialogueLayout', 'smart').to_s.downcase : 'smart'
        %w[smart compact bottom].include?(raw) ? raw : 'smart'
      end

      def self.portrait_scale
        raw = defined?(RB) && RB.respond_to?(:setting) ? RB.setting('PortraitSize', 'standard').to_s.downcase : 'standard'
        case raw
        when 'small' then 0.72
        when 'large' then 0.98
        else 0.85
        end
      end

      def self.backdrop_alpha
        pct = defined?(RB) && RB.respond_to?(:setting) ? RB.setting('DialogueAlpha', '75').to_i : 75
        (pct.clamp(45, 95) * 255 / 100.0).round.clamp(110, 245)
      end

      # 读取真实头像宽高比并按 PortraitSize 等比缩放，绝不拉伸人物面部
      def self.portrait_dims(path)
        return [0, 0] unless path && FileTest.exist?(path)
        src_wh = (@size_cache[path] ||= begin
          bmp = Bitmap.new(path)
          begin
            [bmp.width, bmp.height]
          ensure
            bmp.dispose
          end
        rescue StandardError
          [80, 100]
        end)
        sw, sh = src_wh
        return [68, 86] if sw <= 0 || sh <= 0
        sc = portrait_scale
        # 基准高度约 86px（Heads/4.png 80×101 -> standard 68×86, small 58×73, large 78×99）
        target_h = (100 * sc).round.clamp(56, 104)
        target_w = (target_h * sw.to_f / sh).round.clamp(44, 104)
        [target_w, target_h]
      end

      # 解析消息文本：展开变量与角色名，拆分正文行与选项行
      def self.prepare_text(raw)
        return [[], [], false] if raw.nil?
        t = raw.dup
        2.times { t.gsub!(/\\[Vv]\[(\d+)\]/) { $game_variables ? $game_variables[$1.to_i].to_s : '' } }
        t.gsub!(/\\[Nn]\[(\d+)\]/) { ($game_actors && $game_actors[$1.to_i]) ? $game_actors[$1.to_i].name.to_s : '' }
        lines = t.split(/\r?\n/, -1)
        cmax = $game_temp ? $game_temp.choice_max.to_i : 0
        cstart = $game_temp ? $game_temp.choice_start.to_i : 99
        if cmax > 0
          prompt_lines = cstart > 0 ? (lines[0, cstart] || []) : []
          choice_lines = lines[cstart, cmax] || []
          [prompt_lines, choice_lines, true]
        else
          [lines, [], false]
        end
      end

      # 根据内容长度选择紧凑且舒适的目标换行宽度（640×480 逻辑像素）
      def self.target_wrap_width(prompt_lines, has_portrait:, book_mode:, compact:, has_choice:)
        return 468 if book_mode
        joined = prompt_lines.join("\n")
        vlen = Type.visible_length(joined)
        eff = Type.effective_size(FONT_SIZE, :dialogue)
        # 根据当前字号微调目标宽，保证行数紧凑稳定
        f_ratio = eff / 18.0
        base = if vlen <= 10
                 180
               elsif vlen <= 22
                 236
               elsif vlen <= 44
                 has_portrait ? 286 : 316
               else
                 has_portrait ? 318 : 362
               end
        base = (base * 0.90).round if compact
        max_cap = has_portrait ? 344 : 388
        max_cap = 310 if compact && has_portrait
        max_cap = [max_cap, 300].max if has_choice
        [(base * f_ratio).round, max_cap].min.clamp(120, 388)
      end

      # 剥离控制码计算纯文本宽度（严格使用与绘制一致的 effective_size）
      def self.plain_width(bmp, line, size = FONT_SIZE)
        s = line.gsub('\\\\', "\x01").gsub(/\\[Cc]\[\d+\]/, '').gsub(/\\[Gg]/, '').tr("\x01", '\\')
        Type.measure(bmp, s, size: size, role: :dialogue).width
      end

      def self.make_pause_bitmap
        b = Bitmap.new(10, 10)
        b.fill_rect(2, 3, 6, 4, Theme::INK_DEEP)
        b.fill_rect(3, 2, 4, 6, Theme::INK_DEEP)
        b.fill_rect(3, 3, 4, 4, Theme::GOLD_MUTED)
        b.fill_rect(4, 4, 2, 2, Theme::GOLD_TEXT)
        b
      end

      def self.make_tail_bitmap(dir)
        src = Assets.get("frames/dialogue_tail_ink.png")
        if src && !src.disposed?
          b = RB::UI::HiRes.bitmap(src.width, src.height)
          if dir == :down
            b.blt(0, 0, src, Rect.new(0, 0, src.width, src.height))
          else
            src.height.times do |y|
              b.blt(0, src.height - 1 - y, src, Rect.new(0, y, src.width, 1))
            end
          end
          return b
        end
        b = RB::UI::HiRes.bitmap(16, 10)
        col = Theme.with_alpha(Theme::INK_BASE, backdrop_alpha)
        if dir == :down
          8.times do |y|
            hw = [7 - y, 1].max
            b.fill_rect(8 - hw, y, hw * 2, 1, col)
          end
        else
          8.times do |y|
            hw = [y, 1].max
            b.fill_rect(8 - hw, y + 2, hw * 2, 1, col)
          end
        end
        b
      end

      # 水墨渐隐背景：严格绘制在 [x, y, w, h] 内（零负边距外溢），按 DialogueAlpha 调节透明度（书籍模式同样响应！）
      def self.draw_bubble_backdrop(panel_sp, x, y, w, h, book_mode: false, portrait_side: nil)
        alpha = backdrop_alpha
        if book_mode
          book_alpha = [alpha + 8, 242].min
          panel_sp.set(x, y, w, h, bg: Theme.with_alpha(Theme::INK_BASE, book_alpha), corners: true, accent: :top)
          b = panel_sp.sprite.bitmap
          Draw.ink_divider(b, 18, h - 8, [w - 36, 16].max, 180)
          return
        end
        bw = [w, 16].max
        bh = [h, 16].max
        sp = panel_sp.sprite
        sp.x = x
        sp.y = y
        if !sp.bitmap || sp.bitmap.disposed? || sp.bitmap.width != bw || sp.bitmap.height != bh
          sp.bitmap.dispose if sp.bitmap && !sp.bitmap.disposed?
          sp.bitmap = RB::UI::HiRes.bitmap(bw, bh)
        else
          sp.bitmap.clear
        end
        b = sp.bitmap
        # 贴近头像一侧收紧留白与渐隐（消除气泡与头像间的透明空缝），自由侧保留柔和墨雾散边
        in_l = (portrait_side == :left) ? 0 : 2
        in_r = (portrait_side == :right) ? 0 : 2
        Draw.ink_wash(b, in_l, 4, [bw - in_l - in_r, 12].max, [bh - 8, 12].max, alpha: alpha, accent: :none, torn: true)
        ex_l = (portrait_side == :left) ? 3 : 10
        ex_r = (portrait_side == :right) ? 3 : 10
        Draw.fade_edges(b, ex_l, 7, ex_right: ex_r)
        sp.visible = true
      end

      # 逐字绘制单行（严格保持正文 5 参数 draw_text 供 tests/dialogue.rb 识别）
      def self.draw_styled_char(contents, dx, y, line_h, ch, size, current_color, shadow: true)
        return dx if ch.nil? || ch.empty? || ch.ord < 32
        eff = Type.effective_size(size, :dialogue)
        contents.font.name = Type.font_name(:dialogue)
        contents.font.size = eff
        contents.font.bold = false
        contents.font.italic = false
        cw = contents.text_size(ch).width
        if shadow
          contents.font.color = Theme.with_alpha(Theme::INK_DEEP, 155)
          contents.draw_text(Rect.new(dx + 1, y + 1, cw + 6, line_h), ch)
        end
        contents.font.color = current_color
        contents.draw_text(dx, y, cw + 6, line_h, ch)
        dx + cw
      end

      def self.play_ui(kind)
        if defined?(RB::UI::Audio)
          RB::UI::Audio.play(kind)
        elsif $game_system && $data_system
          se = case kind
               when :cursor then $data_system.cursor_se
               when :cancel then $data_system.cancel_se
               else $data_system.decision_se
               end
          $game_system.se_play(se)
        end
      end
    end
  end
end

# ─────────────────────────────────────────────────────────────
# 地图对话窗口（智能气泡 / 紧凑气泡 / 底部对白栏 / 选项 / 书籍阅读）
# ─────────────────────────────────────────────────────────────
class Window_FukiMessage < Window_Selectable
  def initialize
    super(80, 304, 360, 120)
    self.contents = RB::UI::HiRes.bitmap(width - 32, height - 32)
    self.opacity = 0
    self.back_opacity = 0
    self.contents_opacity = 0
    self.visible = false
    self.z = 9998
    @fade_in = false
    @fade_out = false
    @contents_showing = false
    @contents_showing_end = false
    @cursor_width = 0
    self.active = false
    self.index = -1
    @w = 0
    @h = 0
    @wait = 0
    @dx = 0
    @dy = 0
    @rb_bg = RB::UI::PanelSprite.new(self.z - 2)
    @rb_choice_hl = Sprite.new
    @rb_choice_hl.z = self.z - 1
    @rb_choice_hl.visible = false
    @rb_debug_sp = nil
    @rb_pause_pulse = RB::UI::Anim::Pulse.new
    @rb_prompt_lines = []
    @rb_choice_lines = []
    @rb_choice_ys = []
    @rb_pages = []
    @rb_page_idx = 0
    @rb_has_tail = false
    @rb_tail_dir = :down
    @rb_has_portrait = false
    @rb_portrait_path = nil
    @rb_portrait_side = :left
    @rb_group_layout = nil
    @rb_book_mode = false
    @rb_text_color = RB::UI::Theme::PAPER_WHITE
    @rb_cur_y = 0
    @rb_line_h = RB::UI::DialogueHelper::LINE_H
    @rb_choice_h = RB::UI::DialogueHelper::CHOICE_H
    $mes_speed = RB.setting('TextSpeed', '0').to_i.clamp(0, 2)
  end

  def dispose
    del_fukidasi_visuals
    [@rb_bg, @rb_choice_hl, @rb_pause_ind, @rb_debug_sp].each do |o|
      next unless o
      if o.respond_to?(:bitmap) && !o.disposed?
        o.bitmap.dispose if o.bitmap && !o.bitmap.disposed?
      end
      o.dispose unless o.disposed?
    end
    @rb_bg = nil
    @rb_choice_hl = nil
    @rb_pause_ind = nil
    @rb_debug_sp = nil
    if @tale && !@tale.disposed?
      @tale.bitmap.dispose if @tale.bitmap && !@tale.bitmap.disposed?
      @tale.dispose
    end
    @tale = nil
    if @name_win && !@name_win.disposed?
      @name_win.dispose
    end
    @name_win = nil
    if @name_contents && !@name_contents.disposed?
      @name_contents.bitmap.dispose if @name_contents.bitmap && !@name_contents.bitmap.disposed?
      @name_contents.dispose
    end
    @name_contents = nil
    terminate_message
    $game_temp.message_window_showing = false
    if @input_number_window && !@input_number_window.disposed?
      @input_number_window.dispose
    end
    self.contents.dispose if self.contents && !self.contents.disposed?
    super
    RB.maybe_gc if defined?(RB) && RB.respond_to?(:maybe_gc)
  end

  def rb_debug_layout
    @rb_group_layout
  end

  def refresh_create
    DialogueBacklog.record if defined?(DialogueBacklog)
    del_fukidasi_visuals
    $mes_speed = RB.setting('TextSpeed', '0').to_i.clamp(0, 2)

    @rb_book_mode = !!($game_switches && $game_switches[50] && !$game_temp.in_battle)
    @rb_portrait_path = portrait_path
    @rb_has_portrait = !@rb_portrait_path.nil?
    @rb_has_tail = !($mes_id.nil? || $mes_id == "") && !$game_temp.in_battle && !@rb_book_mode
    @character = @rb_has_tail ? get_character($mes_id) : nil
    @rb_has_tail = false if @character.nil?

    layout_pref = RB::UI::DialogueHelper.layout_pref
    compact = (layout_pref == 'compact')
    eff_sz = RB::UI::Type.effective_size(RB::UI::DialogueHelper::FONT_SIZE, :dialogue)
    @rb_line_h = [eff_sz + 8, 22].max
    @rb_choice_h = [eff_sz + 10, 26].max

    prompt_raw, choice_raw, has_choice = RB::UI::DialogueHelper.prepare_text($game_temp.message_text)
    max_text_w = RB::UI::DialogueHelper.target_wrap_width(
      prompt_raw,
      has_portrait: @rb_has_portrait,
      book_mode: @rb_book_mode,
      compact: compact,
      has_choice: has_choice
    )

    dummy = self.contents
    txt_role = @rb_book_mode ? :body : :dialogue
    # 书籍保留原格式；普通对话启用智能重排 reflow + 孤字平衡 balance
    wrapped_prompt = if prompt_raw.empty?
                       []
                     else
                       RB::UI::Type.wrap(dummy, prompt_raw.join("\n"), max_text_w,
                                         size: RB::UI::DialogueHelper::FONT_SIZE,
                                         role: txt_role,
                                         reflow: !@rb_book_mode,
                                         balance: !@rb_book_mode)
                     end

    # 超长内容合理分页（绝不靠缩小字体硬塞）
    max_lines_per_page = if @rb_book_mode
                           12
                         elsif layout_pref == 'bottom'
                           3
                         elsif has_choice
                           3
                         else
                           4
                         end
    if wrapped_prompt.size > max_lines_per_page && !has_choice
      @rb_pages = build_pages_with_color(wrapped_prompt, max_lines_per_page)
    else
      @rb_pages = [wrapped_prompt]
    end
    @rb_page_idx = 0
    @rb_choice_lines = choice_raw
    @rb_auto_timer = 0

    layout_and_render_page
  end

  def build_pages_with_color(lines, per_page)
    pages = []
    cur_color = nil
    i = 0
    while i < lines.size
      take = [per_page, lines.size - i].min
      # 优先在句末标点（。！？）处分页，避免逗号半句切页
      if i + take < lines.size && take >= 3
        p_cur = lines[i + take - 1].gsub(/\\[Cc]\[\d+\]|\\[Gg]/, '').rstrip
        p_prev = lines[i + take - 2].gsub(/\\[Cc]\[\d+\]|\\[Gg]/, '').rstrip
        if !p_cur.end_with?('。', '！', '？', '!', '?', '”', '」') && p_prev.end_with?('。', '！', '？', '!', '?', '”', '」')
          take -= 1
        end
      end
      slice = lines[i, take]
      i += take
      p = slice.map(&:dup)
      if cur_color && !p.empty? && !(p[0] =~ /\A\\[Cc]\[\d+\]/)
        p[0] = "\\C[#{cur_color}]#{p[0]}"
      end
      slice.each do |ln|
        ln.scan(/\\[Cc]\[(\d+)\]/) { cur_color = $1.to_i }
      end
      pages << p
    end
    pages
  end

  def layout_and_render_page
    @rb_prompt_lines = @rb_pages[@rb_page_idx] || []
    @rb_choice_ys = []
    @rb_text_color = RB::UI::Theme::PAPER_WHITE
    self.contents.clear
    eff_sz = RB::UI::Type.effective_size(RB::UI::DialogueHelper::FONT_SIZE, :dialogue)
    self.contents.font.name = RB::UI::Type.font_name(:dialogue)
    self.contents.font.size = eff_sz
    self.contents.font.color = normal_color

    # 严格按当前实际字号测量最大行宽，消除右侧大段空白
    max_line_w = 0
    @rb_prompt_lines.each do |ln|
      lw = RB::UI::DialogueHelper.plain_width(self.contents, ln, RB::UI::DialogueHelper::FONT_SIZE)
      max_line_w = lw if lw > max_line_w
    end
    @rb_choice_lines.each do |ln|
      lw = RB::UI::DialogueHelper.plain_width(self.contents, ln, RB::UI::DialogueHelper::FONT_SIZE) + 26
      max_line_w = lw if lw > max_line_w
    end

    if $game_temp.num_input_variable_id.to_i > 0
      nw = $game_temp.num_input_digits_max.to_i * eff_sz + 30
      max_line_w = nw if nw > max_line_w
    end

    # 若无头像但有角色名，确保气泡能容纳姓名牌宽度
    has_nameplate = !@rb_has_portrait && !$mes_name.nil? && !$mes_name.empty? && !$mes_name.match?(/\A\d+(?:[-_]\d+)?\z/)
    if has_nameplate
      nw = RB::UI::Type.measure(self.contents, $mes_name, size: 15, role: :heading).width + 24
      max_line_w = nw if nw > max_line_w
    end

    pad_x = RB::UI::DialogueHelper::PAD_X
    pad_y = RB::UI::DialogueHelper::PAD_Y
    line_h = @rb_line_h
    choice_h = @rb_choice_h

    prompt_h = @rb_prompt_lines.size * line_h
    divider_h = (!@rb_prompt_lines.empty? && !@rb_choice_lines.empty?) ? 8 : 0
    choices_h = @rb_choice_lines.size * choice_h
    num_h = $game_temp.num_input_variable_id.to_i > 0 ? 34 : 0

    # 内容驱动紧凑最小宽度（FB-06：纯短选项书籍如《黑伤武学》不再强制撑到 480px）
    min_w = if @rb_book_mode
              if !@rb_prompt_lines.empty? && (@rb_prompt_lines.size >= 3 || max_line_w >= 300)
                460
              else
                180
              end
            else
              @rb_choice_lines.empty? ? 92 : 132
            end
    win_w = [max_line_w + pad_x * 2 + 10, min_w].max
    max_win_w = @rb_book_mode ? 548 : (@rb_has_portrait ? 416 : 460)
    win_w = [win_w, max_win_w].min
    win_h = [prompt_h + divider_h + choices_h + num_h + pad_y * 2, 46].max
    win_h = [win_h, 420].min

    # 联合计算 DialogueGroup（头像 + 姓名 + 背景 + 文本 + 尾尖）
    pw, ph = @rb_has_portrait ? RB::UI::DialogueHelper.portrait_dims(@rb_portrait_path) : [0, 0]
    pgap = @rb_has_portrait ? RB::UI::DialogueHelper::PORTRAIT_GAP : 0
    name_h = has_nameplate ? 22 : 0

    @rb_group_layout = RB::UI::DialogueGroup.solve(
      win_w: win_w, win_h: win_h,
      has_portrait: @rb_has_portrait, pw: pw, ph: ph, pgap: pgap, name_h: name_h,
      speaker_char: @character,
      has_tail: @rb_has_tail,
      book_mode: @rb_book_mode,
      layout_pref: RB::UI::DialogueHelper.layout_pref,
      prev_state: RB::UI::DialogueHelper.last_group_state
    )

    gr = @rb_group_layout[:group_rect]
    wr = @rb_group_layout[:win_rect]
    @rb_portrait_side = @rb_group_layout[:side]
    @rb_tail_dir = @rb_group_layout[:tail_dir]
    @rb_has_tail = !@rb_tail_dir.nil? && !@character.nil?

    if @character
      RB::UI::DialogueHelper.last_group_state = {
        char_id: @character.id,
        side: @rb_portrait_side,
        cx: gr[0] + gr[2] * 0.5,
        cy: gr[1] + gr[3] * 0.5
      }
    end

    self.x = wr[0]
    self.y = wr[1]
    self.width = wr[2]
    self.height = wr[3]
    self.contents.dispose if self.contents && !self.contents.disposed?
    self.contents = RB::UI::HiRes.bitmap([width - 32, 1].max, [height - 32, 1].max)
    self.contents.font.name = RB::UI::Type.font_name(:dialogue)
    self.contents.font.size = eff_sz
    self.contents.font.color = normal_color
    self.opacity = 0
    self.back_opacity = 0

    # 绘制严格受限于 wr 内的水墨渐隐底
    RB::UI::DialogueHelper.draw_bubble_backdrop(@rb_bg, self.x, self.y, width, height,
                                                book_mode: @rb_book_mode,
                                                portrait_side: (@rb_has_portrait ? @rb_portrait_side : nil))

    # 绘制尾巴与头像/名字牌
    setup_tail_sprite
    setup_portrait_or_nameplate(has_nameplate)
    render_debug_overlay

    # 内部文字坐标（Window contents 原点位于 self.x+16, self.y+16）
    @rb_inner_x = pad_x - 16
    @rb_inner_y = pad_y - 16
    @rb_text_tokens = build_char_stream(@rb_prompt_lines, @rb_inner_y, line_h)

    cy = @rb_inner_y + prompt_h + divider_h
    if divider_h > 0
      RB::UI::Draw.divider(self.contents, [@rb_inner_x, 0].max, cy - 5, width - pad_x * 2, accent_w: 22)
    end
    @rb_choice_lines.size.times do |i|
      @rb_choice_ys << (cy + i * choice_h)
    end

    @dx = @rb_inner_x
    @rb_token_idx = 0
    @contents_showing_end = false
    @contents_drawing = true
    @wait = 0

    if $mes_speed == 0
      flush_all_tokens
      finish_page_draw
    else
      refresh_drawtext
    end
  end

  def refresh_drawtext
    if @wait > 0
      @wait -= 1
      return
    end
    if @rb_token_idx < @rb_text_tokens.size
      draw_next_token
      @wait = $mes_speed
    end
    if @rb_token_idx >= @rb_text_tokens.size
      finish_page_draw
    end
  end

  def update
    super
    DialogueBacklog.check_open if defined?(DialogueBacklog)

    if @tale && !@tale.disposed? && @character
      update_follow_positions
    end

    if @fade_in
      step = RB::UI::Anim.enabled? ? 42 : 255
      self.contents_opacity = [self.contents_opacity + step, 255].min
      sync_overlay_opacities(self.contents_opacity)
      @fade_in = false if self.contents_opacity >= 255
      return
    end

    if @contents_drawing
      if Input.trigger?(Input::C) || RB.mouse_click?
        RB.consume_click
        flush_all_tokens
        finish_page_draw
      else
        refresh_drawtext
      end
      return
    end

    if @input_number_window
      @input_number_window.update
      if Input.trigger?(Input::C)
        RB::UI::DialogueHelper.play_ui(:confirm)
        $game_variables[$game_temp.num_input_variable_id] = @input_number_window.number
        $game_map.need_refresh = true
        @input_number_window.dispose
        @input_number_window = nil
        terminate_message
        del_fukidasi
      end
      return
    end

    if @contents_showing_end
      update_pause_indicator
      if $game_temp.choice_max > 0 && Input.trigger?(Input::B)
        if $game_temp.choice_cancel_type > 0
          RB::UI::DialogueHelper.play_ui(:cancel)
          $game_temp.choice_proc.call($game_temp.choice_cancel_type - 1)
          terminate_message
          del_fukidasi
        end
        return
      end
      auto_adv = false
      if $game_temp.choice_max == 0 && RB.option('AutoDialogue', false)
        @rb_auto_timer = @rb_auto_timer.to_i + 1
        auto_adv = (@rb_auto_timer >= 60)
      else
        @rb_auto_timer = 0
      end
      if Input.trigger?(Input::C) || auto_adv
        @rb_auto_timer = 0
        if @rb_page_idx + 1 < @rb_pages.size
          RB::UI::DialogueHelper.play_ui(:cursor)
          @rb_page_idx += 1
          layout_and_render_page
          sync_overlay_opacities(255)
          return
        end
        if $game_temp.choice_max > 0
          RB::UI::DialogueHelper.play_ui(:confirm)
          $game_temp.choice_proc.call(self.index)
        end
        terminate_message
        del_fukidasi
      end
      return
    end

    if !@fade_out && $game_temp.message_text != nil
      @contents_showing = true
      $game_temp.message_window_showing = true
      reset_window
      refresh_create
      Graphics.frame_reset
      self.visible = true
      self.contents_opacity = RB::UI::Anim.enabled? ? 0 : 255
      sync_overlay_opacities(self.contents_opacity)
      if @input_number_window
        @input_number_window.contents_opacity = self.contents_opacity
      end
      @fade_in = (self.contents_opacity < 255)
      return
    end

    if self.visible
      @fade_out = true
      step = RB::UI::Anim.enabled? ? 64 : 255
      self.contents_opacity = [self.contents_opacity - step, 0].max
      sync_overlay_opacities(self.contents_opacity)
      if self.contents_opacity == 0
        self.visible = false
        @fade_out = false
        $game_temp.message_window_showing = false
        del_fukidasi
      end
    end
  end

  def del_fukidasi
    del_fukidasi_visuals
    self.opacity = 0
    self.back_opacity = 0
    self.x = 80
    self.y = 304
    self.width = 360
    self.height = 120
    self.contents.dispose if self.contents && !self.contents.disposed?
    self.contents = RB::UI::HiRes.bitmap(width - 32, height - 32)
    self.pause = false
  end

  def reset_window
    self.opacity = 0
    self.back_opacity = 0
  end

  def update_cursor_rect
    self.cursor_rect.empty
    return unless @rb_choice_hl && !@rb_choice_hl.disposed?
    if @index >= 0 && @index < @rb_choice_ys.size && @contents_showing_end
      cw = [self.width - 20, 40].max
      ch = @rb_choice_h - 4
      if !@rb_choice_hl.bitmap || @rb_choice_hl.bitmap.disposed? ||
         @rb_choice_hl.bitmap.width != cw || @rb_choice_hl.bitmap.height != ch
        @rb_choice_hl.bitmap.dispose if @rb_choice_hl.bitmap && !@rb_choice_hl.bitmap.disposed?
        @rb_choice_hl.bitmap = RB::UI::HiRes.bitmap(cw, ch)
        RB::UI::Draw.brush_focus(@rb_choice_hl.bitmap, 0, 0, cw, ch, scar_w: [cw * 0.24, 48].min.round)
      end
      @rb_choice_hl.x = self.x + (@rb_book_mode ? 14 : 10)
      @rb_choice_hl.y = self.y + 16 + @rb_choice_ys[@index] + 2
      @rb_choice_hl.opacity = self.contents_opacity
      @rb_choice_hl.visible = self.visible
    else
      @rb_choice_hl.visible = false
    end
  end

  def terminate_message
    self.active = false
    self.pause = false
    self.index = -1
    self.contents.clear if self.contents && !self.contents.disposed?
    @contents_showing = false
    @contents_showing_end = false
    @rb_choice_hl.visible = false if @rb_choice_hl && !@rb_choice_hl.disposed?
    @rb_pause_ind.visible = false if @rb_pause_ind && !@rb_pause_ind.disposed?
    @rb_debug_sp.visible = false if @rb_debug_sp && !@rb_debug_sp.disposed?
    $game_temp.message_proc.call if $game_temp.message_proc != nil
    $game_temp.message_text = nil
    $game_temp.message_proc = nil
    $game_temp.choice_start = 99
    $game_temp.choice_max = 0
    $game_temp.choice_cancel_type = 0
    $game_temp.choice_proc = nil
    $game_temp.num_input_start = 99
    $game_temp.num_input_variable_id = 0
    $game_temp.num_input_digits_max = 0
    if @gold_window != nil
      @gold_window.dispose
      @gold_window = nil
    end
  end

  private

  def rb_mouse_message(vp)
    return if @fade_in || @fade_out || @input_number_window || self.contents_opacity <= 0
    return unless @contents_showing && !@contents_drawing
    cmax = $game_temp ? $game_temp.choice_max.to_i : 0
    if cmax <= 0
      Input.rb_emit_c if RB.mouse_click?
      return
    end
    return unless self.active && @item_max && @item_max > 0 && @index && @index >= 0
    rx, ry = rb_mouse_rel(vp)
    return unless rx
    ch = @rb_choice_h
    picked = @rb_choice_ys.index { |cy| ry >= cy && ry < cy + ch }
    rb_mouse_pick(picked) if picked && picked < [cmax, @item_max].min
  end

  def del_fukidasi_visuals
    @rb_bg.visible = false if @rb_bg && !@rb_bg.disposed?
    @rb_choice_hl.visible = false if @rb_choice_hl && !@rb_choice_hl.disposed?
    @rb_pause_ind.visible = false if @rb_pause_ind && !@rb_pause_ind.disposed?
    @rb_debug_sp.visible = false if @rb_debug_sp && !@rb_debug_sp.disposed?
    if @tale && !@tale.disposed?
      @tale.bitmap.dispose if @tale.bitmap && !@tale.bitmap.disposed?
      @tale.dispose
    end
    @tale = nil
    if @name_win && !@name_win.disposed?
      @name_win.dispose
    end
    @name_win = nil
    if @name_contents && !@name_contents.disposed?
      @name_contents.bitmap.dispose if @name_contents.bitmap && !@name_contents.bitmap.disposed?
      @name_contents.dispose
    end
    @name_contents = nil
    @character = nil
  end

  def portrait_path
    return nil if $mes_name.nil? || $mes_name == ""
    mapped = ($game_temp && $game_temp.namebmp) ? $game_temp.namebmp[$mes_name] : nil
    fname = mapped || $mes_name
    path = "Graphics/Heads/#{fname}.png"
    FileTest.exist?(path) ? path : nil
  end

  def setup_tail_sprite
    return unless @rb_has_tail && @character && @rb_tail_dir
    @tale = Sprite.new
    @tale.bitmap = RB::UI::DialogueHelper.make_tail_bitmap(@rb_tail_dir)
    @tale.z = self.z - 1
    position_tail
  end

  def position_tail
    return unless @tale && !@tale.disposed? && @character && @rb_tail_dir
    cx = (@character.real_x - $game_map.display_x + 64) * 32 / 128
    tw = @tale.bitmap ? @tale.bitmap.width : 16
    th = @tale.bitmap ? @tale.bitmap.height : 10
    @tale.x = (cx - tw / 2).clamp(self.x + 12, [self.x + self.width - tw - 12, self.x + 12].max)
    @tale.y = (@rb_tail_dir == :down) ? (self.y + self.height - 2) : (self.y - th + 2)
  end

  def setup_portrait_or_nameplate(has_nameplate)
    return unless @rb_group_layout
    if @rb_has_portrait && @rb_group_layout[:portrait_rect]
      pr = @rb_group_layout[:portrait_rect]
      @name_contents = Sprite.new
      @name_contents.z = self.z + 1
      @name_contents.bitmap = RB::UI::HiRes.bitmap(pr[2], pr[3])
      unless RB::UI::Draw.masked_portrait(@name_contents.bitmap, 0, 0, pr[2], pr[3], @rb_portrait_path)
        raw = Bitmap.new(@rb_portrait_path)
        begin
          sr = raw.width > 16 && raw.height > 16 ? Rect.new(1, 1, raw.width - 2, raw.height - 2) : nil
          RB::UI::Draw.portrait_frame(@name_contents.bitmap, 0, 0, pr[2], pr[3], raw, src_rect: sr)
        ensure
          raw.dispose
        end
      end
      @name_contents.x = pr[0]
      @name_contents.y = pr[1]
    elsif has_nameplate
      gr = @rb_group_layout[:group_rect]
      @name_contents = Sprite.new
      @name_contents.z = self.z + 1
      tmp = Bitmap.new(8, 8)
      nw = [RB::UI::Type.measure(tmp, $mes_name, size: 15, role: :heading).width + 22, 60].max
      tmp.dispose
      nh = 22
      @name_contents.bitmap = RB::UI::HiRes.bitmap(nw, nh)
      RB::UI::Draw.ink_wash(@name_contents.bitmap, 0, 0, nw, nh, alpha: 224, accent: :left)
      RB::UI::Type.draw(@name_contents.bitmap, 10, 1, nw - 14, nh - 2, $mes_name, 0,
                        size: 15, role: :heading, color: RB::UI::Theme::GOLD_TEXT)
      @name_contents.x = (self.x + 10).clamp(8, 632 - nw)
      @name_contents.y = [self.y - nh + 2, 8].max
    end
  end

  def render_debug_overlay
    unless RB::UI::DialogueDebug.enabled?
      @rb_debug_sp.visible = false if @rb_debug_sp && !@rb_debug_sp.disposed?
      return
    end
    if @rb_debug_sp.nil? || @rb_debug_sp.disposed?
      @rb_debug_sp = Sprite.new
      @rb_debug_sp.z = 31900
      @rb_debug_sp.bitmap = Bitmap.new(640, 480)
    end
    b = @rb_debug_sp.bitmap
    b.clear
    draw_box = lambda do |r, col|
      return unless r
      x, y, w, h = r
      b.fill_rect(x, y, w, 1, col)
      b.fill_rect(x, y + h - 1, w, 1, col)
      b.fill_rect(x, y, 1, h, col)
      b.fill_rect(x + w - 1, y, 1, h, col)
    end
    gl = @rb_group_layout
    if gl
      draw_box.call(gl[:group_rect], Color.new(0, 220, 255, 220))
      draw_box.call(gl[:win_rect], Color.new(255, 200, 60, 220))
      draw_box.call(gl[:portrait_rect], Color.new(80, 255, 120, 240))
      b.font.name = RB.font
      b.font.size = 11
      b.font.color = Color.new(0, 235, 255, 255)
      b.draw_text(gl[:group_rect][0], [gl[:group_rect][1] - 13, 0].max, 220, 14, "#{gl[:mode]} (#{gl[:side]})")
    end
    if @character
      scx = (@character.real_x - $game_map.display_x + 64) * 32 / 128
      scy = (@character.real_y - $game_map.display_y + 64) * 32 / 128
      draw_box.call([scx - 16, scy - 48, 32, 48], Color.new(255, 70, 70, 220))
    end
    @rb_debug_sp.visible = true
  end

  def update_follow_positions
    return unless @character
    cx = (@character.real_x - $game_map.display_x + 64) * 32 / 128
    cy = (@character.real_y - $game_map.display_y + 64) * 32 / 128
    return if @last_char_pos == [cx, cy]
    @last_char_pos = [cx, cy]
    return unless @rb_group_layout
    has_nameplate = !@rb_has_portrait && !$mes_name.nil? && !$mes_name.empty? && !$mes_name.match?(/\A\d+(?:[-_]\d+)?\z/)
    pw, ph = @rb_has_portrait ? RB::UI::DialogueHelper.portrait_dims(@rb_portrait_path) : [0, 0]
    pgap = @rb_has_portrait ? RB::UI::DialogueHelper::PORTRAIT_GAP : 0
    @rb_group_layout = RB::UI::DialogueGroup.solve(
      win_w: self.width, win_h: self.height,
      has_portrait: @rb_has_portrait, pw: pw, ph: ph, pgap: pgap, name_h: (has_nameplate ? 22 : 0),
      speaker_char: @character,
      has_tail: @rb_has_tail,
      book_mode: @rb_book_mode,
      layout_pref: RB::UI::DialogueHelper.layout_pref,
      prev_state: RB::UI::DialogueHelper.last_group_state
    )
    wr = @rb_group_layout[:win_rect]
    self.x, self.y = wr[0], wr[1]
    @rb_tail_dir = @rb_group_layout[:tail_dir]
    if @rb_bg && !@rb_bg.disposed?
      @rb_bg.sprite.x = self.x
      @rb_bg.sprite.y = self.y
    end
    if @name_contents && !@name_contents.disposed?
      if @rb_has_portrait && @rb_group_layout[:portrait_rect]
        pr = @rb_group_layout[:portrait_rect]
        @name_contents.x = pr[0]
        @name_contents.y = pr[1]
      elsif has_nameplate
        @name_contents.x = (self.x + 10).clamp(8, 632 - @name_contents.bitmap.width)
        @name_contents.y = [self.y - 20, 8].max
      end
    end
    position_tail
    update_cursor_rect
    render_debug_overlay
  end

  def sync_overlay_opacities(op)
    @rb_bg.opacity = op if @rb_bg && !@rb_bg.disposed?
    @tale.opacity = op if @tale && !@tale.disposed?
    @name_contents.opacity = op if @name_contents && !@name_contents.disposed?
    @rb_choice_hl.opacity = op if @rb_choice_hl && !@rb_choice_hl.disposed?
  end

  def build_char_stream(lines, start_y, line_h)
    tokens = []
    lines.each_with_index do |line, li|
      y = start_y + li * line_h
      tokens << [:newline, y] if li > 0
      s = line.gsub('\\\\', "\x01").gsub(/\\[Cc]\[(\d+)\]/) { "\x02[#{$1}]" }.gsub(/\\[Gg]/, "\x03")
      while (c = s.slice!(/./m)) != nil
        if c == "\x01"
          tokens << [:char, "\\", y]
        elsif c == "\x02"
          s.sub!(/\[(\d+)\]/, '')
          tokens << [:color, $1.to_i]
        elsif c == "\x03"
          tokens << [:gold]
        else
          tokens << [:char, c, y]
        end
      end
    end
    tokens
  end

  def draw_next_token
    while @rb_token_idx < @rb_text_tokens.size
      tok = @rb_text_tokens[@rb_token_idx]
      @rb_token_idx += 1
      case tok[0]
      when :newline
        @dx = @rb_inner_x
      when :color
        @rb_text_color = RB::UI::Theme.text_color(tok[1])
      when :gold
        if @gold_window.nil?
          @gold_window = Window_Gold.new
          @gold_window.x = 560 - @gold_window.width
          @gold_window.y = self.y >= 128 ? 32 : 384
        end
      when :char
        @dx = RB::UI::DialogueHelper.draw_styled_char(
          self.contents, @dx, tok[2], @rb_line_h,
          tok[1], RB::UI::DialogueHelper::FONT_SIZE, @rb_text_color
        )
        return
      end
    end
  end

  def flush_all_tokens
    draw_next_token while @rb_token_idx < @rb_text_tokens.size
  end

  def finish_page_draw
    @contents_drawing = false
    @contents_showing_end = true
    draw_choices_and_input
    ensure_pause_indicator
  end

  def draw_choices_and_input
    if !@rb_choice_lines.empty?
      @rb_choice_lines.each_with_index do |cl, i|
        cy = @rb_choice_ys[i]
        tx = @rb_inner_x + 20
        t = cl.gsub('\\\\', "\x01").gsub(/\\[Cc]\[(\d+)\]/) { "\x02[#{$1}]" }.gsub(/\\[Gg]/, '')
        col = RB::UI::Theme::PAPER_WHITE
        while (c = t.slice!(/./m)) != nil
          if c == "\x01"
            tx = RB::UI::DialogueHelper.draw_styled_char(self.contents, tx, cy + 1, @rb_choice_h - 2, "\\", RB::UI::DialogueHelper::FONT_SIZE, col)
          elsif c == "\x02"
            t.sub!(/\[(\d+)\]/, '')
            col = RB::UI::Theme.text_color($1.to_i)
          else
            tx = RB::UI::DialogueHelper.draw_styled_char(self.contents, tx, cy + 1, @rb_choice_h - 2, c, RB::UI::DialogueHelper::FONT_SIZE, col)
          end
        end
      end
      @item_max = $game_temp.choice_max
      self.active = true
      self.index = 0
    end

    if $game_temp.num_input_variable_id.to_i > 0
      digits_max = $game_temp.num_input_digits_max
      number = $game_variables[$game_temp.num_input_variable_id]
      @input_number_window = Window_InputNumber.new(digits_max)
      @input_number_window.number = number
      @input_number_window.x = self.x + 12
      @input_number_window.y = self.y + 12 + @rb_prompt_lines.size * @rb_line_h
      @input_number_window.z = self.z + 2
    end
  end

  def ensure_pause_indicator
    if @rb_pause_ind.nil? || @rb_pause_ind.disposed?
      @rb_pause_ind = Sprite.new
      @rb_pause_ind.bitmap = RB::UI::DialogueHelper.make_pause_bitmap
      @rb_pause_ind.z = self.z + 3
    end
    update_pause_indicator
  end

  def update_pause_indicator
    return unless @rb_pause_ind && !@rb_pause_ind.disposed?
    show = @contents_showing_end && $game_temp.choice_max.to_i == 0 && @input_number_window.nil? && self.visible
    @rb_pause_ind.visible = show
    return unless show
    t = RB::UI::Anim.enabled? ? @rb_pause_pulse.step(0.11) : 1.0
    @rb_pause_ind.x = self.x + self.width - 20
    @rb_pause_ind.y = self.y + self.height - 20 + (RB::UI::Anim.enabled? ? ((t - 0.5) * 2).round : 0)
    @rb_pause_ind.opacity = (self.contents_opacity * (0.55 + 0.45 * t)).round.clamp(0, 255)
  end
end

# ─────────────────────────────────────────────────────────────
# 战斗内顶部剧情对白窗（Window_Message — 内容驱动紧凑宽）
# ─────────────────────────────────────────────────────────────
class Window_Message < Window_Selectable
  def initialize
    super(24, 10, 320, 88)
    self.contents = RB::UI::HiRes.bitmap(width - 32, height - 32)
    self.opacity = 0
    self.back_opacity = 0
    self.contents_opacity = 0
    self.visible = false
    self.z = 9998
    @fade_in = false
    @fade_out = false
    @contents_showing = false
    @cursor_width = 0
    self.active = false
    self.index = -1
    @rb_bg = RB::UI::PanelSprite.new(self.z - 2)
    @rb_choice_hl = Sprite.new
    @rb_choice_hl.z = self.z - 1
    @rb_choice_hl.visible = false
    @rb_pause_ind = Sprite.new
    @rb_pause_ind.z = self.z + 3
    @rb_pause_ind.bitmap = RB::UI::DialogueHelper.make_pause_bitmap
    @rb_pause_ind.visible = false
    @rb_pulse = RB::UI::Anim::Pulse.new
    @rb_choice_ys = []
    @rb_line_h = RB::UI::DialogueHelper::LINE_H
    @rb_choice_h = RB::UI::DialogueHelper::CHOICE_H
  end

  def dispose
    [@rb_bg, @rb_choice_hl, @rb_pause_ind].each do |o|
      next unless o
      if o.respond_to?(:bitmap) && !o.disposed?
        o.bitmap.dispose if o.bitmap && !o.bitmap.disposed?
      end
      o.dispose unless o.disposed?
    end
    super
  end

  def reset_window
    self.opacity = 0
    self.back_opacity = 0
  end

  def refresh
    DialogueBacklog.record if defined?(DialogueBacklog)
    self.contents.clear
    @rb_choice_ys = []
    eff_sz = RB::UI::Type.effective_size(RB::UI::DialogueHelper::FONT_SIZE, :dialogue)
    @rb_line_h = [eff_sz + 8, 22].max
    @rb_choice_h = [eff_sz + 10, 26].max

    prompt_raw, choice_raw, has_choice = RB::UI::DialogueHelper.prepare_text($game_temp.message_text)
    max_tw = RB::UI::DialogueHelper.target_wrap_width(
      prompt_raw, has_portrait: false, book_mode: false,
      compact: (RB::UI::DialogueHelper.layout_pref == 'compact'), has_choice: has_choice
    )
    wrapped = if prompt_raw.empty?
                []
              else
                RB::UI::Type.wrap(self.contents, prompt_raw.join("\n"), max_tw,
                                  size: RB::UI::DialogueHelper::FONT_SIZE, role: :dialogue,
                                  reflow: true, balance: true)
              end

    max_w = 0
    wrapped.each { |ln| lw = RB::UI::DialogueHelper.plain_width(self.contents, ln); max_w = lw if lw > max_w }
    choice_raw.each { |ln| lw = RB::UI::DialogueHelper.plain_width(self.contents, ln) + 26; max_w = lw if lw > max_w }

    pad_x = 16
    pad_y = 16
    w = [max_w + pad_x * 2 + 10, 140].max
    w = [w, 420].min
    h = [wrapped.size * @rb_line_h + choice_raw.size * @rb_choice_h + pad_y * 2, 56].max
    h = [h, 152].min
    self.x = ((640 - w) / 2).clamp(10, 630 - w)
    self.y = 10
    self.width = w
    self.height = h
    self.contents.dispose if self.contents && !self.contents.disposed?
    self.contents = RB::UI::HiRes.bitmap([w - 32, 1].max, [h - 32, 1].max)
    RB::UI::DialogueHelper.draw_bubble_backdrop(@rb_bg, self.x, self.y, w, h, book_mode: false)

    col = RB::UI::Theme::PAPER_WHITE
    ox = 0
    oy = 0
    wrapped.each_with_index do |line, li|
      dx = ox
      y = oy + li * @rb_line_h
      s = line.gsub('\\\\', "\x01").gsub(/\\[Cc]\[(\d+)\]/) { "\x02[#{$1}]" }.gsub(/\\[Gg]/, '')
      while (c = s.slice!(/./m)) != nil
        if c == "\x01"
          dx = RB::UI::DialogueHelper.draw_styled_char(self.contents, dx, y, @rb_line_h, "\\", RB::UI::DialogueHelper::FONT_SIZE, col)
        elsif c == "\x02"
          s.sub!(/\[(\d+)\]/, '')
          col = RB::UI::Theme.text_color($1.to_i)
        else
          dx = RB::UI::DialogueHelper.draw_styled_char(self.contents, dx, y, @rb_line_h, c, RB::UI::DialogueHelper::FONT_SIZE, col)
        end
      end
    end

    cy = oy + wrapped.size * @rb_line_h
    choice_raw.each_with_index do |cl, i|
      ry = cy + i * @rb_choice_h
      @rb_choice_ys << ry
      tx = ox + 20
      col_c = RB::UI::Theme::PAPER_WHITE
      s = cl.gsub('\\\\', "\x01").gsub(/\\[Cc]\[(\d+)\]/) { "\x02[#{$1}]" }.gsub(/\\[Gg]/, '')
      while (c = s.slice!(/./m)) != nil
        if c == "\x01"
          tx = RB::UI::DialogueHelper.draw_styled_char(self.contents, tx, ry, @rb_choice_h - 2, "\\", RB::UI::DialogueHelper::FONT_SIZE, col_c)
        elsif c == "\x02"
          s.sub!(/\[(\d+)\]/, '')
          col_c = RB::UI::Theme.text_color($1.to_i)
        else
          tx = RB::UI::DialogueHelper.draw_styled_char(self.contents, tx, ry, @rb_choice_h - 2, c, RB::UI::DialogueHelper::FONT_SIZE, col_c)
        end
      end
    end

    if $game_temp.choice_max > 0
      @item_max = $game_temp.choice_max
      self.active = true
      self.index = 0
    end
  end

  def update
    super
    DialogueBacklog.check_open if defined?(DialogueBacklog)
    if @fade_in
      step = RB::UI::Anim.enabled? ? 42 : 255
      self.contents_opacity = [self.contents_opacity + step, 255].min
      @rb_bg.opacity = self.contents_opacity if @rb_bg && !@rb_bg.disposed?
      @fade_in = false if self.contents_opacity >= 255
      return
    end
    if @contents_showing
      if @rb_pause_ind && !@rb_pause_ind.disposed?
        show = ($game_temp.choice_max == 0)
        @rb_pause_ind.visible = show
        if show
          t = RB::UI::Anim.enabled? ? @rb_pulse.step(0.11) : 1.0
          @rb_pause_ind.x = self.x + self.width - 18
          @rb_pause_ind.y = self.y + self.height - 16 + (RB::UI::Anim.enabled? ? ((t - 0.5) * 3).round : 0)
          @rb_pause_ind.opacity = (self.contents_opacity * (0.55 + 0.45 * t)).round.clamp(0, 255)
        end
      end
      if Input.trigger?(Input::B) && $game_temp.choice_max > 0 && $game_temp.choice_cancel_type > 0
        RB::UI::DialogueHelper.play_ui(:cancel)
        $game_temp.choice_proc.call($game_temp.choice_cancel_type - 1)
        terminate_message
      end
      if Input.trigger?(Input::C)
        if $game_temp.choice_max > 0
          RB::UI::DialogueHelper.play_ui(:confirm)
          $game_temp.choice_proc.call(self.index)
        end
        terminate_message
      end
      return
    end
    if !@fade_out && $game_temp.message_text != nil
      @contents_showing = true
      $game_temp.message_window_showing = true
      reset_window
      refresh
      Graphics.frame_reset
      self.visible = true
      self.contents_opacity = RB::UI::Anim.enabled? ? 0 : 255
      @rb_bg.opacity = self.contents_opacity if @rb_bg && !@rb_bg.disposed?
      @fade_in = (self.contents_opacity < 255)
      return
    end
    if self.visible
      @fade_out = true
      step = RB::UI::Anim.enabled? ? 64 : 255
      self.contents_opacity = [self.contents_opacity - step, 0].max
      @rb_bg.opacity = self.contents_opacity if @rb_bg && !@rb_bg.disposed?
      @rb_pause_ind.visible = false if @rb_pause_ind && !@rb_pause_ind.disposed?
      if self.contents_opacity == 0
        self.visible = false
        @fade_out = false
        $game_temp.message_window_showing = false
        @rb_bg.visible = false if @rb_bg && !@rb_bg.disposed?
      end
    end
  end

  def update_cursor_rect
    self.cursor_rect.empty
    return unless @rb_choice_hl && !@rb_choice_hl.disposed?
    if @index >= 0 && @index < @rb_choice_ys.size && @contents_showing
      cw = [self.width - 20, 40].max
      ch = @rb_choice_h - 4
      if !@rb_choice_hl.bitmap || @rb_choice_hl.bitmap.disposed? ||
         @rb_choice_hl.bitmap.width != cw || @rb_choice_hl.bitmap.height != ch
        @rb_choice_hl.bitmap.dispose if @rb_choice_hl.bitmap && !@rb_choice_hl.bitmap.disposed?
        @rb_choice_hl.bitmap = RB::UI::HiRes.bitmap(cw, ch)
        RB::UI::Draw.brush_focus(@rb_choice_hl.bitmap, 0, 0, cw, ch, scar_w: [cw * 0.24, 48].min.round)
      end
      @rb_choice_hl.x = self.x + (@rb_book_mode ? 14 : 10)
      @rb_choice_hl.y = self.y + 16 + @rb_choice_ys[@index] + 2
      @rb_choice_hl.opacity = self.contents_opacity
      @rb_choice_hl.visible = self.visible
    else
      @rb_choice_hl.visible = false
    end
  end

  private

  def rb_mouse_message(vp)
    return if @fade_in || @fade_out || self.contents_opacity <= 0
    return unless @contents_showing
    cmax = $game_temp ? $game_temp.choice_max.to_i : 0
    if cmax <= 0
      Input.rb_emit_c if RB.mouse_click?
      return
    end
    return unless self.active && @item_max && @item_max > 0 && @index && @index >= 0
    rx, ry = rb_mouse_rel(vp)
    return unless rx
    ch = @rb_choice_h
    picked = @rb_choice_ys.index { |cy| ry >= cy && ry < cy + ch }
    rb_mouse_pick(picked) if picked && picked < [cmax, @item_max].min
  end
end
