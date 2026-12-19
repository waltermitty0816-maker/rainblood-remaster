# 键盘方向/确认映射与鼠标控制 (mkxp-z RGSS1)
module Input
  @rb_forbid = 'CXZQ'
  @rb_dir = { UP => 8, DOWN => 2, LEFT => 4, RIGHT => 6 }
  @rb_sym = { UP: UP, DOWN: DOWN, LEFT: LEFT, RIGHT: RIGHT, C: C, B: B, R: R }
  @rb_map = {}; @rb_cnt = Hash.new(0); @rb_dirs = []
  @rb_mk = @rb_ak = @rb_mx = @rb_my = nil
  @rb_w_bound = @rb_sim_c = @rb_sim_b = @rb_mmoved = false
  class << self
    unless method_defined?(:rb_orig_update)
      alias rb_orig_update update
      alias rb_orig_press? press?
      alias rb_orig_trigger? trigger?
      alias rb_orig_repeat? repeat?
      alias rb_orig_dir4 dir4
    end
    # A..Z -> SDL scancode 4..29，禁用原生 CXZQ
    def rb_sc(ch)
      u = ch.to_s.upcase
      u =~ /\A[A-Z]\z/ && !@rb_forbid.include?(u) ? u.ord - 61 : nil
    end
    def rb_sync_keys
      mk = RB.setting('MoveKeys', 'WSAD').to_s.upcase
      ak = RB.setting('ActionKey', 'E').to_s.upcase
      return if mk == @rb_mk && ak == @rb_ak
      @rb_mk, @rb_ak = mk, ak
      @rb_map.clear
      [UP, DOWN, LEFT, RIGHT].each_with_index do |btn, i|
        sc = rb_sc(mk[i])
        @rb_map[btn] = sc if sc && !@rb_map.value?(sc)
      end
      ac = rb_sc(ak[0])
      @rb_map[C] = ac if ac && !@rb_map.value?(ac)
      @rb_w_bound = @rb_map.value?(26)
      @rb_cnt.clear; @rb_dirs.clear
    end
    def rb_norm(btn); btn.is_a?(Symbol) ? (@rb_sym[btn] || btn) : btn; end
    # W 绑定为新键且按下时屏蔽原 R 翻页，保留手柄/PageDown
    def rb_block_r?(b); b == R && @rb_w_bound && @rb_cnt[26] > 0; end
    def rb_emit_c; @rb_sim_c = true; end
    def rb_mouse; [@rb_mx || -1, @rb_my || -1, @rb_mmoved]; end
    def rb_mouse_in?; !respond_to?(:mouse_in_window?) || mouse_in_window?; end
    def update
      RB.begin_input
      rb_orig_update
      rb_sync_keys
      @rb_sim_c = false
      if respond_to?(:raw_key_states) && (raw = raw_key_states)
        @rb_map.each do |btn, sc|
          d = @rb_dir[btn]
          if raw[sc]
            @rb_cnt[sc] += 1
            if @rb_cnt[sc] == 1 && d
              @rb_dirs.delete(d); @rb_dirs << d
            end
          else
            @rb_dirs.delete(d) if @rb_cnt[sc] > 0 && d
            @rb_cnt[sc] = 0
          end
        end
      end
      mx = respond_to?(:mouse_x) ? mouse_x : nil
      my = respond_to?(:mouse_y) ? mouse_y : nil
      @rb_mmoved = !@rb_mx.nil? && !mx.nil? && (@rb_mx != mx || @rb_my != my)
      @rb_mx, @rb_my = mx, my
      @rb_sim_b = RB.right_click?
    end
    def press?(btn)
      b = rb_norm(btn)
      return false if rb_block_r?(b)
      (sc = @rb_map[b]) && @rb_cnt[sc] > 0 || rb_orig_press?(btn)
    end
    def trigger?(btn)
      b = rb_norm(btn)
      return false if rb_block_r?(b)
      return true if (b == C && @rb_sim_c) || (b == B && @rb_sim_b)
      (sc = @rb_map[b]) && @rb_cnt[sc] == 1 || rb_orig_trigger?(btn)
    end
    def repeat?(btn)
      b = rb_norm(btn)
      return false if rb_block_r?(b)
      c = (sc = @rb_map[b]) ? @rb_cnt[sc] : 0
      c == 1 || (c >= 18 && (c - 18) % 5 == 0) || rb_orig_repeat?(btn)
    end
    def dir4
      d = rb_orig_dir4
      d != 0 ? d : (@rb_dirs.last || 0)
    end
  end
  rb_sync_keys
end

module RB
  def self.begin_input
    @click_used=false
  end
  def self.consume_click
    @click_used=true
  end
  def self.mouse_click?
    !@click_used && option('Mouse', true) && Input.rb_mouse_in? && defined?(Input::MOUSELEFT) ? !!Input.rb_orig_trigger?(Input::MOUSELEFT) : false
  end
  def self.right_click?
    option('Mouse', true) && Input.rb_mouse_in? && defined?(Input::MOUSERIGHT) ? !!Input.rb_orig_trigger?(Input::MOUSERIGHT) : false
  end
end

class Window_Selectable
  alias rb_orig_update update unless method_defined?(:rb_orig_update)
  def update
    rb_mouse_update
    rb_orig_update
  end
  private
  def rb_mouse_update
    return if disposed? || !self.visible || !RB.option('Mouse', true) || !Input.rb_mouse_in?
    vp = self.viewport
    return if vp && !vp.visible
    return rb_mouse_message(vp) if is_a?(Window_FukiMessage) && @contents_showing_end
    return if is_a?(Window_FukiMessage)
    return rb_mouse_message(vp) if defined?(Window_Message) && is_a?(Window_Message)
    return unless self.active && @item_max && @item_max > 0 && @index && @index >= 0
    rx, ry, iw = rb_mouse_rel(vp)
    return unless rx
    cols = [@column_max.to_i, 1].max
    idx = ((ry + self.oy) / 32) * cols + [rx * cols / iw, cols - 1].min
    rb_mouse_pick(idx) if idx >= 0 && idx < @item_max
  end
  # 对话窗：无选择点击推进，有选择仅认 choice_start+index 行
  def rb_mouse_message(vp)
    return if @fade_in || @fade_out || @input_number_window || self.contents_opacity <= 0
    return if instance_variable_defined?(:@contents_showing) && !@contents_showing
    cmax = $game_temp ? $game_temp.choice_max.to_i : 0
    if cmax <= 0; Input.rb_emit_c if RB.mouse_click?; return; end
    return unless self.active && @item_max && @item_max > 0 && @index && @index >= 0
    rx, ry = rb_mouse_rel(vp)
    return unless rx
    idx = (ry + self.oy) / 32 - $game_temp.choice_start.to_i
    rb_mouse_pick(idx) if idx >= 0 && idx < [cmax, @item_max].min
  end
  def rb_mouse_rel(vp)
    iw, ih = self.width - 32, self.height - 32
    return nil if iw <= 0 || ih <= 0
    mx, my = Input.rb_mouse
    return nil if vp && (mx < vp.rect.x || my < vp.rect.y || mx >= vp.rect.x + vp.rect.width || my >= vp.rect.y + vp.rect.height)
    rx = mx - (self.x + (vp ? vp.rect.x - vp.ox : 0) + 16)
    ry = my - (self.y + (vp ? vp.rect.y - vp.oy : 0) + 16)
    rx >= 0 && ry >= 0 && rx < iw && ry < ih ? [rx, ry, iw] : nil
  end
  def rb_mouse_pick(idx)
    if RB.mouse_click?
      self.index = idx; Input.rb_emit_c
    elsif Input.rb_mouse[2] && idx != self.index
      if defined?(RB::UI::Audio)
        RB::UI::Audio.play(:cursor, source: :hover)
      elsif $game_system && $data_system
        $game_system.se_play($data_system.cursor_se)
      end
      self.index = idx
    end
  end
end
