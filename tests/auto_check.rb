class << Input
  alias qa_raw raw_key_states
  def raw_key_states
    a=qa_raw
    a[41]=true if $game_map && [63,62,60].include?($game_map.map_id)
    a
  end
end
class << RB
  alias qa_hit hit?
  def hit?(v)
    return true if v==$test_hit
    qa_hit(v)
  end
end
class << RBPlay
  alias battle_qa battle
  def battle
    $test_hit=nil
    battle_qa
    if $scene.instance_variable_get(:@phase)==3
      @key=nil
      @cmd=(@cmd||0)+1
      if @cmd==1
        raise 'flags' unless $game_switches[60] && $game_self_switches[[60,2,"A"]] && $game_self_switches[[4,1,"A"]]
        RBCombatChecks.run(@log)
      end
      $test_hit=0x75 if [2,5,10].include?(@cmd)
      $test_hit=0x76 if [6,8].include?(@cmd)
      raise "off" if @cmd==6 && $scene.rb_auto
      if @cmd==21
        raise 'control' unless $scene.rb_auto && RB::FX.speed==3
        RBTest.shot("auto")
      end
    end
  end
end
