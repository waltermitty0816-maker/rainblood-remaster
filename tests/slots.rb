# encoding: UTF-8
# Isolated integration probe. Only embedded by build.py --test slots --full.
# Exercise real serialization, scene loops, file previews, and screenshot code.
# Scripted inputs never generate keyboard or mouse events outside the runtime.
module RBSlots
  class << self
    attr_accessor :key, :manual, :target, :auto, :toast
    def log(line)
      @log.puts(line)
      @log.flush
    end

    def check(label, passed)
      raise "Failed: #{label} (#{@toast})" unless passed
      log("PASS " + label)
      @passed += 1
    end

    def press(code)
      @key = code
      if $scene.is_a?(Scene_Title)
        $scene.update
      else
        RB::Saves.keys(false)
      end
      @key = nil
    end

    def check_photo(stem, red)
      name = [stem + ".png", stem + ".jpg"].find { |p| File.file?(p) }
      raise "Missing preview " + stem unless name
      image = Bitmap.new(name)
      begin
        pixel = image.get_pixel(32, 32)
        hires_ok = (image.width == Graphics.width && image.height == Graphics.height) ||
                   (image.width == Graphics.width * 2 && image.height == Graphics.height * 2)
        check(name + " preview", hires_ok)
        # An opaque colored frame distinguishes a stale image from a real shot.
        check(name + " frame red=#{red} actual=#{pixel.red.to_i}",
              (pixel.red - red).abs <= 8)
      ensure
        image.dispose
      end
    end

    def exercise_manual
      frame = Sprite.new
      frame.bitmap = Bitmap.new(640, 480)
      @manual = true
      12.times do |i|
        red = 28 + 17 * i
        frame.bitmap.fill_rect(0, 0, 640, 480, Color.new(red, 92, 145))
        frame.bitmap.draw_text(0, 190, 640, 60, "Slot #{i+1}", 1)
        Graphics.transition(1)
        Graphics.update
        Graphics.update
        Screen.shot
        check_photo("Save/shot", red)
        Graphics.freeze
        $game_variables[10] = 201 + i
        $game_temp.last_file_index = i
        $scene = Scene_Save.new
        $scene.main
        stem = "Save/Yuxue1_#{i}"
        check("manual write #{i}", RB::Saves.valid?(stem + ".rxdata"))
        check_photo(stem, red)
        # Give the last slot a deterministically newer mtime.
        stamp = Time.at(1600000000 + 10 * i)
        File.utime(stamp, stamp, stem + ".rxdata")
      end
      frame.bitmap.dispose
      frame.dispose
      check("latest manual index 11", RB::Saves.latest_manual == 11)
      12.times do |i|
        $game_variables[10] = 0
        @target = i
        $scene = Scene_Load.new
        check("initial cursor #{i}", $game_temp.last_file_index == 11)
        $scene.main
        check("manual restore #{i}", $game_variables[10] == 201 + i)
        check("remember manual selection #{i}", $game_temp.last_file_index == i)
      end
      @manual = false
      @target = nil
      Graphics.transition(1)
    end

    def exercise_quick
      quick, auto_path = RB::Saves::QUICK, RB::Saves::AUTO
      check("manual slots initially empty", RB::Saves.latest_manual == 0)
      # Map 1 uses the actual map data and party, with its scripted cutscenes
      # removed from this synthetic fixture to isolate persistence.
      $game_map.setup(1)
      $game_map.events.clear
      $game_map.instance_variable_set(:@common_events, {})
      $game_player.moveto(9, 44)
      $game_temp = Game_Temp.new
      $game_system = Game_System.new
      $game_system.encounter_disabled = true
      $game_player.refresh
      check("free control", RB::Saves.free?)
      $game_system.save_disabled = true
      press(0x74)
      check("F5 blocked while disabled", !File.file?(quick))
      $game_system.save_disabled = false
      $game_variables[10] = 11
      press(0x74)
      check("F5 valid", RB::Saves.valid?(quick))
      $game_variables[10] = 22
      press(0x74)
      check("rotate quick backup", RB::Saves.valid?(quick+".bak"))
      $game_variables[10] = 33
      press(0x78)
      check("F9 first press", $game_variables[10] == 33)
      press(0x78)
      check("F9 restore", $game_variables[10] == 22)
      File.open(quick, "wb") { |f| f.write("truncated") }
      press(0x78)
      press(0x78)
      check("F9 backup restore", $game_variables[10] == 11)
      press(0x74)
      check("recovered primary", RB::Saves.valid?(quick))
      # Simulate an actual write failure by reserving the stage name as a
      # directory. The existing primary and save counter must remain intact.
      Dir.mkdir(quick + ".new")
      count = $game_system.save_count
      press(0x74)
      check("safe failed write", $game_system.save_count == count && RB::Saves.valid?(quick))
      Dir.rmdir(quick + ".new")
      RB::Saves.transferred
      $game_temp.message_window_showing = true
      13.times { RB::Saves.checkpoint }
      check("defer on message", !File.file?(auto_path))
      $game_temp.message_window_showing = false
      11.times { RB::Saves.checkpoint }
      check("wait for stability", !File.file?(auto_path))
      RB::Saves.checkpoint
      check("autosave", RB::Saves.valid?(auto_path))
      $game_variables[10] = 99
      $scene = Scene_Title.new
      press(0x77)
      check("F8 first press on title", $scene.is_a?(Scene_Title))
      press(0x77)
      check("F8 title restore", $scene.is_a?(Scene_Map) && $game_variables[10] == 11)
      @auto = false
      RB::Saves.transferred
      20.times { RB::Saves.checkpoint }
      check("autosave toggle", !File.file?(auto_path+".bak"))
      check("no manual side effects", Dir.glob("Save/Yuxue1*").empty?)
    end

    def run
      marker = File.open(".rainblood-build", "rb") { |f| f.read }
      raise "Not a slots test build" unless marker.index("('slots',") == 0
      raise "Save folder must be empty" unless (Dir.entries("Save") - [".",".."]).empty?
      @log = File.open("Playtest.log", "wb")
      @passed = 0
      @auto = true
      yield
      check("blocked on intro", !RB::Saves.free?)
      exercise_quick
      exercise_manual
      File.open("Done.txt","wb") { |f| f.puts("PASS #{@passed} slot tests") }
    rescue StandardError => e
      File.open("Fail.txt","wb") { |f| f.puts(e.class.to_s, e.message, e.backtrace) }
      File.open("Done.txt","wb") { |f| f.puts("FAIL " + e.message) }
    ensure
      @log.close if @log
    end
  end
end

module Input
  def self.trigger?(code)
    RBSlots.manual && code == Input::C
  end
  def self.repeat?(code)
    false
  end
  def self.dir4
    0
  end
end

module RB
  def self.hit?(code)
    RBSlots.key == code
  end
  def self.toast(text)
    RBSlots.toast = text
  end
  def self.option(key, fallback)
    key == 'AutoSave' ? RBSlots.auto : fallback
  end
end

class Scene_Load
  alias rb_slots_read_update update
  def update
    @command_window.index = RBSlots.target
    rb_slots_read_update
  end
end

class Scene_Intro
  alias rb_slots_intro main
  def main
    RBSlots.run { rb_slots_intro }
    exit
  end
end

