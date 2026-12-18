# frozen_string_literal: true
# 《雨血：死镇 Remastered》v0.3 江湖档案主菜单 (Task 4)
# 非对称开放构图：左侧水墨竖向卷目 + 右侧江湖人物卷宗（仅显示已实现功能，零占位空壳）

module RB
  module UI
    module MenuRegistry
      @extra_entries = []

      class << self
        # 供 v0.4 注册“地图 / 手记 / 人物志 / 关系 / 线索”，严禁展示未实装入口
        def register(key:, label:, hint:, order: 45, &handler)
          @extra_entries.reject! { |e| e[:key] == key }
          @extra_entries << { key: key, label: label, hint: hint, order: order, handler: handler }
        end

        def clear_extra
          @extra_entries.clear
        end

        def entries
          base = [
            { key: :status,   label: '人物',   hint: '审视魂的根骨、真元杀气与当前状态', order: 10 },
            { key: :item,     label: '背包',   hint: '查验随身伤药、暗器与江湖器物',     order: 20 },
            { key: :skill,    label: '技能',   hint: '研习黑伤剑招与杀气运功法门',       order: 30 },
            { key: :equip,    label: '装备',   hint: '更易兵刃护具，对比攻防消长',       order: 40 },
            { key: :save,     label: '存档',   hint: '封存此刻江湖行程于手卷之中',       order: 60 },
            { key: :settings, label: '设置',   hint: '调校视效、声韵、按键与辅助行囊',   order: 70 },
            { key: :title,    label: '返回标题', hint: '暂离死镇，退回雨夜开篇',         order: 80, danger: true },
            { key: :quit,     label: '退出游戏', hint: '收剑归鞘，结束此次运行',         order: 90, danger: true }
          ]
          (base + @extra_entries).sort_by { |e| e[:order] }
        end
      end
    end
  end
end

class Scene_Menu
  LEGACY_KEY_MAP = {
    0 => :item,
    1 => :skill,
    2 => :equip,
    3 => :status,
    4 => :save,
    5 => :title
  }.freeze

  MENU_X = 36
  MENU_Y = 74
  MENU_W = 166
  ROW_H = 38

  attr_reader :index

  def initialize(menu_index = :default)
    @init_arg = menu_index
  end

  def main
    @entries = RB::UI::MenuRegistry.entries
    @menu_y = @entries.size > 9 ? 62 : MENU_Y
    @row_h  = @entries.size > 9 ? 29 : ROW_H
    target_key = case @init_arg
                 when Symbol then (@init_arg == :default ? :status : @init_arg)
                 when Integer then LEGACY_KEY_MAP.fetch(@init_arg, :status)
                 else :status
                 end
    @index = @entries.index { |e| e[:key] == target_key } || 0

    @backdrop = RB::UI::Backdrop.new(10, use_shot: true, dim_alpha: 210)

    # 左侧开放导航托底（无闭合方框）
    @nav_bg = Sprite.new
    @nav_bg.z = 40
    @nav_bg.x = 0
    @nav_bg.y = 0
    nb = RB::UI::HiRes.bitmap(236, 480)
    RB::UI::Assets.blit_fit(nb, 0, 0, 236, 480, "textures/ink_vignette_side.png", 125)
    @nav_bg.bitmap = nb

    # 滑动枯笔聚焦印记
    @sel_sp = Sprite.new
    @sel_sp.z = 55
    @sel_sp.x = MENU_X - 10
    @sel_y = RB::UI::Anim::SmoothValue.new(row_y(@index))
    @sel_sp.y = @sel_y.current.round
    sh = [@row_h - 2, 26].max
    @sel_sp.bitmap = RB::UI::HiRes.bitmap(178, sh)
    RB::UI::Draw.brush_focus(@sel_sp.bitmap, 0, 1, 174, sh - 2, scar_w: 64)

    @nav_sp = Sprite.new
    @nav_sp.z = 70
    @nav_sp.bitmap = RB::UI::HiRes.bitmap(240, 480)

    # 右侧江湖档案卷宗（无卡片堆砌，角色为主视觉）
    @dossier_sp = Sprite.new
    @dossier_sp.z = 50
    @dossier_sp.x = 236
    @dossier_sp.y = 26
    @dossier_sp.bitmap = RB::UI::HiRes.bitmap(386, 428)

    @active = true
    @need_refresh = true
    redraw_nav
    redraw_dossier

    Graphics.transition(12)
    loop do
      Graphics.update
      Input.update
      update
      break if $scene != self
    end

    Graphics.freeze
    dispose_ui
  end

  def update
    if @sel_y.moving?
      @sel_y.step(0.36, 0.4)
      @sel_sp.y = @sel_y.current.round if @sel_sp && !@sel_sp.disposed?
    end
    return unless @active

    if Input.trigger?(Input::B)
      $game_system.se_play($data_system.cancel_se)
      $scene = Scene_Map.new
      $move = 0
      return
    end

    if Input.repeat?(Input::DOWN)
      play_cursor
      move_cursor((@index + 1) % @entries.size)
    elsif Input.repeat?(Input::UP)
      play_cursor
      move_cursor((@index - 1) % @entries.size)
    elsif Input.trigger?(Input::C)
      activate_entry(@entries[@index])
      return
    end

    update_mouse
  end

  private

  def row_y(idx)
    extra_gap = @entries[idx][:order] >= 60 ? 10 : 0
    @menu_y + idx * @row_h + extra_gap
  end

  def disabled?(entry)
    case entry[:key]
    when :status, :item, :skill, :equip
      $game_party.actors.empty?
    when :save
      !!$game_system.save_disabled
    else
      false
    end
  end

  def move_cursor(new_idx)
    return if @index == new_idx
    @index = new_idx
    @sel_y.target = row_y(@index)
    redraw_nav
    redraw_dossier
  end

  def play_cursor
    $game_system.se_play($data_system.cursor_se) if $game_system && $data_system
  end

  def update_mouse
    return unless RB.option('Mouse', true) && Input.rb_mouse_in?
    mx, my = Input.mouse_x, Input.mouse_y
    return unless mx.between?(MENU_X - 12, MENU_X + MENU_W)
    @entries.each_with_index do |entry, i|
      ry = row_y(i)
      next unless my.between?(ry, ry + @row_h - 2)
      if Input.rb_mouse[2] && i != @index
        play_cursor
        move_cursor(i)
      end
      if RB.mouse_click?
        RB.consume_click
        move_cursor(i)
        activate_entry(entry)
      end
      break
    end
  end

  def activate_entry(entry)
    return unless entry
    if disabled?(entry)
      $game_system.se_play($data_system.buzzer_se)
      return
    end
    if entry[:handler]
      $game_system.se_play($data_system.decision_se)
      entry[:handler].call
      return
    end
    case entry[:key]
    when :status
      $game_system.se_play($data_system.decision_se)
      $scene = Scene_Status.new(0)
    when :item
      $game_system.se_play($data_system.decision_se)
      $scene = Scene_Item.new
    when :skill
      $game_system.se_play($data_system.decision_se)
      $scene = Scene_Skill.new(0)
    when :equip
      $game_system.se_play($data_system.decision_se)
      $scene = Scene_Equip.new(0)
    when :save
      $game_system.se_play($data_system.decision_se)
      $scene = Scene_Save.new
    when :settings
      $game_system.se_play($data_system.decision_se)
      @active = false
      if defined?(RB::UI::SettingsOverlay)
        RB::UI::SettingsOverlay.new(24000).run
      else
        RB::UI::QuickSettingsModal.new(24000).run
      end
      @active = true
      RB::UI::Type.clear_cache
      redraw_nav
      redraw_dossier
    when :title
      $game_system.se_play($data_system.decision_se)
      @active = false
      ok = RB::UI::ModalConfirm.new('退回雨夜开篇？', '未入卷的江湖行程将会失散，确定返回标题？', ['返回', '留驻'], 25000).run
      @active = true
      if ok
        Audio.bgm_fade(800)
        Audio.bgs_fade(800)
        Audio.me_fade(800)
        $scene = Scene_Title.new
      end
    when :quit
      $game_system.se_play($data_system.decision_se)
      @active = false
      ok = RB::UI::ModalConfirm.new('收剑归鞘？', '确定就此退出《雨血：死镇》？', ['退出', '留驻'], 25000).run
      @active = true
      if ok
        Audio.bgm_fade(600)
        Audio.bgs_fade(600)
        Audio.me_fade(600)
        $scene = nil
      end
    end
  end

  def redraw_nav
    b = @nav_sp.bitmap
    b.clear
    t = RB::UI::Theme
    RB::UI::Type.draw(b, MENU_X, 24, 150, 32, '江湖卷宗', 0, size: 22, role: :inscription, color: t::GOLD_MUTED)
    RB::UI::Draw.ink_divider(b, MENU_X - 2, 58, 128, 195)

    split_drawn = false
    @entries.each_with_index do |entry, i|
      ry = row_y(i)
      if !split_drawn && entry[:order] >= 60
        RB::UI::Draw.ink_divider(b, MENU_X - 2, ry - 10, 128, 165)
        split_drawn = true
      end
      sel = (i == @index)
      dis = disabled?(entry)
      col = if dis
              t::PAPER_DIM
            elsif sel && entry[:danger]
              t::VERMILION_TEXT
            elsif sel
              t::PAPER_BRIGHT
            else
              t::PAPER_WHITE
            end
      fsz = @entries.size > 9 ? (sel ? 19 : 15) : (sel ? 22 : 18)
      RB::UI::Type.draw(b, MENU_X + (sel ? 12 : 6), ry + 1, 136, @row_h - 2, entry[:label], 0,
                        size: fsz,
                        role: sel ? :inscription : :heading,
                        color: col)
    end
    RB::UI::Type.draw(b, MENU_X, 444, 160, 20, "v#{RB::UI_VERSION}", 0, size: 11, role: :num, color: t::PAPER_DIM)
  end

  def redraw_dossier
    b = @dossier_sp.bitmap
    b.clear
    t = RB::UI::Theme
    w, h = b.width, b.height
    RB::UI::Draw.ink_wash(b, 0, 0, w, h, alpha: 214, accent: :top, torn: true)

    actor = $game_party.actors[0]
    if actor
      p_path = RB::UI.actor_portrait_path(actor)
      if p_path
        RB::UI::Draw.masked_portrait(b, 22, 22, 118, 149, p_path)
      end

      RB::UI::Type.draw(b, 156, 24, 96, 36, actor.name, 0, size: 30, role: :inscription, color: t::PAPER_BRIGHT)
      RB::UI::Type.draw(b, 232, 34, 120, 22, "#{actor.class_name} · Lv.#{actor.level}", 0, size: 14, role: :body, color: t::GOLD_MUTED)

      # 生命 / 杀气
      RB::UI::Type.draw(b, 156, 72, 46, 18, '生命', 0, size: 12, role: :body, color: t::PAPER_MUTED)
      RB::UI::Type.draw(b, 208, 70, 146, 20, "#{actor.hp} / #{actor.maxhp}", 2, size: 14, role: :num, color: t::PAPER_BRIGHT)
      hp_r = actor.maxhp > 0 ? actor.hp.to_f / actor.maxhp : 0.0
      RB::UI::Draw.bar(b, 156, 92, 198, 9, hp_r, style: :hp)

      RB::UI::Type.draw(b, 156, 112, 46, 18, '杀气', 0, size: 12, role: :body, color: t::PAPER_MUTED)
      RB::UI::Type.draw(b, 208, 110, 146, 20, "#{actor.sp} / #{actor.maxsp}", 2, size: 14, role: :num, color: t::ASH_MIST)
      sp_r = actor.maxsp > 0 ? actor.sp.to_f / actor.maxsp : 0.0
      RB::UI::Draw.bar(b, 156, 132, 198, 9, sp_r, style: :sp)

      # 兵器 / 护身简况
      wp = $data_weapons[actor.weapon_id]
      ar = $data_armors[actor.armor1_id] || $data_armors[actor.armor2_id] || $data_armors[actor.armor3_id] || $data_armors[actor.armor4_id]
      eq_str = "兵刃：#{wp ? wp.name : '空手'}    护身：#{ar ? ar.name : '未佩'}"
      RB::UI::Type.draw(b, 156, 154, 210, 20, eq_str, 0, size: 13, role: :body, color: t::PAPER_MUTED)
    end

    RB::UI::Draw.ink_divider(b, 22, 190, w - 44)

    # 旅途行迹（无对称卡片网格，克制双列行距）
    RB::UI::Type.draw(b, 26, 206, 160, 22, '行迹纪要', 0, size: 16, role: :heading, color: t::GOLD_TEXT)
    info_rows = [
      ['当前地界', RB::UI.map_name($game_map.map_id), :body],
      ['随身银两', "#{$game_party.gold} 两", :num],
      ['游历时辰', RB::UI.playtime_str, :num],
      ['江湖步履', "#{$game_party.steps} 步", :num]
    ]
    info_rows.each_with_index do |(k, v, vr), idx|
      iy = 240 + idx * 32
      RB::UI::Type.draw(b, 30, iy, 90, 24, k, 0, size: 14, role: :body, color: t::PAPER_MUTED)
      RB::UI::Type.draw(b, 126, iy, 230, 24, v, 2, size: 15, role: vr, color: idx == 1 ? t::GOLD_TEXT : t::PAPER_WHITE)
    end

    RB::UI::Draw.ink_divider(b, 22, h - 68, w - 44)
    cur = @entries[@index]
    RB::UI::Type.draw(b, 26, h - 54, w - 52, 22, cur ? cur[:hint] : '', 0, size: 14, role: :body, color: t::GOLD_MUTED)

    hx = 26
    hx += RB::UI::Draw.key_hint(b, hx, h - 28, '↑↓', '择项') + 12
    hx += RB::UI::Draw.key_hint(b, hx, h - 28, '空格/C', '启卷') + 12
    RB::UI::Draw.key_hint(b, hx, h - 28, 'Esc', '返回')
  end

  def dispose_ui
    [@sel_sp, @nav_sp, @dossier_sp, @nav_bg].each do |sp|
      next unless sp && !sp.disposed?
      sp.bitmap.dispose if sp.bitmap && !sp.bitmap.disposed?
      sp.dispose
    end
    @backdrop.dispose if @backdrop
  end
end
