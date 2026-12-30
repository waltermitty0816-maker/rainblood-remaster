# frozen_string_literal: true
# 《雨血：死镇 Remastered》v0.3 统一存档与读档卷宗界面 (Task 9)
# 读档整合：自动存档 / 快速存档 / 12 手动卷宗；存档支持 12 手动卷宗与覆盖确认
# 严格保留 Window_File (tests/legacy.rb) 与 @command_window.index 0..11 / write_save_data / read_save_data (tests/slots.rb) 契约

module RB
  module UI
    module SaveSlotHelper
      SLOT_NAMES = %w[卷一 卷二 卷三 卷四 卷五 卷六 卷七 卷八 卷九 卷十 卷十一 卷十二].freeze

      class CommandProxy
        attr_reader :index
        def initialize(idx = 0, &on_change)
          @index = idx
          @on_change = on_change
        end
        def index=(v)
          nv = v.to_i
          if @index != nv
            @index = nv
            @on_change.call(nv) if @on_change
          end
        end
      end

      def self.slot_path(idx)
        case idx
        when 12 then defined?(RB::Saves) ? RB::Saves::AUTO : 'Save/Auto.rxdata'
        when 13 then defined?(RB::Saves) ? RB::Saves::QUICK : 'Save/Quick.rxdata'
        else "Save/Yuxue1_#{idx}.rxdata"
        end
      end

      def self.preview_path(idx)
        return nil if idx >= 12
        ["Save/Yuxue1_#{idx}.png", "Save/Yuxue1_#{idx}.jpg"].find { |p| FileTest.exist?(p) }
      end

      def self.slot_label(idx)
        case idx
        when 12 then '自动存档 · F8'
        when 13 then '快速存档 · F9'
        else SLOT_NAMES[idx] || "卷#{idx + 1}"
        end
      end

      def self.read_meta(idx)
        path = slot_path(idx)
        return { state: :empty, idx: idx, path: path } unless File.file?(path)

        begin
          File.open(path, 'rb') do |f|
            chars = Marshal.load(f)
            fc = Marshal.load(f)
            sys = Marshal.load(f)
            _sw = Marshal.load(f)
            _va = Marshal.load(f)
            _ss = Marshal.load(f)
            _sc = Marshal.load(f)
            actors = Marshal.load(f)
            _party = Marshal.load(f)
            _troop = Marshal.load(f)
            map = Marshal.load(f)
            _player = Marshal.load(f)

            raise 'Invalid payload' unless chars.is_a?(Array) && map.respond_to?(:map_id)
            actor1 = actors.respond_to?(:[]) ? actors[1] : nil
            lv = actor1 && actor1.respond_to?(:level) ? actor1.level : nil
            hp = actor1 && actor1.respond_to?(:hp) ? actor1.hp : nil
            mhp = actor1 && actor1.respond_to?(:maxhp) ? actor1.maxhp : nil
            sec = fc.to_i / [Graphics.frame_rate, 1].max
            {
              state: :valid,
              idx: idx,
              path: path,
              mtime: f.mtime,
              chars: chars,
              level: lv,
              hp: hp,
              maxhp: mhp,
              map_id: map.map_id,
              map_name: RB::UI.map_name(map.map_id),
              playtime: format('%02d:%02d:%02d', sec / 3600, (sec / 60) % 60, sec % 60),
              save_count: sys.respond_to?(:save_count) ? sys.save_count : 0,
              preview: preview_path(idx)
            }
          end
        rescue StandardError
          { state: :corrupt, idx: idx, path: path, mtime: (File.mtime(path) rescue nil), preview: preview_path(idx) }
        end
      end
    end

    module SaveLoadSceneBase
      LIST_X = 24
      LIST_Y = 74
      LIST_W = 206
      LIST_H = 358
      ROW_H = 34
      VISIBLE_ROWS = 9

      def run_save_load_scene(mode:)
        @mode = mode
        @display_order = (mode == :load) ? ([12, 13] + (0..11).to_a) : (0..11).to_a
        init_idx = ($game_temp.last_file_index || 0).to_i
        init_idx = 0 unless @display_order.include?(init_idx)

        @command_window = SaveSlotHelper::CommandProxy.new(init_idx) { |_nv| ensure_scroll; redraw_all }
        @latest_manual = defined?(RB::Saves) ? RB::Saves.latest_manual : 0
        @meta_cache = {}
        @display_order.each { |sid| @meta_cache[sid] = SaveSlotHelper.read_meta(sid) }

        @top_row = 0
        ensure_scroll

        @backdrop = RB::UI::Backdrop.new(10, use_shot: (mode == :save), dim_alpha: 214)
        @head_sp = Sprite.new; @head_sp.z = 50; @head_sp.bitmap = RB::UI::HiRes.bitmap(640, 72)
        @list_sp = Sprite.new; @list_sp.z = 55; @list_sp.x = LIST_X; @list_sp.y = LIST_Y; @list_sp.bitmap = RB::UI::HiRes.bitmap(LIST_W, LIST_H)
        @detail_sp = Sprite.new; @detail_sp.z = 55; @detail_sp.x = 244; @detail_sp.y = 74; @detail_sp.bitmap = RB::UI::HiRes.bitmap(372, 358)
        @foot_sp = Sprite.new; @foot_sp.z = 60; @foot_sp.y = 438; @foot_sp.bitmap = RB::UI::HiRes.bitmap(640, 42)
        @preview_sp = Sprite.new; @preview_sp.z = 65; @preview_sp.x = 266; @preview_sp.y = 92; @preview_sp.visible = false

        redraw_all
        Graphics.transition(mode == :save ? 10 : 12)
        loop do
          Graphics.update
          Input.update
          update
          break if $scene != self
        end
        Graphics.freeze
        dispose_sl_ui
      end

      def dispose_sl_ui
        if @preview_sp && !@preview_sp.disposed?
          @preview_sp.bitmap.dispose if @preview_sp.bitmap && !@preview_sp.bitmap.disposed?
          @preview_sp.dispose
        end
        [@head_sp, @list_sp, @detail_sp, @foot_sp].each do |sp|
          next unless sp && !sp.disposed?
          sp.bitmap.dispose if sp.bitmap && !sp.bitmap.disposed?
          sp.dispose
        end
        @backdrop.dispose if @backdrop
      end

      def current_pos
        @display_order.index(@command_window.index) || 0
      end

      def ensure_scroll
        pos = current_pos
        @top_row = pos if pos < @top_row
        @top_row = pos - VISIBLE_ROWS + 1 if pos >= @top_row + VISIBLE_ROWS
        max_top = [@display_order.size - VISIBLE_ROWS, 0].max
        @top_row = @top_row.clamp(0, max_top)
      end

      def sl_update
        if Input.trigger?(Input::B)
          $game_system.se_play($data_system.cancel_se)
          if @mode == :save
            if $game_temp.save_calling
              $game_temp.save_calling = false
              $scene = Scene_Map.new
              $move = 0
              return
            end
            $scene = Scene_Menu.new(4)
          else
            $scene = Scene_Title.new
          end
          return
        end

        if Input.repeat?(Input::DOWN)
          $game_system.se_play($data_system.cursor_se)
          npos = (current_pos + 1) % @display_order.size
          @command_window.index = @display_order[npos]
          return
        elsif Input.repeat?(Input::UP)
          $game_system.se_play($data_system.cursor_se)
          npos = (current_pos - 1) % @display_order.size
          @command_window.index = @display_order[npos]
          return
        elsif @mode == :load && (Input.trigger?(Input::L) || Input.trigger?(Input::R))
          $game_system.se_play($data_system.cursor_se)
          @command_window.index = (@command_window.index >= 12) ? @latest_manual : 12
          return
        elsif Input.trigger?(Input::C)
          on_slot_decision
          return
        end

        sl_mouse
      end

      def sl_mouse
        return unless RB.option('Mouse', true) && Input.rb_mouse_in?
        mx, my = Input.mouse_x, Input.mouse_y
        if mx.between?(LIST_X + 6, LIST_X + LIST_W - 6) && my.between?(LIST_Y + 12, LIST_Y + 12 + VISIBLE_ROWS * ROW_H - 1)
          pos = @top_row + (my - (LIST_Y + 12)) / ROW_H
          if pos.between?(0, @display_order.size - 1)
            sid = @display_order[pos]
            if Input.rb_mouse[2] && sid != @command_window.index
              $game_system.se_play($data_system.cursor_se)
              @command_window.index = sid
            end
            if RB.mouse_click?
              RB.consume_click
              @command_window.index = sid
              on_slot_decision
              return
            end
          end
        end

        if mx.between?(488, 598) && my.between?(388, 422) && RB.mouse_click?
          RB.consume_click
          on_slot_decision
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
        title = @mode == :save ? '封存卷轴 · 存档' : '启封旧卷 · 读档'
        sub = @mode == :save ? '择一卷宗封存当下江湖行迹（若已有旧录则提示覆盖）' : '包含自动档、快速档及十二手动卷宗'
        RB::UI::Type.draw(b, 28, 12, 220, 30, title, 0, size: 22, role: :inscription, color: t::PAPER_BRIGHT)
        RB::UI::Type.draw(b, 28, 44, 540, 20, sub, 0, size: 12, role: :body, color: t::PAPER_MUTED)
        RB::UI::Draw.ink_divider(b, 26, 66, 588)
      end

      def redraw_list
        b = @list_sp.bitmap
        b.clear
        t = RB::UI::Theme
        w, h = b.width, b.height
        # 开放左界墨雾（34%/66% 非对称卷轴，绝不画四边闭框）
        RB::UI::Assets.blit_fit(b, 0, 0, w, h, "textures/ink_vignette_side.png", 105)

        VISIBLE_ROWS.times do |row|
          pos = @top_row + row
          break if pos >= @display_order.size
          sid = @display_order[pos]
          meta = @meta_cache[sid] || { state: :empty }
          ry = 12 + row * ROW_H
          sel = (sid == @command_window.index)
          RB::UI::Draw.brush_focus(b, 4, ry, w - 8, ROW_H - 2, danger: (meta[:state] == :corrupt), scar_w: 56) if sel

          col = case meta[:state]
                when :corrupt then t::VERMILION_TEXT
                when :empty   then (sel ? t::PAPER_WHITE : t::PAPER_DIM)
                else (sel ? t::PAPER_BRIGHT : t::PAPER_WHITE)
                end
          RB::UI::Type.draw(b, 18, ry + 4, 122, 24, SaveSlotHelper.slot_label(sid), 0,
                            size: 14, role: sid >= 12 ? :ui : :heading, color: col)

          tag, tag_col = if meta[:state] == :corrupt
                           ['损毁', t::VERMILION_TEXT]
                         elsif meta[:state] == :empty
                           ['空卷', t::PAPER_DIM]
                         elsif sid < 12 && sid == @latest_manual && File.file?(meta[:path])
                           ['最新', t::GOLD_TEXT]
                         elsif meta[:level]
                           ["Lv.#{meta[:level]}", t::ASH_MIST]
                         else
                           ['已录', t::PAPER_MUTED]
                         end
          RB::UI::Type.draw(b, w - 58, ry + 5, 48, 22, tag, 2, size: 12, role: :num, color: tag_col)
        end
        RB::UI::Type.draw(b, 12, h - 22, w - 24, 16, "#{current_pos + 1} / #{@display_order.size}", 2,
                          size: 11, role: :num, color: t::PAPER_DIM)
      end

      def redraw_detail
        b = @detail_sp.bitmap
        b.clear
        t = RB::UI::Theme
        w, h = b.width, b.height
        RB::UI::Draw.ink_wash(b, 0, 0, w, h, alpha: 218, accent: :top, torn: true)

        sid = @command_window.index
        meta = @meta_cache[sid] || { state: :empty }

        if @preview_sp.bitmap && !@preview_sp.bitmap.disposed?
          @preview_sp.bitmap.dispose
          @preview_sp.bitmap = nil
        end
        @preview_sp.visible = false

        # 柔边预览景图（328×182，12px 羽化融入古卷，彻底消除 1px 灰硬框）
        pw, ph = 328, 182
        px, py = 22, 18
        if meta[:state] == :valid && meta[:preview]
          begin
            raw = Bitmap.new(meta[:preview])
            pb = RB::UI::HiRes.bitmap(pw, ph)
            pb.stretch_blt(Rect.new(0, 0, pw, ph), raw, Rect.new(0, 0, raw.width, raw.height))
            raw.dispose
            RB::UI::Draw.fade_edges(pb, 12, 10)
            @preview_sp.bitmap = pb
            @preview_sp.visible = true
          rescue StandardError
            RB::UI::Draw.ink_wash(b, px, py, pw, ph, alpha: 165, accent: :none)
            RB::UI::Type.draw(b, px, py + 76, pw, 24, '卷首景图无法识别', 1, size: 13, role: :body, color: t::PAPER_DIM)
          end
        else
          RB::UI::Draw.ink_wash(b, px, py, pw, ph, alpha: 155, accent: :none)
          RB::UI::Assets.blit_fit(b, px, py, pw, ph, "textures/rice_paper_tile.png", 22)
          fallback_msg = case meta[:state]
                         when :corrupt then '档案损坏或格式异常'
                         when :empty   then '空卷待书'
                         else (sid >= 12 ? (sid == 12 ? '行旅自动留影存档' : '江湖随身快速存档') : '暂无随卷景图')
                         end
          RB::UI::Type.draw(b, px, py + 76, pw, 26, fallback_msg, 1, size: 15, role: :heading,
                            color: meta[:state] == :corrupt ? t::VERMILION_TEXT : t::PAPER_MUTED)
        end

        iy = 210
        RB::UI::Draw.ink_divider(b, 20, iy - 6, w - 40)

        case meta[:state]
        when :empty
          RB::UI::Type.draw(b, 22, iy + 8, w - 44, 28, SaveSlotHelper.slot_label(sid), 0, size: 20, role: :inscription, color: t::PAPER_BRIGHT)
          msg = @mode == :save ? '此卷尚空，可直接封存当前行旅进度。' : '此卷未曾入墨，无法启封。'
          RB::UI::Type.draw(b, 22, iy + 46, w - 44, 48, msg, 0, size: 14, role: :body, color: t::PAPER_MUTED, wrap: true)
        when :corrupt
          RB::UI::Draw.badge(b, 22, iy + 8, '卷轴损毁', active: true, danger: true, color: t::VERMILION_TEXT)
          RB::UI::Type.draw(b, 22, iy + 42, w - 44, 60,
                            '该存档文件已损坏或非有效封卷数据。请改选其余完整卷宗，当前进度不会受此影响。',
                            0, size: 13, role: :body, color: t::PAPER_WHITE, wrap: true)
        else
          RB::UI::Type.draw(b, 22, iy + 4, 210, 26, meta[:map_name].to_s, 0, size: 18, role: :inscription, color: t::PAPER_BRIGHT)
          if sid < 12 && sid == @latest_manual
            RB::UI::Draw.badge(b, w - 78, iy + 6, '最新', active: true, color: t::GOLD_TEXT)
          end
          stat_line = meta[:level] ? "魂 · Lv.#{meta[:level]}    生命 #{meta[:hp]}/#{meta[:maxhp]}" : '侠客档案'
          RB::UI::Type.draw(b, 22, iy + 36, w - 44, 22, stat_line, 0, size: 14, role: :num, color: t::GOLD_MUTED)
          RB::UI::Type.draw(b, 22, iy + 64, 150, 20, "游历时辰：#{meta[:playtime]}", 0, size: 13, role: :num, color: t::PAPER_WHITE)
          ts = meta[:mtime] ? meta[:mtime].strftime('%Y/%m/%d %H:%M') : '--'
          RB::UI::Type.draw(b, 180, iy + 64, w - 202, 20, ts, 2, size: 12, role: :num, color: t::PAPER_MUTED)
        end

        act_ok = (@mode == :save) || (meta[:state] == :valid)
        if act_ok
          act_lbl = @mode == :save ? (meta[:state] == :empty ? '写入此卷' : '覆盖此卷') : '启封续行'
          RB::UI::Assets.blit_fit(b, w - 144, h - 44, 124, 28, "brushes/focus_ink_sweep.png", 165)
          b.fill_rect(w - 136, h - 17, 108, 1, RB::UI::Theme.with_alpha(t::GOLD_MUTED, 155))
          RB::UI::Type.draw(b, w - 144, h - 43, 124, 24, "空格 · #{act_lbl}", 1, size: 14, role: :heading, color: t::GOLD_TEXT)
        end
      end

      def redraw_foot
        b = @foot_sp.bitmap
        b.clear
        x = 28
        x += RB::UI::Draw.key_hint(b, x, 10, '↑↓', '择卷') + 12
        x += RB::UI::Draw.key_hint(b, x, 10, 'Q/W', '快切自/快档') + 12 if @mode == :load
        x += RB::UI::Draw.key_hint(b, x, 10, '空格/C', @mode == :save ? '落卷' : '读取') + 12
        RB::UI::Draw.key_hint(b, x, 10, 'Esc', '合卷')
      end
    end
  end
end

class Scene_Save
  include RB::UI::SaveLoadSceneBase

  def main
    run_save_load_scene(mode: :save)
  end

  def update
    sl_update
  end

  def on_slot_decision
    idx = @command_window.index
    rx = RB::UI::SaveSlotHelper.slot_path(idx)
    if File.file?(rx)
      ok = RB::UI::ModalConfirm.new('覆盖既有卷轴？',
                                    "【#{RB::UI::SaveSlotHelper.slot_label(idx)}】已有江湖留影，确定以当前进度覆盖？",
                                    ['覆盖', '保留'], 25000).run
      unless ok
        redraw_all
        return
      end
    end

    # CR-01：手动存档走统一原子写入（写 .new -> 12 段校验 -> 轮转 .bak -> 替换主档 + 伴生档），
    # 失败时回滚 save_count/magic_number 且原槽位完好无损；预览图 rename 独立容错，不误报主档失败！
    old_count = $game_system.save_count
    old_magic = $game_system.magic_number
    saved = false
    if defined?(RB::Saves)
      saved = RB::Saves.write(rx)
    else
      begin
        Dir.mkdir('Save') unless File.directory?('Save')
        tmp = rx + '.new'
        File.open(tmp, 'wb') { |file| write_save_data(file) }
        File.rename(tmp, rx)
        saved = true
      rescue StandardError
        $game_system.save_count = old_count
        $game_system.magic_number = old_magic
        File.delete(tmp) if tmp && File.file?(tmp)
        saved = false
      end
    end

    unless saved
      $game_system.save_count = old_count
      $game_system.magic_number = old_magic
      $game_system.se_play($data_system.buzzer_se)
      RB.toast('封卷存档失败，请检查读写权限')
      return
    end

    # 预览图独立于主存档事务之外：即便预览图失败也不影响已提交的主存档
    begin
      if FileTest.exist?('Save/shot.png')
        dst_img = "Save/Yuxue1_#{idx}.png"
        File.delete(dst_img) if File.file?(dst_img)
        File.rename('Save/shot.png', dst_img)
      end
    rescue StandardError
      # 忽略预览图重命名失败，避免误报主存档保存失败
      nil
    end

    $game_system.se_play($data_system.save_se)
    $game_temp.last_file_index = idx
    RB.toast("已封存至#{RB::UI::SaveSlotHelper.slot_label(idx)}")

    if $game_temp.save_calling
      $game_temp.save_calling = false
      $scene = Scene_Map.new
      $move = 0
      return
    end
    $scene = Scene_Map.new
    $move = 0
  end
end

class Scene_Load
  include RB::UI::SaveLoadSceneBase

  def main
    run_save_load_scene(mode: :load)
  end

  def update
    sl_update
  end

  def on_slot_decision
    idx = @command_window.index
    meta = @meta_cache[idx] || RB::UI::SaveSlotHelper.read_meta(idx)
    path = RB::UI::SaveSlotHelper.slot_path(idx)

    if !FileTest.exist?(path) || meta[:state] == :corrupt
      bak_path = path + '.bak'
      if defined?(RB::Saves) && meta[:state] == :corrupt && RB::Saves.valid?(bak_path)
        $game_system.se_play($data_system.load_se)
        if RB::Saves.restore(bak_path)
          $game_temp.last_file_index = idx if $game_temp
          RB.toast("主卷损毁，已恢复#{RB::UI::SaveSlotHelper.slot_label(idx)}备份")
          return
        end
      end
      $game_system.se_play($data_system.buzzer_se)
      RB.toast(meta[:state] == :corrupt ? '卷轴损毁，未能读取' : '此卷尚空')
      return
    end

    begin
      if defined?(RB::Saves)
        $game_system.se_play($data_system.load_se)
        unless RB::Saves.restore(path)
          raise 'Restore failed'
        end
        $game_temp.last_file_index = idx if $game_temp
        RB.toast("已启封#{RB::UI::SaveSlotHelper.slot_label(idx)}")
      else
        $game_system.se_play($data_system.load_se)
        file = File.open(path, 'rb')
        begin
          read_save_data(file)
        ensure
          file.close
        end
        $game_system.bgm_play($game_system.playing_bgm)
        $game_system.bgs_play($game_system.playing_bgs)
        $game_map.update
        $scene = Scene_Map.new
        $move = 0
      end
    rescue StandardError
      $game_system.se_play($data_system.buzzer_se)
      @meta_cache[idx] = { state: :corrupt, idx: idx, path: path, preview: meta[:preview] }
      redraw_all
      RB.toast('卷轴损毁或格式异常，当前状态已安全保留')
    end
  end
end
