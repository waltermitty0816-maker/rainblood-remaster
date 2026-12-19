class Scene_Battle
  attr_reader :rb_auto,:rb_bars,:rb_panel
  alias rb_main_v2 main
  def main
    @rb_auto = RB.option('DefaultAutoBattle', false)
    @rb_bars=RB::EnemyBars.new
    @rb_panel=Sprite.new
    @rb_panel.bitmap=Bitmap.new(192,80)
    @rb_panel.x=428
    @rb_panel.y=380
    @rb_panel.z=12000
    rb_main_v2
  ensure
    @rb_bars.dispose
    @rb_panel.bitmap.dispose
    @rb_panel.dispose
    RB.maybe_gc if defined?(RB) && RB.respond_to?(:maybe_gc)
  end

  def rb_commands
    x,y=Input.mouse_x-428,Input.mouse_y-380
    clicked=RB.mouse_click? && x.between?(0,191) && y.between?(0,79)
    RB.consume_click if clicked
    if RB.hit?(0x75) || (clicked && y<38)
      @rb_auto=!@rb_auto
      @rb_wait=15
    end
    pick=(1..3).find{|i| RB.edge?(29+i) || RB.edge?(88+i)}
    if clicked && y>=42 && x>=42
      pick=1+(x-42)/50
    end
    if pick
      RB::FX.speed=pick
    elsif RB.hit?(0x76) || (clicked && y>=42 && x<42)
      RB::FX.speed=RB::FX.speed%3+1
    end
    speed=RB::FX.mult==3 ? 3 : RB::FX.speed
    return if @rb_last==[@rb_auto,speed]
    @rb_last=[@rb_auto,speed]
    b=@rb_panel.bitmap
    b.clear
    b.font.name=RB.font
    b.font.size=17
    b.fill_rect(0,0,192,80,Color.new(17,22,22,235))
    b.font.color=Color.new(224,197,155)
    b.draw_text(0,0,42,38,'F6',1)
    b.draw_text(0,42,42,38,'F7',1)
    b.font.color=Color.new(254,245,226)
    ink=Color.new(54,61,61)
    red=Color.new(163,51,36)
    b.fill_rect(42,3,147,33,@rb_auto ? red : ink)
    b.draw_text(42,3,147,33,@rb_auto ? '自动战斗 · 开' : '自动战斗 · 关',1)
    3.times do |i|
      x=42+i*50
      b.fill_rect(x,44,47,33,speed==i+1 ? red : ink)
      b.draw_text(x,44,47,33,"#{i+1}×",1)
    end
  end

  alias rb_update_v2 update
  def update
    rb_commands unless @phase==5
    rb_update_v2
    @rb_panel.visible= @phase!=5
    @rb_bars.update(@spriteset) if $scene==self
  end

  alias rb_manual_v2 update_phase3
  def update_phase3
    return rb_manual_v2 unless @rb_auto
    return if $game_temp.forcing_battler || $game_system.battle_interpreter.running?
    return rb_manual_v2 unless @active_battler && @active_battler.inputable?
    if @enemy_arrow || @actor_arrow || @skill_window || @item_window
      end_enemy_select if @enemy_arrow
      end_actor_select if @actor_arrow
      end_skill_select if @skill_window
      end_item_select if @item_window
      phase3_setup_command_window
    end
    @rb_wait ||= 15
    @rb_wait-=1
    return if @rb_wait>0
    @rb_wait=15
    choice=RB::Auto.choose(@active_battler,$game_troop.enemies)
    unless choice
      @rb_auto=false
      return rb_manual_v2
    end
    a=@active_battler.current_action
    a.clear
    if choice.first==:skill
      a.kind=1
      a.skill_id=choice[1]
    else
      a.kind=0
      a.basic=0
    end
    a.target_index=choice.last
    phase3_next_actor
  end
end
