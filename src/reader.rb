# 中文对白回看插件 (mkxp-z / Ruby 3.x / RGSS1, F1开启, Esc/F1关闭)
module DialogueBacklog
  MAX = 80; VIS = 12; RH = 28
  C = { bg: Color.new(10, 10, 13, 218), pan: Color.new(18, 19, 23, 248), bd: Color.new(72, 68, 64, 210),
        sep: Color.new(58, 56, 56, 190), div: Color.new(44, 43, 46, 175), sel: Color.new(42, 24, 24, 195),
        red: Color.new(196, 56, 46), hi: Color.new(248, 244, 236), act: Color.new(222, 216, 206),
        txt: Color.new(186, 182, 174), dim: Color.new(144, 138, 130) }
  @log = []; @prev = {}; @fc = {}; @tr = {}; @last_id = nil; @last_fc = -9; @open = false
  def self.clear; @log.clear; @last_id = nil; @last_fc = -9; end
  # 采集并清洗对白：截取选项前文本，展开V/N码，去控制码，跳过纯选择与空白
  def self.record
    raw = $game_temp && $game_temp.message_text; return unless raw.is_a?(String) && !raw.empty?
    fc = Graphics.frame_count; return if raw.object_id == @last_id && fc == @last_fc
    @last_id = raw.object_id; @last_fc = fc
    lines = raw.split(/\r?\n/)
    if $game_temp.choice_max.to_i > 0; cs = $game_temp.choice_start.to_i; return if cs <= 0; lines = lines[0, cs] || []; end
    t = lines.join("\n")
    2.times { t.gsub!(/\\v\[(\d+)\]/i) { $game_variables ? $game_variables[$1.to_i].to_s : '' } }
    t.gsub!(/\\n\[(\d+)\]/i) { (a = $game_actors && $game_actors[$1.to_i]) ? a.name.to_s : '' }
    t.gsub!('\\\\', "\x01"); t.gsub!(/\\[a-z]+\[[^\]]*\]/i, ''); t.gsub!(/\\([g.!|^><$])/i, '')
    t.gsub!(/[\x00\x02-\x08\x0b-\x1f]/, ''); t.tr!("\x01", '\\')
    t.gsub!(/[ \t]+\n/, "\n"); t.sub!(/\A[\r\n]+/, ''); t.sub!(/[\r\n]+\z/, '')
    return if t.gsub(/[\s\u3000]+/, '').empty?
    @log << t; @log.shift while @log.size > MAX
  end
  # SDL scancode 按键检测（58=F1, 41=Esc）
  def self.kdown?(sc)
    s = Input.raw_key_states; v = s.is_a?(String) ? s.getbyte(sc) : s[sc]; !!(v && v != 0)
  rescue
    false
  end
  def self.ktrig?(sc)
    fc = Graphics.frame_count; (@fc[sc] = fc; d = kdown?(sc); @tr[sc] = d && !@prev[sc]; @prev[sc] = d) if @fc[sc] != fc; @tr[sc]
  end
  def self.check_open; open if !@open && $scene.is_a?(Scene_Map) && !($game_temp && $game_temp.transition_processing) && ktrig?(58); end
  # 按字符像素宽度自动换行
  def self.wrap_all(bmp, max_w)
    bmp.font.size = 18; bmp.font.bold = false; cw = {}; rows = []
    @log.each_with_index do |entry, ei|
      first = true
      entry.split("\n", -1).each do |para|
        cur = +''; w = 0
        para.each_char do |ch|
          kw = (cw[ch] ||= bmp.text_size(ch).width)
          if !cur.empty? && w + kw > max_w
            rows << [ei, cur, first]; first = false; cur = ch.dup; w = kw
          else
            cur << ch; w += kw
          end
        end
        rows << [ei, cur, first]; first = false
      end
    end
    rows
  end
  # 暗色水墨留白+朱砂强调界面
  def self.draw(bmp, rows, sel, top)
    bmp.clear; bmp.fill_rect(0, 0, 640, 480, C[:bg])
    bmp.fill_rect(32, 22, 576, 436, C[:bd]); bmp.fill_rect(33, 23, 574, 434, C[:pan])
    bmp.fill_rect(56, 36, 4, 22, C[:red])
    bmp.font.size = 21; bmp.font.bold = true; bmp.font.color = C[:hi]; bmp.draw_text(68, 33, 180, 28, '对白回看', 0)
    ce = rows.empty? ? -1 : rows[sel][0]
    bmp.font.size = 14; bmp.font.bold = false; bmp.font.color = C[:dim]; bmp.draw_text(384, 38, 200, 22, rows.empty? ? '0 / 0' : "#{ce + 1} / #{@log.size}", 2)
    bmp.fill_rect(56, 69, 528, 1, C[:sep]); bmp.fill_rect(56, 69, 64, 1, C[:red])
    if rows.empty?
      bmp.font.size = 18; bmp.font.color = C[:dim]; bmp.draw_text(56, 232, 528, 28, '尚无对白记录', 1)
    else
      [VIS, rows.size - top].min.times do |i|
        idx = top + i; ei, txt, first = rows[idx]; ry = 80 + i * RH
        bmp.fill_rect(56, ry, 518, 1, C[:div]) if first && i > 0
        bmp.fill_rect(56, ry + 1, 518, RH - 2, C[:sel]) if ei == ce
        bmp.fill_rect(90, ry + 4, 3, RH - 8, C[:red]) if idx == sel
        (bmp.font.size = 13; bmp.font.color = ei == ce ? C[:red] : C[:dim]; bmp.draw_text(56, ry + 6, 28, 18, format('%02d', ei + 1), 2)) if first
        bmp.font.size = 18; bmp.font.color = idx == sel ? C[:hi] : (ei == ce ? C[:act] : C[:txt])
        bmp.draw_text(100, ry + 3, 472, 24, txt, 0)
      end
      (bmp.fill_rect(582, 82, 3, 332, C[:div]); th = [332 * VIS / rows.size, 24].max; bmp.fill_rect(582, 82 + (332 - th) * top / (rows.size - VIS), 3, th, C[:red])) if rows.size > VIS
    end
    bmp.fill_rect(56, 422, 528, 1, C[:sep])
    bmp.font.size = 14; bmp.font.color = C[:dim]; bmp.draw_text(56, 428, 528, 22, '↑↓ / 滚轮 翻阅    Esc / F1 关闭', 1)
  end
  # 独立小循环暂停剧情，退出吞键并释放资源
  def self.open
    @open = true; vp = bmp = sp = nil; @prev[41] = kdown?(41); @fc[41] = Graphics.frame_count; @tr[41] = false
    begin
      vp = Viewport.new(0, 0, 640, 480); vp.z = 99999; bmp = Bitmap.new(640, 480)
      bmp.font.name = (Array(Font.default_name) + ['Microsoft YaHei', 'Noto Sans CJK SC', 'SimHei']).compact.uniq
      sp = Sprite.new(vp); sp.bitmap = bmp; rows = wrap_all(bmp, 466)
      mi = [rows.size - 1, 0].max; mt = [rows.size - VIS, 0].max; sel = mi; top = mt; draw(bmp, rows, sel, top)
      loop do
        Graphics.update; Input.update
        break if ktrig?(58) || ktrig?(41) || Input.trigger?(Input::B)
        next if rows.empty?
        os, ot = sel, top; sv = Input.respond_to?(:scroll_v) ? Input.scroll_v.to_i : 0
        (d = sv * 2; top = [[top - d, 0].max, mt].min; sel = [[sel - d, 0].max, mi].min) if sv != 0
        sel -= 1 if Input.repeat?(Input::UP); sel += 1 if Input.repeat?(Input::DOWN)
        sel -= VIS if Input.repeat?(Input::L); sel += VIS if Input.repeat?(Input::R)
        sel = [[sel, 0].max, mi].min; top = [[sel < top ? sel : (sel >= top + VIS ? sel - VIS + 1 : top), 0].max, mt].min
        draw(bmp, rows, sel, top) if sel != os || top != ot
      end
    ensure
      [sp, bmp, vp].each { |o| o.dispose if o && !o.disposed? }; @open = false
    end
    Graphics.update; Input.update; fc = Graphics.frame_count; [58, 41].each { |k| @fc[k] = fc; @prev[k] = kdown?(k); @tr[k] = false }
  end
  # 无冲突挂钩：采集对白、F1入口与新游戏/读档清空
  def self.hook(k, m, tag, post = false, &fn)
    return unless k.method_defined?(m) && !k.method_defined?(tag)
    return if k < Window_Message && Window_Message.method_defined?(m) && !k.instance_methods(false).include?(m)
    k.send(:alias_method, tag, m)
    k.send(:define_method, m) { |*a, **kw, &b| fn.call unless post; r = send(tag, *a, **kw, &b); fn.call if post; r }
  end
  hook(Window_Message, :refresh, :_dbl_wr) { record }; hook(Window_Message, :update, :_dbl_wu) { check_open }
  (hook(Window_FukiMessage, :refresh_create, :_dbl_fr) { record }; hook(Window_FukiMessage, :update, :_dbl_fu) { check_open }) if defined?(Window_FukiMessage)
  hook(Scene_Map, :update, :_dbl_su) { check_open }; hook(Scene_Title, :command_new_game, :_dbl_tn) { clear }; hook(Scene_Load, :read_save_data, :_dbl_lr, true) { clear }
end
