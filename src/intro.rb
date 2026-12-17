# Only the logo and the two prologue maps have a skip prompt. Advance
# their normal event interpreters (including the parallel map-60 page)
# behind a curtain so the original switches and transfers stay intact.
module RB::Intro
  def self.part
    case $game_map.map_id
    when 63 then :logo
    when 62,60 then :story
    end
  end
  def self.active?
    !!@running
  end
  def self.free_of_questions?
    !$game_temp.message_text && !$game_temp.message_window_showing &&
      $game_temp.choice_max.to_i == 0 && $game_temp.num_input_digits_max.to_i == 0
  end
  def self.clear
    if @badge
      if !@badge.disposed?
        @badge.bitmap.dispose if @badge.bitmap && !@badge.bitmap.disposed?
        @badge.dispose
      end
      @badge=nil
    end
    @held=0
    @last_held=nil
  end
  def self.requested?
    unless part && free_of_questions?
      clear if @badge
      return false
    end
    unless @badge
      @badge=Sprite.new
      @badge.z=28000
      @badge.x=483
      @badge.y=433
      b=@badge.bitmap=Bitmap.new(141,32)
      b.fill_rect(0,0,141,32,Color.new(17,19,20,220))
      b.font.name=RB.font
      b.font.size=17
      b.draw_text(0,0,141,30,"按住 Esc 跳过",1)
      @held=0
      @last_held=nil
    end
    @held=Input.raw_key_states[41] ? @held+1 : 0
    if @held!=@last_held
      @last_held=@held
      b=@badge.bitmap
      b.fill_rect(0,29,141,3,Color.new(68,62,57))
      b.fill_rect(0,29,[141,@held*141/16].min,3,Color.new(215,85,63)) if @held>0
    end
    @held>=16 || (RB.mouse_click? && (483...624).include?(Input.mouse_x) && (433...465).include?(Input.mouse_y))
  end
  def self.advance(scene)
    group=part
    clear
    @running=true
    curtain=Sprite.new
    curtain.z=29000
    curtain.bitmap=Bitmap.new(640,480)
    curtain.bitmap.fill_rect(0,0,640,480,Color.new(0,0,0))
    Graphics.update
    Audio.se_stop
    # A bounded batch ends before the first interactive scene. No teleport,
    # no writes to the game's switches, no simulated confirm/cancel input.
    4000.times do |step|
      break if $scene!=scene || part!=group || !free_of_questions?
      yield
      Graphics.update if step%160==159
    end
  ensure
    @running=false
    if curtain
      curtain.bitmap.dispose
      curtain.dispose
    end
    Input.update
    Graphics.frame_reset
  end
end

class << Audio
  alias rb_intro_se se_play
  def se_play(*args)
    rb_intro_se(*args) unless RB::Intro.active?
  end
end

class Scene_Map
  alias rb_intro_main main
  def main
    rb_intro_main
  ensure
    RB::Intro.clear
  end
  alias rb_intro_step update
  def update
    if RB::Intro.requested?
      RB::Intro.advance(self) { rb_intro_step }
    else
      rb_intro_step
    end
  end
end
