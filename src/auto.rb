# frozen_string_literal: true
module RB
  # Only choose actions. The engine still checks costs, rolls hits and runs
  # all troop/skill events. Never sample RNG or change a live battler here.
  module Auto
    SP_ITEM = 55 # 悲鸣药. Never substitute other inventory items.
    DOSE_LIMIT = 8

    def self.choose(actor, enemies, doses: 0)
      return unless actor && actor.inputable? && enemies
      targets = enemies.each_with_index.select { |e, _| e && e.exist? && !e.hidden && e.hp > 0 }
      Plan.new(actor, targets, doses).choose unless targets.empty?
    end

    def self.assign(action, move)
      action.clear
      case move.first
      when :skill
        action.kind = 1
        action.skill_id = move[1]
      when :item
        raise ArgumentError, 'unsupported auto item' unless move[1] == SP_ITEM
        action.kind = 2
        action.item_id = SP_ITEM
      when :attack
        action.kind = action.basic = 0
      end
      action.target_index = move.last
    end

    class Plan
      HEAL = 1
      FINISHER = 7
      BLADE = 8
      PUPPETS = [15, 16, 21, 22].freeze
      SHADOWS = [9, 10].freeze

      def initialize(actor, targets, doses)
        @actor = actor
        @targets = targets
        @doses = doses
        @hp, @sp = actor.hp, actor.sp
        @counter = active?(20, 26)
        @dodge = active?(18, 24)
        @blade = active?(25)
        @available = actor.skills.select { |id| actor.skill_can_use?(id) }
        @single = [36, 3].find { |id| ready?(id) }
        @sweep = [35, 2].find { |id| ready?(id) }
        @ghost = [37, 4].find { |id| ready?(id) }
      end

      def choose
        # Resolve the original troop index even after deaths or transformations.
        enemy, @index = @targets.min_by { |e, i| [priority(e), e.hp, i] }
        if @targets.size == 1
          ending = lethal(enemy)
          return ending if ending
        end

        combo = blade_finisher(enemy)
        return combo if combo

        case enemy.id
        when 2, 3, 4 then guards(enemy)
        when 5, 6, 7 then twins(enemy)
        when *SHADOWS then shadows(enemy)
        when 12 then thunder
        when 13, 17 then substitute(enemy)
        when *PUPPETS then puppets
        when 14 then heal_if(3000) || attack
        when 24 then stranger(enemy)
        else
          heal_if(@actor.maxhp * 0.45) || strike(enemy)
        end
      end

      private

      def priority(enemy)
        return 0 if PUPPETS.include?(enemy.id) || enemy.id == 4 || enemy.id == 7
        return 2 if enemy.id == 14 # T014: break both strings before hitting the master
        1
      end

      # remove_states_auto runs just before acting. A zero-turn state will
      # expire then, while a forced state (-1) remains active.
      def active?(*ids)
        turns = @actor.instance_variable_get(:@states_turn)
        ids.any? { |id| @actor.state?(id) && turns[id] != 0 }
      end

      def cost(id) = $data_skills[id].sp_cost
      def ready?(id) = @available.include?(id)
      def cast(id) = [:skill, id, $data_skills[id].scope == 1 ? @index : 0]
      def attack = [:attack, @index]

      def heal_if(limit)
        cast(HEAL) if ready?(HEAL) && @hp <= limit && @hp < @actor.maxhp
      end

      # Check against the projected SP for combos, and recheck the actual
      # stock on the following turn before selecting any item.
      def medicine(need = 1, sp: @sp)
        return if @doses <= 0 || @actor.maxsp - sp < need || $data_items[SP_ITEM].recover_sp < need
        [:item, SP_ITEM, @actor.index] if $game_party.item_can_use?(SP_ITEM)
      end

      # CE44 rolls once for all enemies. Blood Blade raises its minimum
      # from 50000 to 150000. Allow one refill inside the three-turn buff.
      def blade_finisher(enemy)
        return unless @actor.skill_learn?(FINISHER) && @actor.maxsp >= cost(FINISHER)
        return cast(FINISHER) if @blade && ready?(FINISHER) && enemy.hp >= 50_000
        return if enemy.hp < 100_000 || PUPPETS.include?(enemy.id)
        missing = cost(FINISHER) - @sp
        return medicine(missing) if @blade && missing > 0 && @hp > 3000
        return if @hp <= 3000 || @blade || !ready?(BLADE)
        return cast(BLADE) if missing + cost(BLADE) <= 0
        cast(BLADE) if @sp >= cost(FINISHER) && medicine(missing + cost(BLADE), sp: @sp - cost(BLADE))
      end

      def counter(short: false)
        return if @counter || @dodge
        id = (short ? [6, 38] : [38, 6]).find { |sid| ready?(sid) }
        cast(id) if id
      end

      # 012.rb: conservative non-critical damage at minimum variance.
      def floor_damage(enemy, id = nil)
        if id
          s = $data_skills[id]
          return 0 if s.atk_f > 0 && @actor.hit < 100
          power = s.power + @actor.atk * s.atk_f / 100
          power -= enemy.pdef * s.pdef_f / 200 + enemy.mdef * s.mdef_f / 200
          damage = [power, 0].max * (20 + @actor.int * s.int_f / 100) / 20
          damage = damage * enemy.elements_correct(s.element_set) / 100
          variance = s.variance
        else
          damage = [@actor.atk - enemy.pdef / 2, 0].max * (20 + @actor.str) / 20
          damage = damage * enemy.elements_correct(@actor.element_set) / 100
          variance = 15
        end
        damage - damage * variance / 100
      end

      def lethal(enemy)
        # Allow for a missed basic attack only if it cannot end the run.
        if enemy.eva < 20 && enemy.hp <= floor_damage(enemy) && (@hp > 3000 || @counter || @dodge)
          return attack
        end
        return if @counter && [2, 3, 4, 5].include?(enemy.id)
        [2, 35, 3, 36].each do |id|
          next unless ready?(id) && enemy.hp <= floor_damage(enemy, id)
          next if $data_skills[id].eva_f > 0 && (enemy.eva >= 20 || @hp <= 3000)
          return cast(id)
        end
        nil
      end

      def strike(enemy)
        return cast(@single) if @single && floor_damage(enemy, @single) > floor_damage(enemy)
        attack
      end

      def guards(enemy)
        # A single basic Phantom stance can clear a whole troop. Keep SP
        # for the captain at the end of the four consecutive opening fights.
        counter(short: enemy.id != 4) || (!@counter && heal_if(2300)) ||
          (!@counter && @sp < 800 && medicine) || attack
      end

      def shadows(enemy)
        return cast(@single) if @targets.size == 1 && @single
        return cast(HEAL) if ready?(HEAL) && @hp <= 2300
        return cast(@sweep) if @sweep && @targets.all? { |e, _| e.hp <= floor_damage(e, @sweep) }
        counter(short: true) || (@sp < 800 && medicine) ||
          (@sweep && @targets.size > 1 ? cast(@sweep) : strike(enemy))
      end

      def twins(enemy)
        # Before S024, the saw usually hurts his own partner (CE17).
        # Burst just before half HP: the sleeper still has a queued idle
        # action, and the next form has 800 DEF.
        sleeping = @targets.find { |e, _| e.id == 6 }
        if sleeping
          force, slot = sleeping
          if force.hp > force.maxhp / 2 + (ready?(BLADE) ? 33_000 : 10_000) && !@blade
            return heal_if(1800) || attack
          end
          @index = slot
          return cast(BLADE) if !@blade && ready?(BLADE)
          return strike(force)
        end
        return heal_if(1200) || counter || attack if enemy.id == 5
        return cast(@single) if @single && (enemy.hp <= floor_damage(enemy, @single) || @blade)
        return cast(@ghost) if !@dodge && @ghost
        return heal_if(1000) if @hp <= 1000 && ready?(HEAL)
        refill = medicine if @sp < 1800
        return refill if refill
        return cast(BLADE) if !@blade && ready?(BLADE)
        strike(enemy)
      end

      def thunder
        # CE27 can deal 3000 direct damage. CE26 strips Ghost Step.
        heal_if(2650) || (@sp < 1700 && medicine) || counter ||
          (!@blade && ready?(BLADE) && @sp >= 2000 && cast(BLADE)) || attack
      end

      def substitute(enemy)
        # CE29–31 and CE36–38 bypass normal counterattacks.
        return cast(@ghost) if !@dodge && @ghost && @hp > 1000
        return cast(HEAL) if ready?(HEAL) && @hp <= (@dodge ? 1050 : 3000)
        refill = medicine if @sp < 1500 && enemy.hp > 35_000
        return refill if refill
        return cast(BLADE) if !@blade && ready?(BLADE) && enemy.hp > 45_000
        attack
      end

      def puppets
        heal_if(2000) || counter || (@sp < 1500 && medicine) || attack
      end

      def stranger(enemy)
        # The low-HP finisher is evadable, his scripted spin is not.
        return cast(@ghost) if !@dodge && @ghost && enemy.hp <= enemy.maxhp * 0.30
        heal_if(@dodge ? 3000 : 3700) || (@sp < 2000 && medicine) || counter ||
          (!@blade && ready?(BLADE) && cast(BLADE)) || attack
      end
    end
  end
end
