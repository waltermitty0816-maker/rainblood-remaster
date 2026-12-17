# Test builds only. Load after section 104 and before 105. Ruby 1.8 compatible.
# No system input, teleportation, random overrides or event-state writes.
# Empty Fast.txt opts into 1:8 render sampling. Never benchmark that mode.
module RBPlay
  FAST = FileTest.exist?("Fast.txt")
  @log = File.open("Playtest.log","wb")
  @log.sync = true
  @started = Time.now
  @sample = @started
  @updates = @renders = @frames = @last_input = 0
  @shots = {}
  @maps = []
  @key = nil
  @rendered = false
  class << self
    attr_reader :key
    def log(text)
      @log.puts(sprintf("%06d %8.3fs %s",@updates, Time.now - @started, text))
    end

    def finish(status)
      log(status + " maps=" + @maps.join(",") + " rendered=" + @renders.to_s)
      @log.close
      File.open("Done.txt","wb") { |f| f.puts(status) }
      exit
    end

    def shot(label)
      return if @shots[label] || !@rendered
      return unless defined?(RBTest) && RBTest.respond_to?(:shot)
      @shots[label] = true
      RBTest.shot(label)
      log("shot " + label)
    rescue StandardError => e
      log("shot failed " + e.message.to_s)
    end

    def render?
      @updates += 1
      @rendered = !FAST || @updates % 8 == 0
      if @rendered
        @renders += 1
        @frames += 1
        if @frames >= 120
          now = Time.now
          interval = now - @sample
          if !FAST && interval > 0
            log(sprintf("Graphics.update/s=%.2f target=%d (includes transitions and capture time)", @frames / interval, Graphics.frame_rate))
          else
            log("QA sampled frames; not a timing measurement")
          end
          @frames = 0
          @sample = now
        end
      end
      finish("FAIL timeout") if @updates > 40000
      @rendered
    end

    def message(win, map)
      return if !win || win.instance_variable_get(:@fade_in)
      flag = win.is_a?(Window_FukiMessage) ? :@contents_showing_end : :@contents_showing
      return unless win.instance_variable_get(flag)
      choices = $game_temp.choice_max
      if choices > 0
        # Both original prompts have the desired response at zero-based index 1.
        if map == 63 && choices == 3
          label = "window"
        elsif map == 4 && choices == 2
          label = "skip_guide"
        else
          finish("FAIL unexpected choice map=#{map} count=#{choices}")
        end
        return if win.index < 0
        if win.index == 0
          @key = Input::DOWN
        elsif win.index == 1
          shot(label)
          log("confirm #{label} index=#{win.index}")
          @key = Input::C
        else
          finish("FAIL unexpected cursor #{win.index}")
        end
      else
        shot(map == 0 ? "tutorial" : sprintf("dialog_%03d",map))
        @key = Input::C
      end
    end

    def battle
      id = $game_temp.battle_troop_id
      finish("FAIL unexpected troop #{id}") unless id == 19
      @battle = true
      phase = $scene.instance_variable_get(:@phase)
      step = $scene.instance_variable_get(:@phase4_step)
      turn = $game_temp.battle_turn
      actor = $game_party.actors[0]
      state = [phase,step,turn,actor.hp,actor.sp,actor.state?(20),$game_troop.enemies.collect { |e| e.hp }]
      if @previous != state
        @previous = state
        log("T019 phase/step/turn/hp/sp/state20/enemies=" + state.inspect)
      end
      @won = true if phase == 5
      return unless @ready
      if $game_temp.message_window_showing
        message($scene.instance_variable_get(:@message_window),0)
      elsif phase == 5
        shot("victory") if $scene.instance_variable_get(:@phase5_wait_count) == 0
      elsif phase == 3
        if $scene.instance_variable_get(:@enemy_arrow)
          @key = Input::C
        elsif skill = $scene.instance_variable_get(:@skill_window)
          list = skill.instance_variable_get(:@data)
          wanted = list.collect { |s| s.id }.index(6)
          finish("FAIL missing skill 6") unless wanted
          if wanted == skill.index
            shot("skill")
            log("use skill 6")
            @key = Input::C
          elsif skill.index / 2 < wanted / 2
            @key = Input::DOWN
          elsif skill.index < wanted
            @key = Input::RIGHT
          else
            finish("FAIL unexpected skill cursor")
          end
        else
          win = $scene.instance_variable_get(:@actor_command_window)
          return unless win.active
          shot("battle")
          skill_ok = actor.skills.include?(6) && actor.skill_can_use?(6) && !actor.state?(20)
          if win.index == (skill_ok ? 1 : 0)
            @key = Input::C
          else
            @key = skill_ok ? Input::DOWN : Input::UP
          end
        end
      end
    end

    def tick
      @key = nil
      @ready = @rendered && @updates - @last_input >= 3
      if @scene != $scene
        @scene = $scene
        @switch_frame = @updates
        log("scene " + @scene.class.to_s)
      end
      case $scene
      when Scene_Title
        if @ready && @updates - @switch_frame >= 10
          win = $scene.instance_variable_get(:@command_window)
          shot("title")
          @key = win.index == 0 ? Input::C : Input::UP
        end
      when Scene_Map
        map = $game_map.map_id
        if @maps.last != map
          @maps << map
          log("map #{map} (#{$game_player.x},#{$game_player.y}) A4=#{$game_self_switches[[4,1,'A']]} S004=#{$game_switches[4]}")
        end
        if @battle && @ready && @updates - @switch_frame > 6
          shot("return")
          finish(@won ? "PASS T019 victory and map return" : "FAIL battle ended without victory")
        end
        if @ready && $game_temp.message_window_showing
          message($scene.instance_variable_get(:@message_window),map)
        end
      when Scene_Battle
        battle
      when Scene_Gameover
        finish("FAIL game over")
      end
      @last_input = @updates if @key
    rescue StandardError => e
      log(e.class.to_s + " " + e.message.to_s + " " + e.backtrace[0].to_s)
      finish("FAIL driver")
    end
  end
  log("begin Ruby " + RUBY_VERSION + " sampled=" + FAST.to_s)
end

class Interpreter
  alias rbplay_command_117 command_117
  def command_117
    RBPlay.finish("FAIL blocked C093") if @parameters[0] == 93
    rbplay_command_117
  end
end

module Graphics
  class << self
    alias rbplay_update update
    def update
      if RBPlay.render?
        rbplay_update
      else
        self.frame_count += 1
      end
    end
  end
end

module Input
  class << self
    alias rbplay_update update
    def update
      rbplay_update
      RBPlay.tick
    end
    def trigger?(button)
      RBPlay.key == button
    end
    def repeat?(button)
      RBPlay.key == button
    end
    def press?(button)
      RBPlay.key == button
    end
    def dir4
      0
    end
    def dir8
      0
    end
  end
end
