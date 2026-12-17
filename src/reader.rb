# frozen_string_literal: true
# 《雨血：死镇 Remastered》v0.3.1 对白回看插件（F1开启，Esc/F1关闭）
# 全面接入 RB::UI 水墨古卷视觉体系：记录说话者与头像、过滤纯选项、连续平滑阅读
module DialogueBacklog
  MAX = 80
  VIS = 11
  RH  = 27

  @log = []
  @prev = {}
  @fc = {}
  @tr = {}
  @last_id = nil
  @last_fc = -9
  @open = false

  def self.clear
    @log.clear
    @last_id = nil
    @last_fc = -9
  end

  def self.entries
    @log
  end

  def self.resolve_speaker_and_portrait
    raw = (defined?($mes_name) && $mes_name.is_a?(String) && !$mes_name.empty?) ? $mes_name.dup : nil
    return [nil, nil] unless raw
    mapped = ($game_temp && $game_temp.respond_to?(:namebmp) && $game_temp.namebmp) ? $game_temp.namebmp[raw] : nil
    fname = mapped || raw
    path = "Graphics/Heads/#{fname}.png"
    portrait = FileTest.exist?(path) ? path : nil
    # 无剧透说话人解析：已知主角编码 1/1-2/1-3/1-4 标为“魂”；其余纯数字头像编码不打印成丑陋数字姓名，仅保留头像
    speaker = if %w[1 1-2 1-3 1-4].include?(raw)
                '魂'
              elsif raw =~ /\A\d+(?:[-_]\d+)?\z/
                nil
              else
                raw
              end
    [speaker, portrait]
  end

  # 采集并清洗对白：截取选项前文本，跳过纯选项与空白，可靠保存说话者与头像
  def self.record
    raw = $game_temp && $game_temp.message_text
    return unless raw.is_a?(String) && !raw.empty?
    fc = Graphics.frame_count
    return if raw.object_id == @last_id && fc == @last_fc
    @last_id = raw.object_id
    @last_fc = fc

    lines = raw.split(/\r?\n/)
    if $game_temp.choice_max.to_i > 0
      cs = $game_temp.choice_start.to_i
      return if cs <= 0
      lines = lines[0, cs] || []
    end

    t = lines.join("\n")
    2.times { t.gsub!(/\\v\[(\d+)\]/i) { $game_variables ? $game_variables[$1.to_i].to_s : '' } }
    t.gsub!(/\\n\[(\d+)\]/i) { (a = $game_actors && $game_actors[$1.to_i]) ? a.name.to_s : '' }
    t.gsub!('\\\\', "\x01")
    t.gsub!(/\\[a-z]+\[[^\]]*\]/i, '')
    t.gsub!(/\\([g.!|^><$])/i, '')
    t.gsub!(/[\x00\x02-\x08\x0b-\x1f]/, '')
    t.tr!("\x01", '\\')
    t.gsub!(/[ \t]+\n/, "\n")
    t.sub!(/\A[\r\n]+/, '')
    t.sub!(/[\r\n]+\z/, '')
    return if t.gsub(/[\s\u3000]+/, '').empty?

    speaker, portrait = resolve_speaker_and_portrait
    @log << { text: t, speaker: speaker, portrait: portrait }
    @log.shift while @log.size > MAX
  end

  def self.kdown?(sc)
    s = Input.raw_key_states
    v = s.is_a?(String) ? s.getbyte(sc) : s[sc]
    !!(v && v != 0)
  rescue StandardError
    false
  end

  def self.ktrig?(sc)
    fc = Graphics.frame_count
    if @fc[sc] != fc
      @fc[sc] = fc
      d = kdown?(sc)
      @tr[sc] = d && !@prev[sc]
      @prev[sc] = d
    end
    @tr[sc]
  end

  def self.check_open
    open if !@open && $scene.is_a?(Scene_Map) && !($game_temp && $game_temp.transition_processing) && ktrig?(58)
  end

  def self.wrap_all(bmp, max_w)
    body_font = defined?(RB::UI::Type) ? RB::UI::Type.font_name(:body) : RB.font
    bmp.font.name = body_font
    bmp.font.size = 16
    bmp.font.bold = false
    cw = {}
    rows = []
    @log.each_with_index do |entry, ei|
      txt = entry.is_a?(Hash) ? entry[:text].to_s : entry.to_s
      speaker = entry.is_a?(Hash) ? entry[:speaker] : nil
      portrait = entry.is_a?(Hash) ? entry[:portrait] : nil
      first = true
      txt.split("\n", -1).each do |para|
        cur = +''
        w = 0
        para.each_char do |ch|
          kw = (cw[ch] ||= bmp.text_size(ch).width)
          if !cur.empty? && w + kw > max_w
            rows << [ei, cur, first, speaker, portrait]
            first = false
            cur = ch.dup
            w = kw
          else
            cur << ch
            w += kw
          end
        end
        rows << [ei, cur, first, speaker, portrait]
        first = false
      end
    end
    rows
  end

  def self.draw(bmp, rows, sel, top)
    bmp.clear
    t = RB::UI::Theme
    bmp.fill_rect(0, 0, 640, 480, t::INK_OVERLAY)
    RB::UI::Draw.ink_wash(bmp, 36, 22, 568, 436, alpha: 242, accent: :top, torn: true)

    RB::UI::Type.draw(bmp, 60, 34, 220, 30, '对白回看', 0, size: 24, role: :inscription, color: t::PAPER_BRIGHT)
    ce = rows.empty? ? -1 : rows[sel][0]
    count_str = rows.empty? ? '0 / 0' : format('%02d / %02d', ce + 1, @log.size)
    RB::UI::Type.draw(bmp, 400, 41, 180, 22, count_str, 2, size: 13, role: :num, color: t::GOLD_MUTED)
    RB::UI::Draw.ink_divider(bmp, 58, 70, 380, 190)

    if rows.empty?
      RB::UI::Type.draw(bmp, 58, 228, 524, 28, '尚无对白记录', 1, size: 17, role: :body, color: t::PAPER_DIM)
    else
      cur_entry = @log[ce]
      cur_sp = cur_entry.is_a?(Hash) ? cur_entry[:speaker] : nil
      cur_pt = cur_entry.is_a?(Hash) ? cur_entry[:portrait] : nil
      has_side_card = !!(cur_pt || cur_sp)
      list_x = has_side_card ? 152 : 62
      list_w = has_side_card ? 416 : 506

      if has_side_card
        if cur_pt && FileTest.exist?(cur_pt)
          RB::UI::Draw.masked_portrait(bmp, 58, 92, 78, 98, cur_pt)
        end
        if cur_sp
          RB::UI::Type.draw(bmp, 56, 198, 84, 24, cur_sp, 1, size: 16, role: :heading, color: t::GOLD_TEXT)
          RB::UI::Draw.ink_divider(bmp, 66, 224, 64, 175)
        end
      end

      [VIS, rows.size - top].min.times do |i|
        idx = top + i
        ei, txt, first, sp_name, _pt = rows[idx]
        ry = 86 + i * RH
        if first && i > 0
          RB::UI::Draw.ink_divider(bmp, list_x, ry - 2, [list_w * 0.65, 220].min.round, 95)
        end
        if ei == ce
          RB::UI::Assets.blit_fit(bmp, list_x - 4, ry, list_w, RH - 2, "brushes/focus_ink_sweep.png", 155)
        end
        if idx == sel
          RB::UI::Draw.seal(bmp, list_x - 6, ry + 8, 10, 215)
          RB::UI::Draw.sword_scar(bmp, list_x + 6, ry + RH - 5, 58, 4, 215)
        end

        tx = list_x + 8
        if first
          num_col = (ei == ce) ? t::GOLD_TEXT : t::PAPER_DIM
          RB::UI::Type.draw(bmp, tx, ry + 5, 22, 18, format('%02d', ei + 1), 0, size: 12, role: :num, color: num_col)
          if sp_name && !sp_name.empty?
            label = "#{sp_name}："
            lw = RB::UI::Type.measure(bmp, label, size: 15, role: :heading).width
            RB::UI::Type.draw(bmp, tx + 24, ry + 3, lw + 4, 22, label, 0,
                              size: 15, role: :heading, color: (ei == ce ? t::GOLD_TEXT : t::GOLD_MUTED))
            tx += 26 + lw
          else
            tx += 24
          end
        else
          tx += 24
        end

        txt_col = idx == sel ? t::PAPER_BRIGHT : (ei == ce ? t::PAPER_WHITE : t::PAPER_MUTED)
        RB::UI::Type.draw(bmp, tx, ry + 3, list_x + list_w - tx, 22, txt, 0,
                          size: 16, role: :body, color: txt_col)
      end

      if rows.size > VIS
        track_h = VIS * RH - 8
        bmp.fill_rect(576, 88, 2, track_h, t::ASH_SLATE)
        th = [track_h * VIS / rows.size, 22].max
        ty = 88 + (track_h - th) * top / (rows.size - VIS)
        bmp.fill_rect(575, ty, 3, th, t::VERMILION_CORE)
      end
    end

    RB::UI::Draw.ink_divider(bmp, 58, 414, 340, 165)
    x = 62
    x += RB::UI::Draw.key_hint(bmp, x, 424, '↑↓/滚轮', '翻阅') + 16
    x += RB::UI::Draw.key_hint(bmp, x, 424, 'L/R', '翻页') + 16
    RB::UI::Draw.key_hint(bmp, x, 424, 'Esc/F1', '合卷')
  end

  def self.open
    @open = true
    vp = bmp = sp = nil
    @prev[41] = kdown?(41)
    @fc[41] = Graphics.frame_count
    @tr[41] = false
    begin
      vp = Viewport.new(0, 0, 640, 480)
      vp.z = 99999
      bmp = Bitmap.new(640, 480)
      sp = Sprite.new(vp)
      sp.bitmap = bmp
      rows = wrap_all(bmp, 326)
      mi = [rows.size - 1, 0].max
      mt = [rows.size - VIS, 0].max
      sel = mi
      top = mt
      draw(bmp, rows, sel, top)
      loop do
        Graphics.update
        Input.update
        break if ktrig?(58) || ktrig?(41) || Input.trigger?(Input::B)
        next if rows.empty?
        os, ot = sel, top
        sv = Input.respond_to?(:scroll_v) ? Input.scroll_v.to_i : 0
        if sv != 0
          d = sv * 2
          top = [[top - d, 0].max, mt].min
          sel = [[sel - d, 0].max, mi].min
        end
        sel -= 1 if Input.repeat?(Input::UP)
        sel += 1 if Input.repeat?(Input::DOWN)
        sel -= VIS if Input.repeat?(Input::L)
        sel += VIS if Input.repeat?(Input::R)
        sel = [[sel, 0].max, mi].min
        top = [[sel < top ? sel : (sel >= top + VIS ? sel - VIS + 1 : top), 0].max, mt].min
        draw(bmp, rows, sel, top) if sel != os || top != ot
      end
    ensure
      [sp, bmp, vp].each { |o| o.dispose if o && !o.disposed? }
      @open = false
    end
    Graphics.update
    Input.update
    fc = Graphics.frame_count
    [58, 41].each do |k|
      @fc[k] = fc
      @prev[k] = kdown?(k)
      @tr[k] = false
    end
  end

  def self.hook(k, m, tag, post = false, &fn)
    return unless k.method_defined?(m) && !k.method_defined?(tag)
    return if k < Window_Message && Window_Message.method_defined?(m) && !k.instance_methods(false).include?(m)
    k.send(:alias_method, tag, m)
    k.send(:define_method, m) { |*a, **kw, &b| fn.call unless post; r = send(tag, *a, **kw, &b); fn.call if post; r }
  end

  hook(Window_Message, :refresh, :_dbl_wr) { record }
  hook(Window_Message, :update, :_dbl_wu) { check_open }
  if defined?(Window_FukiMessage)
    hook(Window_FukiMessage, :refresh_create, :_dbl_fr) { record }
    hook(Window_FukiMessage, :update, :_dbl_fu) { check_open }
  end
  hook(Scene_Map, :update, :_dbl_su) { check_open }
  hook(Scene_Title, :command_new_game, :_dbl_tn) { clear }
  hook(Scene_Load, :read_save_data, :_dbl_lr, true) { clear }
end
