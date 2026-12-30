# frozen_string_literal: true
# 《雨血：死镇 Remastered》v0.4 人物志档案 (Task 15)
# 严格受真实游戏进度门控，逐阶解锁人物身份与经历；支持一键切入人物关系图谱 (Q/W)

class Scene_Characters
  LIST_X = 24
  LIST_Y = 78
  LIST_W = 208
  LIST_H = 354
  ROW_H = 36
  VISIBLE_ROWS = 9

  def initialize(selected_id = nil)
    @init_id = selected_id
  end

  def main
    @chars = RB::ExtState.unlocked_characters
    @index = @init_id ? (@chars.index { |c| c[:def][:id] == @init_id } || 0) : 0
    @top_row = 0
    ensure_scroll

    @backdrop = RB::UI::Backdrop.new(10, use_shot: true, dim_alpha: 214)
    @head_sp = Sprite.new; @head_sp.z = 50; @head_sp.bitmap = RB::UI::HiRes.bitmap(640, 76)
    @list_sp = Sprite.new; @list_sp.z = 55; @list_sp.x = LIST_X; @list_sp.y = LIST_Y; @list_sp.bitmap = RB::UI::HiRes.bitmap(LIST_W, LIST_H)
    @det_sp  = Sprite.new; @det_sp.z = 55; @det_sp.x = 244; @det_sp.y = 78; @det_sp.bitmap = RB::UI::HiRes.bitmap(372, 354)
    @foot_sp = Sprite.new; @foot_sp.z = 60; @foot_sp.y = 438; @foot_sp.bitmap = RB::UI::HiRes.bitmap(640, 42)

    redraw_all
    Graphics.transition(12)
    loop do
      Graphics.update
      Input.update
      update
      break if $scene != self
    end
    Graphics.freeze
    [@head_sp, @list_sp, @det_sp, @foot_sp].each do |sp|
      next unless sp && !sp.disposed?
      sp.bitmap.dispose if sp.bitmap && !sp.bitmap.disposed?
      sp.dispose
    end
    @backdrop.dispose if @backdrop
  end

  def update
    if Input.trigger?(Input::B)
      $game_system.se_play($data_system.cancel_se)
      $scene = Scene_Menu.new(:characters)
      return
    end

    if Input.trigger?(Input::R) || Input.trigger?(Input::L)
      $game_system.se_play($data_system.decision_se)
      cur_id = @chars[@index] ? @chars[@index][:def][:id] : 'char_soul'
      $scene = Scene_Relationships.new(cur_id)
      return
    end

    if !@chars.empty?
      if Input.repeat?(Input::DOWN)
        $game_system.se_play($data_system.cursor_se)
        @index = (@index + 1) % @chars.size
        ensure_scroll
        redraw_all
      elsif Input.repeat?(Input::UP)
        $game_system.se_play($data_system.cursor_se)
        @index = (@index - 1) % @chars.size
        ensure_scroll
        redraw_all
      end
    end
    update_mouse
  end

  # 统一绘制各角色羽化肖像（兼容 HD/Heads/Pictures/Characters 四类素材，支持分阶段隐脸剪影印）
  def self.draw_char_portrait(bmp, x, y, w, h, char_def, portrait_override: :unset, name_override: nil)
    path = (portrait_override == :unset ? char_def[:portrait] : portrait_override).to_s
    path = 'Graphics/Heads/1.png' if char_def[:id] == 'char_soul' && !FileTest.exist?(path)
    disp_name = name_override || char_def[:name]
    if !path.empty? && FileTest.exist?(path)
      crop = nil
      if path.include?('Characters/')
        # 对像素行走图采用水墨衬底 + 克制比例居中呈现，避免强行拉满导致粗糙锯齿
        raw = Bitmap.new(path)
        begin
          cw = raw.width / 4
          ch = raw.height / 4
          sr = Rect.new(0, 0, cw, ch)
          RB::UI::Draw.ink_wash(bmp, x + 4, y + 4, w - 8, h - 8, alpha: 205, accent: :none, torn: true)
          bmp.fill_rect(x + 14, y + h - 18, w - 28, 1, RB::UI::Theme.with_alpha(RB::UI::Theme::GOLD_MUTED, 110))
          scale = [(h - 24).to_f / ch, (w - 20).to_f / cw, 1.5].min
          dw = (cw * scale).round
          dh = (ch * scale).round
          dx = x + (w - dw) / 2
          dy = y + (h - 14 - dh) / 2
          bmp.stretch_blt(Rect.new(dx, dy, dw, dh), raw, sr, 245)
        ensure
          raw.dispose
        end
        return
      elsif path.include?('Pictures/')
        raw = Bitmap.new(path)
        if path.include?('thunder0')
          crop = Rect.new((raw.width * 0.68).to_i, (raw.height * 0.03).to_i,
                          (raw.width * 0.24).to_i, (raw.height * 0.30).to_i)
        else
          side = [raw.width, raw.height].min
          crop = Rect.new((raw.width - side) / 2, 0, side, side)
        end
        raw.dispose
      end
      return if RB::UI::Draw.masked_portrait(bmp, x, y, w, h, path, crop_rect: crop)
    end
    # 暂无肖像（含尚未照面之角色阶段）时的水墨剪影印，绝不提前泄脸
    RB::UI::Draw.ink_wash(bmp, x, y, w, h, alpha: 180, accent: :none)
    RB::UI::Type.draw(bmp, x, y + h / 2 - 14, w, 28, disp_name[0].to_s, 1,
                      size: 26, role: :inscription, color: RB::UI::Theme::GOLD_MUTED)
  end

  private

  def ensure_scroll
    @top_row = @index if @index < @top_row
    @top_row = @index - VISIBLE_ROWS + 1 if @index >= @top_row + VISIBLE_ROWS
    max_top = [@chars.size - VISIBLE_ROWS, 0].max
    @top_row = @top_row.clamp(0, max_top)
  end

  def update_mouse
    return unless RB.option('Mouse', true) && Input.rb_mouse_in?
    mx, my = Input.mouse_x, Input.mouse_y
    if my.between?(14, 44) && mx.between?(480, 616) && RB.mouse_click?
      RB.consume_click
      $game_system.se_play($data_system.decision_se)
      cur_id = @chars[@index] ? @chars[@index][:def][:id] : 'char_soul'
      $scene = Scene_Relationships.new(cur_id)
      return
    end
    if !@chars.empty? && mx.between?(LIST_X + 4, LIST_X + LIST_W - 4) && my.between?(LIST_Y + 10, LIST_Y + 10 + VISIBLE_ROWS * ROW_H - 1)
      idx = @top_row + (my - (LIST_Y + 10)) / ROW_H
      if idx.between?(0, @chars.size - 1) && (Input.rb_mouse[2] || RB.mouse_click?)
        RB.consume_click if RB.mouse_click?
        if idx != @index
          $game_system.se_play($data_system.cursor_se)
          @index = idx
          redraw_all
        end
      end
    end
  end

  def redraw_all
    return unless @head_sp && !@head_sp.disposed?
    redraw_head
    redraw_list
    redraw_detail
    redraw_foot
  end

  def redraw_head
    b = @head_sp.bitmap
    b.clear
    t = RB::UI::Theme
    RB::UI::Type.draw(b, 24, 12, 200, 30, '江湖人物志', 0, size: 22, role: :inscription, color: t::PAPER_BRIGHT)
    RB::UI::Type.draw(b, 24, 44, 380, 20, "已识江湖中人 #{@chars.size} / #{RB::V04Data::CHARACTERS.size} · 档案随行旅逐步显影", 0,
                      size: 12, role: :body, color: t::PAPER_MUTED)
    RB::UI::Assets.blit_fit(b, 480, 14, 136, 28, "brushes/focus_ink_sweep.png", 165)
    b.fill_rect(488, 41, 118, 1, RB::UI::Theme.with_alpha(t::GOLD_MUTED, 155))
    RB::UI::Type.draw(b, 480, 16, 136, 24, 'Q/W · 人物关系图', 1, size: 13, role: :heading, color: t::GOLD_TEXT)
    RB::UI::Draw.ink_divider(b, 22, 68, 594)
  end

  def redraw_list
    b = @list_sp.bitmap
    b.clear
    t = RB::UI::Theme
    w, h = b.width, b.height
    RB::UI::Assets.blit_fit(b, 0, 0, w, h, "textures/ink_vignette_side.png", 105)

    VISIBLE_ROWS.times do |row|
      idx = @top_row + row
      break if idx >= @chars.size
      ce = @chars[idx]
      c = ce[:def]
      ry = 10 + row * ROW_H
      sel = (idx == @index)
      RB::UI::Draw.brush_focus(b, 4, ry, w - 8, ROW_H - 2, scar_w: 58) if sel
      disp_name = ce[:name] || c[:name]
      # 右移至 x=28 避开朱砂小印，避免压住首字“左”“雷”
      RB::UI::Type.draw(b, 28, ry + 5, 122, 24, disp_name, 0, size: 14, role: :heading,
                        color: sel ? t::PAPER_BRIGHT : t::PAPER_WHITE)
      RB::UI::Type.draw(b, w - 54, ry + 6, 44, 20, "#{ce[:tier]}卷", 2, size: 11, role: :num,
                        color: sel ? t::GOLD_TEXT : t::PAPER_DIM)
    end
  end

  def redraw_detail
    b = @det_sp.bitmap
    b.clear
    t = RB::UI::Theme
    w, h = b.width, b.height
    RB::UI::Draw.ink_wash(b, 0, 0, w, h, alpha: 218, accent: :top, torn: true)

    ce = @chars[@index]
    return unless ce
    c = ce[:def]

    disp_name = ce[:name] || c[:name]
    disp_title = ce[:title] || c[:title]
    disp_portrait = ce.key?(:portrait) ? ce[:portrait] : c[:portrait]
    Scene_Characters.draw_char_portrait(b, 20, 20, 96, 121, c, portrait_override: disp_portrait, name_override: disp_name)
    RB::UI::Type.draw(b, 132, 20, w - 150, 32, disp_name, 0, size: 24, role: :inscription, color: t::PAPER_BRIGHT)
    RB::UI::Draw.badge(b, 132, 56, disp_title, active: true, color: t::GOLD_TEXT)
    first_place = RB::V04Data::PLAYABLE_MAPS[c[:first_map]] ? RB::V04Data::PLAYABLE_MAPS[c[:first_map]][:name] : '庞镇雨夜'
    RB::UI::Type.draw(b, 132, 84, w - 150, 20, "初遇地界：#{first_place}", 0, size: 12, role: :body, color: t::PAPER_MUTED)

    rels = RB::ExtState.unlocked_relationships.select { |r| r[:a] == c[:id] || r[:b] == c[:id] }
    rel_names = rels.first(2).map do |r|
      other_id = (r[:a] == c[:id]) ? r[:b] : r[:a]
      oname = RB::CharacterUnlockResolver.display_name_for(other_id)
      "#{oname}（#{r[:label]}）"
    end
    rel_line = rel_names.empty? ? '关联：暂未明朗' : "关联：#{rel_names.join('、')}"
    RB::UI::Type.draw(b, 132, 108, w - 150, 34, rel_line, 0, size: 12, role: :body, color: t::GOLD_MUTED, wrap: true)

    RB::UI::Draw.ink_divider(b, 20, 152, w - 40)
    RB::UI::Type.draw(b, 22, 162, 160, 20, '已知生平与经历', 0, size: 13, role: :heading, color: t::GOLD_TEXT)

    cy = 188
    ce[:bios].each_with_index do |tb, idx|
      break if cy > h - 34
      prefix = ce[:bios].size > 1 ? "【其#{idx + 1}】" : ''
      RB::UI::Type.draw(b, 22, cy, w - 44, 52, "#{prefix}#{tb[:bio]}", 0, size: 13, role: :body, color: t::PAPER_WHITE, wrap: true)
      cy += 50
    end
  end

  def redraw_foot
    b = @foot_sp.bitmap
    b.clear
    x = 24
    x += RB::UI::Draw.key_hint(b, x, 10, '↑↓', '择人') + 12
    x += RB::UI::Draw.key_hint(b, x, 10, 'Q/W', '人物关系图') + 12
    RB::UI::Draw.key_hint(b, x, 10, 'Esc', '合卷')
  end
end

if defined?(RB::UI::MenuRegistry)
  RB::UI::MenuRegistry.register(key: :characters, label: '人物志', hint: '翻阅已识江湖中人档案与关系脉络', order: 48) do
    $scene = Scene_Characters.new
  end
end
