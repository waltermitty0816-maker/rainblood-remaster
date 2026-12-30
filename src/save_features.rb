# encoding: UTF-8
# Load after the original Scene_Save / Scene_Load methods in section 102.
# Quick and automatic saves never use the twelve manual slots or shot.jpg.
module RB
  module Saves
    QUICK = BBS_66RPG_DIR + "Quick.rxdata"
    AUTO  = BBS_66RPG_DIR + "Auto.rxdata"
    TYPES = [Array, Integer, Game_System, Game_Switches, Game_Variables,
             Game_SelfSwitches, Game_Screen, Game_Actors, Game_Party,
             Game_Troop, Game_Map, Game_Player]

    def self.latest_manual
      latest, index = nil, 0
      12.times do |i|
        path = BBS_66RPG_DIR + "Yuxue1_#{i}.rxdata"
        next unless File.file?(path)
        stamp = File.mtime(path)
        if !latest || stamp > latest
          latest, index = stamp, i
        end
      end
      index
    end

    # The on-disk format remains the original twelve consecutive Marshal
    # streams. Check the staged file before moving the last good copy.
    def self.valid?(path)
      return false unless File.file?(path)
      File.open(path, "rb") do |io|
        TYPES.each do |type|
          return false unless Marshal.load(io).is_a?(type)
        end
        io.eof?
      end
    rescue StandardError
      false
    end

    def self.write(path)
      old_count = $game_system.save_count
      old_magic = $game_system.magic_number
      stage, backup = path + ".new", path + ".bak"
      sidecar_tmp = nil
      has_ext = defined?(RB::ExtState)
      Dir.mkdir(BBS_66RPG_DIR) unless File.directory?(BBS_66RPG_DIR)
      File.open(stage, "wb") do |io|
        if has_ext
          RB::ExtState.with_suppressed_sidecar { Scene_Save.new.write_save_data(io) }
        else
          Scene_Save.new.write_save_data(io)
        end
        io.flush
      end
      raise IOError, "Primary staging validation failed" unless valid?(stage)

      # CR-02：主档校验通过后先落盘并校验伴生 JSON .new，再同代轮转 .bak 与原子替换
      sidecar_tmp = RB::ExtState.stage_sidecar(path) if has_ext
      primary_valid = File.file?(path) && valid?(path)
      if File.file?(path)
        if primary_valid
          File.delete(backup) if File.file?(backup)
          File.rename(path, backup)
        else
          # A broken primary must not replace the previous valid backup.
          File.rename(path, path + ".invalid." + Time.now.to_i.to_s)
        end
      end
      File.rename(stage, path)
      if has_ext && sidecar_tmp
        RB::ExtState.commit_sidecar(path, sidecar_tmp, rotate_bak: primary_valid)
        sidecar_tmp = nil
      end
      true
    rescue StandardError
      $game_system.save_count = old_count
      $game_system.magic_number = old_magic
      begin
        File.delete(stage) if stage && File.file?(stage)
      rescue StandardError
      end
      RB::ExtState.cleanup_stage_sidecar(sidecar_tmp) if has_ext && sidecar_tmp
      # A crash between renames also leaves a readable .bak for F8 / F9.
      begin
        File.rename(backup, path) if !File.exist?(path) && File.file?(backup)
      rescue StandardError
      end
      false
    end

    # Loading from a live map differs from the original title-only path.
    # Restore the live references if loading fails after replacing globals.
    def self.restore(path)
      old = [$game_temp, Graphics.frame_count, $game_system, $game_switches,
             $game_variables, $game_self_switches, $game_screen, $game_actors,
             $game_party, $game_troop, $game_map, $game_player, $scene, $move]
      loader = Scene_Load.new
      if old[12].is_a?(Scene_Map)
        $game_temp.last_file_index = old[0].last_file_index
      end
      File.open(path, "rb") { |io| loader.read_save_data(io) }
      $game_system.bgm_play($game_system.playing_bgm)
      $game_system.bgs_play($game_system.playing_bgs)
      $game_map.update
      $scene = Scene_Map.new
      $move = 0
      @pending = nil
      true
    rescue StandardError
      $game_temp, Graphics.frame_count, $game_system, $game_switches,
        $game_variables, $game_self_switches, $game_screen, $game_actors,
        $game_party, $game_troop, $game_map, $game_player, $scene, $move = old
      begin
        $game_system.bgm_play($game_system.playing_bgm)
        $game_system.bgs_play($game_system.playing_bgs)
      rescue StandardError
      end
      false
    end

    def self.free?
      t = $game_temp
      return false if $game_map.map_id == 63 || $game_party.actors.empty?
      return false if $game_system.save_disabled || $game_system.menu_disabled
      return false if $game_system.map_interpreter.running?
      return false if t.message_text || t.message_window_showing || t.common_event_id > 0
      return false if t.in_battle || t.battle_calling || t.shop_calling || t.name_calling
      return false if t.menu_calling || t.save_calling || t.player_transferring
      return false if t.transition_processing || t.gameover || t.to_title
      return false if $game_player.move_route_forcing || $game_player.jumping?
      return false if $game_map.scrolling? || $game_map.events.values.any? { |e| e.starting }
      true
    end

    def self.transferred
      @confirm = nil
      @pending = [$game_temp.object_id, $game_map.map_id]
      @stable = 0
    end

    def self.checkpoint
      return unless @pending
      if @pending[0] != $game_temp.object_id || @pending[1] != $game_map.map_id
        @pending = nil
        return
      end
      # The interpreter may still write switches after command 201 returns.
      # Wait for control to come back, then save only at a tile boundary.
      unless free?
        @stable = 0
        return
      end
      @stable += 1
      return if @stable < 12 || $game_player.moving? || @confirm
      @pending = nil
      return unless RB.option("AutoSave", true)
      RB.toast(write(AUTO) ? "已自动存档    F8 读取" : "自动存档失败")
    end

    def self.request(path, key, label)
      unless File.file?(path) || File.file?(path + ".bak")
        @confirm = nil
        RB.toast("暂无" + label)
        return
      end
      if !@confirm || @confirm[0] != path
        @confirm = [path, $scene.object_id, Time.now + 3]
        RB.toast("再按 " + key + " 读取" + label + "，将放弃当前进度")
        return
      end
      @confirm = nil
      if valid?(path) && restore(path)
        RB.toast("已读取" + label)
      elsif valid?(path + ".bak") && restore(path + ".bak")
        RB.toast("已恢复上一份" + label)
      else
        RB.toast("读取失败，当前进度已保留")
      end
    end

    def self.keys(title)
      if @confirm && (@confirm[1] != $scene.object_id || Time.now > @confirm[2] ||
          Input.trigger?(Input::B) || Input.trigger?(Input::C) || Input.dir4 != 0)
        @confirm = nil
      end
      quick = !title && RB.hit?(0x74)
      auto = RB.hit?(0x77)
      load_quick = RB.hit?(0x78)
      return false unless quick || auto || load_quick
      if !title && (!free? || $game_player.moving?)
        @confirm = nil
        RB.toast("请在可自由行动时停步操作")
        return false
      end
      if quick
        @confirm = nil
        RB.toast(write(QUICK) ? "已快速存档    F9 读取" : "快速存档失败")
      elsif auto
        request(AUTO, "F8", "自动存档")
      else
        request(QUICK, "F9", "快速存档")
      end
      true
    end
  end
end

class Scene_Load
  def initialize
    $game_temp = Game_Temp.new
    $game_temp.last_file_index = RB::Saves.latest_manual
  end

  alias rb_read_manual_data read_save_data
  def read_save_data(file)
    rb_read_manual_data(file)
    $game_temp.last_file_index = @command_window.index if @command_window
  end
end

class Scene_Map
  alias rb_transfer_without_checkpoint transfer_player
  def transfer_player
    old_id = $game_map.map_id
    rb_transfer_without_checkpoint
    RB::Saves.transferred if old_id != $game_map.map_id
  end

  alias rb_map_without_slot_keys update
  def update
    rb_map_without_slot_keys
    return unless $scene == self
    RB::Saves.checkpoint unless RB::Saves.keys(false)
  end
end

class Scene_Title
  alias rb_title_without_slot_keys update
  def update
    rb_title_without_slot_keys unless RB::Saves.keys(true)
  end
end

