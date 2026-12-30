# frozen_string_literal: true
# From tools/: python -B -c "import build as b; b.build(b.WORK/'autopilot_bench','auto_strategy',True,True,True)"
# Then run: python -B run_test.py autopilot_bench 180
# In an isolated mkxp-z test build only. Use real battlers, phase 4 and event
# commands. Skip presentation, rewards and map transfers between fixtures.
class AutoTrial < Scene_Battle
  class SilentWindow
    attr_accessor :active, :visible
    def refresh; end
    def set_text(*); end
  end

  def initialize(troop, profile, seed)
    $scene = self
    $game_temp = Game_Temp.new
    $game_system = Game_System.new
    $game_switches = Game_Switches.new
    $game_variables = Game_Variables.new
    $game_self_switches = Game_SelfSwitches.new
    $game_actors = Game_Actors.new
    $game_party = Game_Party.new
    $game_party.setup_starting_members
    $game_troop = Game_Troop.new
    @actor = $game_party.actors.first
    if profile != :base
      @actor.level = 90
      # CE12 teaches the enhanced versions without forgetting the originals.
      [35, 36, 37, 38].each { |id| @actor.learn_skill(id) }
      @actor.learn_skill(8) if [:blade, :full].include?(profile)
      @actor.maxsp += 3000 if profile == :full
      @actor.recover_all
    end
    @troop_id = $game_temp.battle_troop_id = troop
    @trace = seed.zero? && File.file?('Trace.txt')
    $game_temp.in_battle = true
    $game_troop.setup(troop)
    @help_window = @status_window = @actor_command_window = @party_command_window = SilentWindow.new
    @interpreter = $game_system.battle_interpreter
    def @interpreter.command_101
      @index += 1 while @list[@index + 1]&.code == 401
      true
    end
    def @interpreter.command_106; true; end
    srand(seed)
    setup_battle_event
    events
  end

  def events
    100.times do
      return unless @interpreter.running?
      @interpreter.update
    end
    raise "stalled troop #{@troop_id} event"
  end

  def start_phase5; @phase = 5; end
  def start_phase2; @phase = 2; end

  def fight(policy, doses = 0)
    [54, 56, 57, 59].each { |id| $game_party.gain_item(id, 9) }
    $game_party.gain_item(55, doses)
    stock = $game_party.instance_variable_get(:@items).dup
    trace = []
    60.times do
      @actor.current_action.clear
      move = policy.choose(@actor, $game_troop.enemies, doses: doses)
      if @trace
        File.open('Trace.log', 'a') do |f|
          enemies = $game_troop.enemies.map { |e| "#{e.id}/#{e.hp}" }.join(' ')
          f.puts "#{@troop_id} #{@actor.hp} #{@actor.sp} #{@actor.instance_variable_get(:@states_turn)} #{enemies} #{move.inspect}"
        end
      end
      raise "missing or illegal choice #{move.inspect}" unless move && $game_troop.enemies[move.last]
      action = @actor.current_action
      if move.first == :skill
        raise 'unavailable skill' unless @actor.skill_can_use?(move[1])
      elsif move.first == :item
        raise 'illegal medicine' unless doses > 0 && move[1] == 55 && $game_party.item_number(55) > 0
        doses -= 1
      else
        raise 'unexpected command' unless move.first == :attack
      end
      policy.assign(action, move)
      trace << "#{move.first == :attack ? 'A' : move[1]}.#{move.last}"
      start_phase4
      200.times do
        break unless @phase == 4 && !$game_temp.gameover
        update_phase4
        events
      end
      break if @phase == 5 || $game_temp.gameover
      raise 'turn did not complete' unless @phase == 2
      $game_party.clear_actions
    end
    stock.each { |id, n| raise "inventory drift #{id}" if id != 55 && $game_party.item_number(id) != n }
    [@phase == 5, trace.size, @actor.hp, @actor.sp, trace.join(' ')]
  end
end

class Scene_Intro
  alias auto_trial_load main
  def main
    raise 'test build required' unless File.read('.rainblood-build').start_with?("('auto_strategy',")
    auto_trial_load
    File.open('Playtest.log', 'w') do |log|
      log.sync = true
      trials = File.file?('Trials.txt') ? File.read('Trials.txt').to_i : 10
      [0, RB::Auto::DOSE_LIMIT].each do |doses|
        {base: [19,4,2,3,5,7,10,9,12,13,14,17], enhanced: [7,9,12,13,14,17],
         blade: [7,9,12,13,14,17], full: [12,13,14,17]}.each do |profile, troops|
          troops.each do |id|
            next if doses > 0 && ![7,12,13,14,17].include?(id)
            runs = Array.new(trials) { |seed| AutoTrial.new(id, profile, seed).fight(RB::Auto, doses) }
            wins = runs.select(&:first)
            avg = (1..3).map { |i| wins.sum { |r| r[i] }.to_f / [wins.size, 1].max }
            log.puts format('%s T%02d %d/%d turns=%.1f hp=%.0f sp=%.0f seed0=%s',
                            doses > 0 ? "med-#{profile}" : profile, id, wins.size, trials, *avg, runs[0].last)
          end
        end
      end
    end
    File.write('Done.txt', 'PASS auto strategy trials completed')
    exit
  end
end
