# frozen_string_literal: true
# 《雨血：死镇 Remastered》v0.3 对话系统重制
# 覆盖地图气泡/书籍/选项对白（Window_FukiMessage）与战斗对白（Window_Message）

module RB
  module UI
    module DialogueHelper
      PAD_X        = 16
      PAD_Y        = 16
      LINE_H       = 27
      CHOICE_H     = 30
      FONT_SIZE    = 19
      PORTRAIT_W   = 84
      PORTRAIT_H   = 105
      PORTRAIT_GAP = 8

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

      # 剥离控制码计算纯文本宽度
      def self.plain_width(bmp, line, size = FONT_SIZE)
        s = line.gsub('\\\\', "\x01").gsub(/\\[Cc]\[\d+\]/, '').gsub(/\\[Gg]/, '').tr("\x01", '\\')
        Type.measure(bmp, s, size: size).width
      end

      # 绘制呼吸感菱形继续提示精灵位图
      def self.make_pause_bitmap
        b = Bitmap.new(14, 14)
        cx, cy = 7, 7
        (-4..4).each do |dy|
          span = 4 - dy.abs
          b.fill_rect(cx - span, cy + dy, span * 2 + 1, 1, Theme::INK_BLACK)
        end
        (-3..3).each do |dy|
          span = 3 - dy.abs
          col = dy.abs <= 1 ? Theme::VERMILION_BRIGHT : Theme::VERMILION
          b.fill_rect(cx - span, cy + dy, span * 2 + 1, 1, col)
        end
        b.fill_rect(cx, cy, 1, 1, Theme::PAPER_BRIGHT)
        b
      end

      # 绘制气泡水墨尖角位图（dir = :down 或 :up）
      def self.make_tail_bitmap(dir)
        b = Bitmap.new(18, 10)
        if dir == :down
          9.times do |y|
            hw = 8 - y
            b.fill_rect(9 - hw, y, hw * 2, 1, Theme::ASH_BORDER)
            if hw >= 2 && y < 7
              b.fill_rect(10 - hw, y, (hw - 1) * 2, 1, Theme::INK_PANEL)
            end
          end
        else
          9.times do |y|
            hw = y
            b.fill_rect(9 - hw, y + 1, [hw * 2, 2].max, 1, Theme::ASH_BORDER)
            if hw >= 2 && y > 1
              b.fill_rect(10 - hw, y + 1, (hw - 1) * 2, 1, Theme::INK_PANEL)
            end
          end
        end
        b
      end

      # 逐字绘制单行（严格保持正文 5 参数 draw_text 供测试与色值钩子识别）
      def self.draw_styled_char(contents, dx, y, line_h, ch, size, current_color, shadow: true)
        return dx if ch.nil? || ch.empty? || ch.ord < 32
        contents.font.name = Type.font_name
        contents.font.size = size
        contents.font.bold = false
        contents.font.italic = false
        cw = contents.text_size(ch).width
        if shadow
          contents.font.color = Theme::SHADOW
          contents.draw_text(Rect.new(dx + 1, y + 1, cw + 6, line_h), ch)
        end
        contents.font.color = current_color
        contents.draw_text(dx, y, cw + 6, line_h, ch)
        dx + cw
      end
    end
  end
end

# ─────────────────────────────────────────────────────────────
# 地图对话窗口（气泡 / 底部框 / 选项 / 书籍阅读模式）
# ─────────────────────────────────────────────────────────────
class Window_FukiMessage < Window_Selectable
  def initialize
    super(80, 304, 480, 160)
    self.contents = Bitmap.new(width - 32, height - 32)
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
    @rb_pause_pulse = RB::UI::Anim::Pulse.new
    @rb_prompt_lines = []
    @rb_choice_lines = []
    @rb_choice_ys = []
    @rb_pages = []
    @rb_page_idx = 0
    @rb_has_tail = false
    @rb_tail_dir = :down
    @rb_has_portrait = false
    @rb_portrait_side = :left
    @rb_book_mode = false
    @rb_text_color = RB::UI::Theme::PAPER_WHITE
    @rb_cur_y = 0
    $mes_speed = RB.setting('TextSpeed', '0').to_i.clamp(0, 2)
  end

  def dispose
    del_fukidasi
    [@rb_bg, @rb_choice_hl, @rb_pause_ind].each do |o|
      next unless o
      if o.respond_to?(:bitmap) && !o.disposed?
        o.bitmap.dispose if o.bitmap && !o.bitmap.disposed?
      end
      o.dispose unless o.disposed?
    end
    @rb_bg = nil
    @rb_choice_hl = nil
    @rb_pause_ind = nil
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
    super
  end

  def refresh_create
    DialogueBacklog.record if defined?(DialogueBacklog)
    del_fukidasi_visuals
    $mes_speed = RB.setting('TextSpeed', '0').to_i.clamp(0, 2)

    @rb_book_mode = !!($game_switches && $game_switches[50] && !$game_temp.in_battle)
    @rb_has_portrait = detect_portrait?
    @rb_has_tail = !($mes_id.nil? || $mes_id == "") && !$game_temp.in_battle && !@rb_book_mode

    prompt_raw, choice_raw, has_choice = RB::UI::DialogueHelper.prepare_text($game_temp.message_text)
    max_text_w = if @rb_book_mode
                   492
                 elsif @rb_has_tail
                   @rb_has_portrait ? 344 : 400
                 else
                   @rb_has_portrait ? 380 : 512
                 end

    dummy = self.contents
    wrapped_prompt = RB::UI::Type.wrap(dummy, prompt_raw.join("\n"), max_text_w, size: RB::UI::DialogueHelper::FONT_SIZE)
    wrapped_prompt = [] if prompt_raw.empty?

    # 书籍超长文本自动分页（普通 4 行对话不分页）
    max_lines_per_page = @rb_book_mode ? 12 : 20
    if wrapped_prompt.size > max_lines_per_page && !has_choice
      @rb_pages = wrapped_prompt.each_slice(max_lines_per_page).to_a
    else
      @rb_pages = [wrapped_prompt]
    end
    @rb_page_idx = 0
    @rb_choice_lines = choice_raw

    layout_and_render_page
  end

  def layout_and_render_page
    @rb_prompt_lines = @rb_pages[@rb_page_idx] || []
    @rb_choice_ys = []
    @rb_text_color = RB::UI::Theme::PAPER_WHITE
    self.contents.clear
    self.contents.font.name = RB::UI::Type.font_name
    self.contents.font.size = RB::UI::DialogueHelper::FONT_SIZE
    self.contents.font.color = normal_color

    # 计算实际文本宽高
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
      nw = $game_temp.num_input_digits_max.to_i * RB::UI::DialogueHelper::FONT_SIZE + 28
      max_line_w = nw if nw > max_line_w
    end

    pad_x = RB::UI::DialogueHelper::PAD_X
    pad_y = RB::UI::DialogueHelper::PAD_Y
    line_h = RB::UI::DialogueHelper::LINE_H
    choice_h = RB::UI::DialogueHelper::CHOICE_H

    prompt_h = @rb_prompt_lines.size * line_h
    divider_h = (!@rb_prompt_lines.empty? && !@rb_choice_lines.empty?) ? 8 : 0
    choices_h = @rb_choice_lines.size * choice_h
    num_h = $game_temp.num_input_variable_id.to_i > 0 ? 34 : 0

    min_w = @rb_book_mode ? 536 : (@rb_has_tail ? 156 : 420)
    win_w = [max_line_w + pad_x * 2 + 8, min_w].max
    win_w = [win_w, 588].min
    win_h = [prompt_h + divider_h + choices_h + num_h + pad_y * 2, 54].max
    win_h = [win_h, 432].min

    # 定位窗口
    place_window(win_w, win_h)

    # 重建 contents 位图（使用 16px Window padding 体系对齐 rb_mouse_rel）
    self.width = win_w
    self.height = win_h
    self.contents.dispose if self.contents && !self.contents.disposed?
    self.contents = Bitmap.new([win_w - 32, 1].max, [win_h - 32, 1].max)
    self.contents.font.name = RB::UI::Type.font_name
    self.contents.font.size = RB::UI::DialogueHelper::FONT_SIZE
    self.contents.font.color = normal_color
    self.opacity = 0
    self.back_opacity = 0

    # 绘制水墨面板背景
    @rb_bg.set(self.x, self.y, win_w, win_h,
               bg: @rb_book_mode ? RB::UI::Theme::INK_PANEL_SOLID : RB::UI::Theme::INK_PANEL,
               border: RB::UI::Theme::ASH_BORDER,
               corners: true,
               accent: @rb_book_mode ? :top : :left)

    if @rb_book_mode
      # 书籍阅读上下卷轴金线
      @rb_bg.sprite.bitmap.fill_rect(14, 6, win_w - 28, 1, RB::UI::Theme::GOLD_LINE)
      @rb_bg.sprite.bitmap.fill_rect(14, win_h - 7, win_w - 28, 1, RB::UI::Theme::GOLD_LINE)
    end

    # 设置尾巴与头像/名字牌
    setup_tail_sprite
    setup_portrait_or_nameplate

    # 计算内部文字坐标（contents 原点为 x+16, y+16）
    @rb_inner_x = pad_x - 16
    @rb_inner_y = pad_y - 16
    @rb_text_tokens = build_char_stream(@rb_prompt_lines, @rb_inner_y, line_h)

    # 预先记录选项 Y 坐标（相对 contents）
    cy = @rb_inner_y + prompt_h + divider_h
    if divider_h > 0
      RB::UI::Draw.divider(self.contents, [@rb_inner_x, 0].max, cy - 5, win_w - pad_x * 2, accent_w: 24)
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
      step = RB::UI::Anim.enabled? ? 34 : 255
      self.contents_opacity = [self.contents_opacity + step, 255].min
      sync_overlay_opacities(self.contents_opacity)
      if self.contents_opacity >= 255
        @fade_in = false
      end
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
        $game_system.se_play($data_system.decision_se)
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
          $game_system.se_play($data_system.cancel_se)
          $game_temp.choice_proc.call($game_temp.choice_cancel_type - 1)
          terminate_message
          del_fukidasi
        end
        return
      end
      if Input.trigger?(Input::C)
        if @rb_page_idx + 1 < @rb_pages.size
          $game_system.se_play($data_system.cursor_se) if $game_system && $data_system
          @rb_page_idx += 1
          layout_and_render_page
          sync_overlay_opacities(255)
          return
        end
        if $game_temp.choice_max > 0
          $game_system.se_play($data_system.decision_se)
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
      step = RB::UI::Anim.enabled? ? 56 : 255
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
    self.width = 480
    self.height = 160
    if self.contents && !self.contents.disposed?
      self.contents.dispose
    end
    self.contents = Bitmap.new(width - 32, height - 32)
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
      cw = [self.width - 24, 48].max
      ch = RB::UI::DialogueHelper::CHOICE_H - 4
      if !@rb_choice_hl.bitmap || @rb_choice_hl.bitmap.disposed? ||
         @rb_choice_hl.bitmap.width != cw || @rb_choice_hl.bitmap.height != ch
        @rb_choice_hl.bitmap.dispose if @rb_choice_hl.bitmap && !@rb_choice_hl.bitmap.disposed?
        @rb_choice_hl.bitmap = Bitmap.new(cw, ch)
        RB::UI::Draw.selection_wash(@rb_choice_hl.bitmap, 0, 0, cw, ch, accent: true)
      end
      @rb_choice_hl.x = self.x + 12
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
    if $game_temp.message_proc != nil
      $game_temp.message_proc.call
    end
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
    return unless @contents_showing
    if @contents_drawing
      return
    end
    cmax = $game_temp ? $game_temp.choice_max.to_i : 0
    if cmax <= 0
      Input.rb_emit_c if RB.mouse_click?
      return
    end
    return unless self.active && @item_max && @item_max > 0 && @index && @index >= 0
    rx, ry = rb_mouse_rel(vp)
    return unless rx
    ch = RB::UI::DialogueHelper::CHOICE_H
    picked = nil
    @rb_choice_ys.each_with_index do |cy, idx|
      if ry >= cy && ry < cy + ch
        picked = idx
        break
      end
    end
    rb_mouse_pick(picked) if picked && picked < [cmax, @item_max].min
  end

  def del_fukidasi_visuals
    @rb_bg.visible = false if @rb_bg && !@rb_bg.disposed?
    @rb_choice_hl.visible = false if @rb_choice_hl && !@rb_choice_hl.disposed?
    @rb_pause_ind.visible = false if @rb_pause_ind && !@rb_pause_ind.disposed?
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

  def detect_portrait?
    !portrait_path.nil?
  end

  def place_window(win_w, win_h)
    pw = RB::UI::DialogueHelper::PORTRAIT_W
    pgap = RB::UI::DialogueHelper::PORTRAIT_GAP

    if @rb_book_mode
      @character = nil
      @rb_has_tail = false
      self.x = (640 - win_w) / 2
      self.y = (480 - win_h) / 2
      @rb_portrait_side = :left
      return
    end

    if @rb_has_tail
      @character = get_character($mes_id)
      if @character.nil?
        @rb_has_tail = false
      else
        cx = (@character.real_x - $game_map.display_x + 64) * 32 / 128
        cy = (@character.real_y - $game_map.display_y + 64) * 32 / 128
        pos = $game_system.message_position
        if pos == 1
          @rb_has_tail = false
          bx = (640 - win_w) / 2
          by = (480 - win_h) / 2
        else
          bx = cx - win_w / 2
          if pos == 0
            by = cy - win_h - 62
            if by < 10
              @rb_tail_dir = :up
              by = cy + 28
            else
              @rb_tail_dir = :down
            end
          else
            by = cy + 28
            if by + win_h > 470
              @rb_tail_dir = :down
              by = cy - win_h - 62
            else
              @rb_tail_dir = :up
            end
          end
        end

        if @rb_has_portrait
          if bx - pgap - pw >= 8 && bx + win_w <= 632
            @rb_portrait_side = :left
          elsif bx + win_w + pgap + pw <= 632 && bx >= 8
            @rb_portrait_side = :right
          elsif cx <= 320
            @rb_portrait_side = :right
            bx = bx.clamp(8, 632 - win_w - pgap - pw)
          else
            @rb_portrait_side = :left
            bx = bx.clamp(8 + pw + pgap, 632 - win_w)
          end
        else
          bx = bx.clamp(8, 632 - win_w)
        end
        by = by.clamp(10, 470 - win_h)
        self.x = bx
        self.y = by
        return
      end
    end

    # 非气泡普通框
    @character = nil
    if @rb_has_portrait
      total_w = pw + pgap + win_w
      px = [(640 - total_w) / 2, 12].max
      @rb_portrait_side = :left
      self.x = px + pw + pgap
    else
      self.x = (640 - win_w) / 2
    end

    case $game_system.message_position
    when 0 then self.y = 18
    when 1 then self.y = (480 - win_h) / 2
    else self.y = 466 - win_h
    end
  end

  def setup_tail_sprite
    return unless @rb_has_tail && @character
    @tale = Sprite.new
    @tale.bitmap = RB::UI::DialogueHelper.make_tail_bitmap(@rb_tail_dir)
    @tale.z = self.z + 1
    position_tail
  end

  def position_tail
    return unless @tale && !@tale.disposed? && @character
    cx = (@character.real_x - $game_map.display_x + 64) * 32 / 128
    @tale.x = (cx - 9).clamp(self.x + 14, self.x + self.width - 32)
    @tale.y = (@rb_tail_dir == :down) ? (self.y + self.height - 1) : (self.y - 9)
  end

  def setup_portrait_or_nameplate
    return if $mes_name.nil? || $mes_name == ""
    path = portrait_path
    if path
      pw = RB::UI::DialogueHelper::PORTRAIT_W
      ph = RB::UI::DialogueHelper::PORTRAIT_H
      @name_contents = Sprite.new
      @name_contents.z = self.z + 1
      @name_contents.bitmap = Bitmap.new(pw + 1, ph + 1)
      raw = Bitmap.new(path)
      begin
        # 裁掉原图四周 2px 黑框后等比映入水墨头像框
        sr = raw.width > 12 && raw.height > 12 ? Rect.new(2, 2, raw.width - 4, raw.height - 4) : nil
        RB::UI::Draw.portrait_frame(@name_contents.bitmap, 0, 0, pw, ph, raw, src_rect: sr)
      ensure
        raw.dispose
      end
      position_portrait_or_nameplate
    else
      # 纯文本姓名牌（无头图角色）
      @name_contents = Sprite.new
      @name_contents.z = self.z + 1
      tmp = Bitmap.new(8, 8)
      nw = [RB::UI::Type.measure(tmp, $mes_name, size: 16, bold: true).width + 26, 68].max
      tmp.dispose
      nh = 26
      @name_contents.bitmap = Bitmap.new(nw + 1, nh + 1)
      RB::UI::Draw.panel(@name_contents.bitmap, 0, 0, nw, nh,
                         bg: RB::UI::Theme::INK_PANEL_SOLID,
                         border: RB::UI::Theme::ASH_BORDER, corners: false, accent: :left)
      @name_contents.bitmap.fill_rect(0, 0, 3, nh, RB::UI::Theme::VERMILION)
      RB::UI::Type.draw(@name_contents.bitmap, 8, 2, nw - 12, nh - 4, $mes_name, 0,
                        size: 16, color: RB::UI::Theme::GOLD_MUTED, bold: true)
      position_portrait_or_nameplate
    end
  end

  def position_portrait_or_nameplate
    return unless @name_contents && !@name_contents.disposed?
    if @rb_has_portrait
      pw = RB::UI::DialogueHelper::PORTRAIT_W
      ph = RB::UI::DialogueHelper::PORTRAIT_H
      gap = RB::UI::DialogueHelper::PORTRAIT_GAP
      px = (@rb_portrait_side == :left) ? (self.x - pw - gap) : (self.x + self.width + gap)
      py = (self.y + self.height / 2 - ph / 2).clamp(8, 472 - ph)
      @name_contents.x = px
      @name_contents.y = py
    else
      @name_contents.x = self.x + 12
      @name_contents.y = [self.y - 22, 6].max
    end
  end

  def update_follow_positions
    pos = get_fuki_pos_cached
    self.x, self.y = pos[0], pos[1]
    @rb_bg.sprite.x = self.x if @rb_bg && !@rb_bg.disposed?
    @rb_bg.sprite.y = self.y if @rb_bg && !@rb_bg.disposed?
    position_tail
    position_portrait_or_nameplate
    update_cursor_rect
  end

  def get_fuki_pos_cached
    return [self.x, self.y] unless @character
    cx = (@character.real_x - $game_map.display_x + 64) * 32 / 128
    cy = (@character.real_y - $game_map.display_y + 64) * 32 / 128
    return [self.x, self.y] if @last_char_pos == [cx, cy]
    @last_char_pos = [cx, cy]
    place_window(self.width, self.height)
    [self.x, self.y]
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
          self.contents, @dx, tok[2], RB::UI::DialogueHelper::LINE_H,
          tok[1], RB::UI::DialogueHelper::FONT_SIZE, @rb_text_color
        )
        return
      end
    end
  end

  def flush_all_tokens
    while @rb_token_idx < @rb_text_tokens.size
      draw_next_token
    end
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
        # 选项前留出菱形小标记（2参数 Rect，不干扰正文字符计数）
        RB::UI::Type.draw(self.contents, @rb_inner_x + 4, cy + 1, 16, RB::UI::DialogueHelper::CHOICE_H - 2,
                          '◆', 1, size: 11, color: RB::UI::Theme::VERMILION_DARK)
        # 绘制选项文字
        tx = @rb_inner_x + 22
        t = cl.gsub('\\\\', "\x01").gsub(/\\[Cc]\[(\d+)\]/) { "\x02[#{$1}]" }.gsub(/\\[Gg]/, '')
        col = RB::UI::Theme::PAPER_WHITE
        while (c = t.slice!(/./m)) != nil
          if c == "\x01"
            tx = RB::UI::DialogueHelper.draw_styled_char(self.contents, tx, cy + 1, RB::UI::DialogueHelper::CHOICE_H - 2, "\\", RB::UI::DialogueHelper::FONT_SIZE, col)
          elsif c == "\x02"
            t.sub!(/\[(\d+)\]/, '')
            col = RB::UI::Theme.text_color($1.to_i)
          else
            tx = RB::UI::DialogueHelper.draw_styled_char(self.contents, tx, cy + 1, RB::UI::DialogueHelper::CHOICE_H - 2, c, RB::UI::DialogueHelper::FONT_SIZE, col)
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
      @input_number_window.y = self.y + 12 + @rb_prompt_lines.size * RB::UI::DialogueHelper::LINE_H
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
    @rb_pause_ind.x = self.x + self.width - 22
    @rb_pause_ind.y = self.y + self.height - 20 + (RB::UI::Anim.enabled? ? ((t - 0.5) * 3).round : 0)
    @rb_pause_ind.opacity = (self.contents_opacity * (0.55 + 0.45 * t)).round.clamp(0, 255)
  end
end

# ─────────────────────────────────────────────────────────────
# 战斗内顶部剧情对白窗（Window_Message）
# ─────────────────────────────────────────────────────────────
class Window_Message < Window_Selectable
  def initialize
    super(56, 12, 528, 108)
    self.contents = Bitmap.new(width - 32, height - 32)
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
    prompt_raw, choice_raw, _ = RB::UI::DialogueHelper.prepare_text($game_temp.message_text)
    wrapped = RB::UI::Type.wrap(self.contents, prompt_raw.join("\n"), 484, size: RB::UI::DialogueHelper::FONT_SIZE)
    wrapped = [] if prompt_raw.empty?

    line_h = RB::UI::DialogueHelper::LINE_H
    choice_h = RB::UI::DialogueHelper::CHOICE_H
    h = [wrapped.size * line_h + choice_raw.size * choice_h + 26, 86].max
    h = [h, 152].min
    self.x = 56
    self.y = 12
    self.width = 528
    self.height = h
    self.contents.dispose if self.contents && !self.contents.disposed?
    self.contents = Bitmap.new(self.width - 32, self.height - 32)
    @rb_bg.set(self.x, self.y, self.width, self.height,
               bg: RB::UI::Theme::INK_PANEL, border: RB::UI::Theme::ASH_BORDER,
               corners: true, accent: :left)

    col = RB::UI::Theme::PAPER_WHITE
    wrapped.each_with_index do |line, li|
      dx = 4
      y = li * line_h
      s = line.gsub('\\\\', "\x01").gsub(/\\[Cc]\[(\d+)\]/) { "\x02[#{$1}]" }.gsub(/\\[Gg]/, '')
      while (c = s.slice!(/./m)) != nil
        if c == "\x01"
          dx = RB::UI::DialogueHelper.draw_styled_char(self.contents, dx, y, line_h, "\\", RB::UI::DialogueHelper::FONT_SIZE, col)
        elsif c == "\x02"
          s.sub!(/\[(\d+)\]/, '')
          col = RB::UI::Theme.text_color($1.to_i)
        else
          dx = RB::UI::DialogueHelper.draw_styled_char(self.contents, dx, y, line_h, c, RB::UI::DialogueHelper::FONT_SIZE, col)
        end
      end
    end

    cy = wrapped.size * line_h
    choice_raw.each_with_index do |cl, i|
      ry = cy + i * choice_h
      @rb_choice_ys << ry
      RB::UI::Type.draw(self.contents, 6, ry, 16, choice_h - 2, '◆', 1, size: 11, color: RB::UI::Theme::VERMILION_DARK)
      tx = 24
      col_c = RB::UI::Theme::PAPER_WHITE
      s = cl.gsub('\\\\', "\x01").gsub(/\\[Cc]\[(\d+)\]/) { "\x02[#{$1}]" }.gsub(/\\[Gg]/, '')
      while (c = s.slice!(/./m)) != nil
        if c == "\x01"
          tx = RB::UI::DialogueHelper.draw_styled_char(self.contents, tx, ry, choice_h - 2, "\\", RB::UI::DialogueHelper::FONT_SIZE, col_c)
        elsif c == "\x02"
          s.sub!(/\[(\d+)\]/, '')
          col_c = RB::UI::Theme.text_color($1.to_i)
        else
          tx = RB::UI::DialogueHelper.draw_styled_char(self.contents, tx, ry, choice_h - 2, c, RB::UI::DialogueHelper::FONT_SIZE, col_c)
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
      step = RB::UI::Anim.enabled? ? 34 : 255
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
          @rb_pause_ind.x = self.x + self.width - 22
          @rb_pause_ind.y = self.y + self.height - 20 + (RB::UI::Anim.enabled? ? ((t - 0.5) * 3).round : 0)
          @rb_pause_ind.opacity = (self.contents_opacity * (0.55 + 0.45 * t)).round.clamp(0, 255)
        end
      end
      if Input.trigger?(Input::B) && $game_temp.choice_max > 0 && $game_temp.choice_cancel_type > 0
        $game_system.se_play($data_system.cancel_se)
        $game_temp.choice_proc.call($game_temp.choice_cancel_type - 1)
        terminate_message
      end
      if Input.trigger?(Input::C)
        if $game_temp.choice_max > 0
          $game_system.se_play($data_system.decision_se)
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
      step = RB::UI::Anim.enabled? ? 56 : 255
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
      cw = self.width - 24
      ch = RB::UI::DialogueHelper::CHOICE_H - 4
      if !@rb_choice_hl.bitmap || @rb_choice_hl.bitmap.disposed? ||
         @rb_choice_hl.bitmap.width != cw || @rb_choice_hl.bitmap.height != ch
        @rb_choice_hl.bitmap.dispose if @rb_choice_hl.bitmap && !@rb_choice_hl.bitmap.disposed?
        @rb_choice_hl.bitmap = Bitmap.new(cw, ch)
        RB::UI::Draw.selection_wash(@rb_choice_hl.bitmap, 0, 0, cw, ch, accent: true)
      end
      @rb_choice_hl.x = self.x + 12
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
    ch = RB::UI::DialogueHelper::CHOICE_H
    picked = @rb_choice_ys.index { |cy| ry >= cy && ry < cy + ch }
    rb_mouse_pick(picked) if picked && picked < [cmax, @item_max].min
  end
end
