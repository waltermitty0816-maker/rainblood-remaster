# frozen_string_literal: true
# 《雨血：死镇 Remastered》v0.3 统一通知管理器 (Task 12)
# 功能：队列管理、同类合并(+N)、优先级调度、自动淡出、同屏上限限制、新获得道具跟踪

module RB
  module UI
    module Notify
      MAX_TOP_VISIBLE = 2
      PRIORITY = {
        critical: 3,
        story:    2,
        loot:     1,
        system:   1,
        save:     0
      }.freeze

      @queue = []
      @top_active = []
      @save_slot = nil
      @frame = 0

      class << self
        def immediate_kind?(k)
          %i[critical system save].include?(k)
        end

        def push(msg, kind: nil, icon: nil, merge_key: nil, amount: nil, label: nil, immediate: nil)
          text = msg.to_s.strip
          return if text.empty?
          k = (kind || infer_kind(text)).to_sym
          imm = immediate.nil? ? immediate_kind?(k) : !!immediate
          text = text.gsub(/ +F([89]) 读取/) { " · F#{$1} 读取" }
          amt = amount ? amount.to_i : nil
          mkey = merge_key || (k == :save ? [:save, text.split(" · ").first] : nil)

          if k == :save
            entry = {
              kind: :save, prio: 0, text: text, base_label: text,
              icon: nil, merge_key: mkey, amount: amt, immediate: true,
              ttl: 72, fade: 12, born: @frame
            }
            @save_slot = replace_save_entry(@save_slot, entry)
            return entry
          end

          # 检查同屏激活项或待出列项是否可合并（如连拾同类物品/银两）
          if mkey
            existing = @top_active.find { |e| e[:merge_key] == mkey } ||
                       @queue.find { |e| e[:merge_key] == mkey }
            if existing
              if amt && existing[:amount]
                existing[:amount] += amt
                existing[:text] = existing[:base_label] ? "#{existing[:base_label]} ×#{existing[:amount]}" : text
              else
                existing[:text] = text
              end
              existing[:ttl] = duration_for(k)
              existing[:dirty] = true
              redraw_entry(existing) if existing[:sprite]
              return existing
            end
          end

          prio = PRIORITY.fetch(k, 1)
          entry = {
            kind: k, prio: prio, text: text, base_label: label,
            icon: icon, merge_key: mkey, amount: amt, immediate: imm,
            ttl: duration_for(k), fade: 14, born: @frame, dirty: true
          }

          # CR-08：即时操作反馈（:system / :critical / immediate: true）无视非地图模态阻塞，立刻展示！
          if imm
            if @top_active.size >= MAX_TOP_VISIBLE
              victim = @top_active.find { |e| !e[:immediate] } || @top_active.min_by { |e| [e[:prio], e[:born]] }
              if victim
                @top_active.delete(victim)
                if victim[:immediate]
                  dispose_entry(victim)
                else
                  @queue.unshift(victim)
                  dispose_entry(victim)
                  victim[:sprite] = nil
                end
              end
            end
            spawn_top_entry(entry)
          elsif @top_active.size < MAX_TOP_VISIBLE && !modal_blocking?
            spawn_top_entry(entry)
          else
            # 队列上限保护：低优先级挤出最早同级项，防止无限堆积
            @queue.push(entry)
            @queue.sort_by! { |e| [-e[:prio], e[:born]] }
            @queue.pop while @queue.size > 12
          end
          entry
        end

        def tick
          @frame += 1
          # 更新底部存档微条
          if @save_slot
            tick_entry(@save_slot, 14, 480 - 30 - 12)
            if @save_slot[:dead]
              dispose_entry(@save_slot)
              @save_slot = nil
            end
          end

          # 处于过场/对白/战斗/菜单/阅读时仅暂隐延迟类提示（:loot/:story），即时操作反馈照常显示！
          blocked = modal_blocking?
          @top_active.each_with_index do |e, idx|
            ty = 12 + idx * 38
            tx = 640 - e[:w] - 14
            if blocked && !e[:immediate]
              e[:sprite].visible = false if e[:sprite] && !e[:sprite].disposed?
              next
            end
            e[:sprite].visible = true if e[:sprite] && !e[:sprite].disposed?
            tick_entry(e, tx, ty)
          end
          @top_active.reject! do |e|
            if e[:dead]
              dispose_entry(e)
              true
            else
              false
            end
          end

          while @top_active.size < MAX_TOP_VISIBLE && !@queue.empty?
            if !blocked
              nxt = @queue.shift
              spawn_top_entry(nxt)
            else
              imm_idx = @queue.index { |e| e[:immediate] }
              break unless imm_idx
              nxt = @queue.delete_at(imm_idx)
              spawn_top_entry(nxt)
            end
          end
        end

        def clear_deferred
          @queue.reject! { |e| !e[:immediate] }
          @top_active.reject! do |e|
            if !e[:immediate]
              dispose_entry(e)
              true
            else
              false
            end
          end
        end

        def clear_all
          @queue.clear
          @top_active.each { |e| dispose_entry(e) }
          @top_active.clear
          if @save_slot
            dispose_entry(@save_slot)
            @save_slot = nil
          end
        end

        # 供自动化测试读取当前状态
        def snapshot
          {
            active: @top_active.map { |e| { kind: e[:kind], text: e[:text], amount: e[:amount] } },
            queued: @queue.map { |e| { kind: e[:kind], text: e[:text], amount: e[:amount] } },
            save: @save_slot ? @save_slot[:text] : nil
          }
        end

        private

        def modal_blocking?
          return false unless defined?(RB::StoryState)
          return true unless $scene.is_a?(Scene_Map)
          RB::StoryState.cutscene_or_blocked?
        end

        def infer_kind(text)
          return :save if text.start_with?("已自动存档", "已快速存档", "已读取自动存档", "已读取快速存档", "已恢复上一份")
          return :critical if text.include?("失败") || text.include?("损毁")
          return :story if text.include?("习得") || text.include?("线索") || text.include?("人物")
          :system
        end

        def duration_for(kind)
          case kind
          when :critical then 128
          when :story    then 116
          else 104
          end
        end

        def replace_save_entry(old_e, new_e)
          dispose_entry(old_e) if old_e
          build_sprite(new_e, compact: true)
          new_e[:sprite].x = 14
          new_e[:sprite].y = 480 - new_e[:h] - 12
          new_e
        end

        def spawn_top_entry(entry)
          build_sprite(entry, compact: false)
          idx = @top_active.size
          entry[:sprite].x = 640 - entry[:w] - 14
          entry[:sprite].y = 12 + idx * 38
          @top_active.push(entry)
        end

        def build_sprite(entry, compact:)
          entry[:compact] = compact
          sp = Sprite.new
          sp.z = 31000
          entry[:sprite] = sp
          redraw_entry(entry)
        end

        def redraw_entry(entry)
          sp = entry[:sprite]
          return unless sp && !sp.disposed?
          compact = entry[:compact]
          text = entry[:text]
          fsize = compact ? 14 : 15
          icon_w = entry[:icon] ? 26 : 0
          pad_l = compact ? 22 : (icon_w > 0 ? 12 + icon_w : 26)
          pad_r = compact ? 14 : 18

          tmp_probe = nil
          probe = if sp.bitmap && !sp.bitmap.disposed?
                    sp.bitmap
                  else
                    tmp_probe = RB::UI::HiRes.bitmap(540, 36)
                  end
          tw = Type.measure(probe, text, size: fsize, role: :body).width
          tmp_probe.dispose if tmp_probe && !tmp_probe.disposed?
          w = [pad_l + tw + pad_r, compact ? 420 : 480].min.clamp(120, 480)
          h = compact ? 28 : 34
          entry[:w] = w
          entry[:h] = h

          if !sp.bitmap || sp.bitmap.disposed? || sp.bitmap.width != w || sp.bitmap.height != h
            sp.bitmap.dispose if sp.bitmap && !sp.bitmap.disposed?
            sp.bitmap = RB::UI::HiRes.bitmap(w, h)
          else
            sp.bitmap.clear
          end

          b = sp.bitmap
          t = Theme
          # FB-06：去除重复不透明 fill_rect(205) 堆叠，保持约 80% 通透水墨衬底并柔化边缘
          Draw.ink_wash(b, 0, 0, w, h, alpha: 204, accent: :none, torn: true)
          Draw.fade_edges(b, 10, 4)
          Assets.blit_fit(b, 2, 2, w - 4, h - 4, "brushes/focus_ink_sweep.png", 85)

          if entry[:kind] == :critical
            Draw.seal(b, 10, (h - 12) / 2, 12, 250)
            Draw.sword_scar(b, 10, h - 5, [w * 0.40, 72].min.round, 4, 240)
          elsif entry[:kind] == :story
            Draw.seal(b, 10, (h - 11) / 2, 11, 240)
            Draw.sword_scar(b, 10, h - 5, [w * 0.32, 56].min.round, 4, 205)
          elsif entry[:icon]
            Draw.item_icon(b, 10, (h - 24) / 2, entry[:icon], size: 24, fallback_color: t::GOLD_TEXT)
          else
            # 存档/普通提示使用高辨识旧金微印
            b.fill_rect(12, (h - 8) / 2, 8, 8, t::GOLD_TEXT)
            b.fill_rect(14, (h - 4) / 2, 4, 4, t::PAPER_BRIGHT)
          end

          tx_col = case entry[:kind]
                   when :critical then t::VERMILION_TEXT
                   when :story    then t::GOLD_TEXT
                   else t::PAPER_BRIGHT
                   end
          Type.draw(b, pad_l, 0, w - pad_l - pad_r + 4, h, text, 0, size: fsize, role: :body, color: tx_col)
          entry[:dirty] = false
        end

        def tick_entry(entry, target_x, target_y)
          sp = entry[:sprite]
          if !sp || sp.disposed?
            entry[:dead] = true
            return
          end
          if RB::UI::Anim.enabled?
            sp.x += ((target_x - sp.x) * 0.35).round
            sp.y += ((target_y - sp.y) * 0.35).round
          else
            sp.x = target_x
            sp.y = target_y
          end
          entry[:ttl] -= 1
          if entry[:ttl] <= 0
            entry[:fade] -= 1
            if entry[:fade] <= 0
              entry[:dead] = true
            else
              sp.opacity = (entry[:fade] * 255 / 14.0).round.clamp(0, 255)
            end
          else
            sp.opacity = 255
          end
        end

        def dispose_entry(entry)
          sp = entry && entry[:sprite]
          return unless sp && !sp.disposed?
          sp.bitmap.dispose if sp.bitmap && !sp.bitmap.disposed?
          sp.dispose
        end
      end
    end
  end
end

# ─────────────────────────────────────────────────────────────
# 物品/银两/武学获得自动追踪（仅在 Scene_Map 触发飘字，新物品记入 $rb_new_items）
# ─────────────────────────────────────────────────────────────
class Game_Party
  unless method_defined?(:rb_notify_gain_item)
    alias rb_notify_gain_item gain_item
    def gain_item(item_id, n)
      rb_notify_gain_item(item_id, n)
      return unless n.to_i > 0 && $data_items && $data_items[item_id]
      $rb_new_items ||= {}
      $rb_new_items[[:item, item_id]] = true
      if $scene.is_a?(Scene_Map) && !($game_temp && $game_temp.in_battle)
        it = $data_items[item_id]
        RB::UI::Notify.push("获得 #{it.name} ×#{n}", kind: :loot, icon: it.icon_name,
                            merge_key: [:item, item_id], amount: n, label: "获得 #{it.name}")
      end
    end

    alias rb_notify_gain_weapon gain_weapon
    def gain_weapon(weapon_id, n)
      rb_notify_gain_weapon(weapon_id, n)
      return unless n.to_i > 0 && $data_weapons && $data_weapons[weapon_id]
      $rb_new_items ||= {}
      $rb_new_items[[:weapon, weapon_id]] = true
      if $scene.is_a?(Scene_Map) && !($game_temp && $game_temp.in_battle)
        wp = $data_weapons[weapon_id]
        RB::UI::Notify.push("获得兵器 #{wp.name} ×#{n}", kind: :loot, icon: wp.icon_name,
                            merge_key: [:weapon, weapon_id], amount: n, label: "获得兵器 #{wp.name}")
      end
    end

    alias rb_notify_gain_armor gain_armor
    def gain_armor(armor_id, n)
      rb_notify_gain_armor(armor_id, n)
      return unless n.to_i > 0 && $data_armors && $data_armors[armor_id]
      $rb_new_items ||= {}
      $rb_new_items[[:armor, armor_id]] = true
      if $scene.is_a?(Scene_Map) && !($game_temp && $game_temp.in_battle)
        ar = $data_armors[armor_id]
        RB::UI::Notify.push("获得护具 #{ar.name} ×#{n}", kind: :loot, icon: ar.icon_name,
                            merge_key: [:armor, armor_id], amount: n, label: "获得护具 #{ar.name}")
      end
    end

    alias rb_notify_gain_gold gain_gold
    def gain_gold(n)
      rb_notify_gain_gold(n)
      if n.to_i > 0 && $scene.is_a?(Scene_Map) && !($game_temp && $game_temp.in_battle)
        RB::UI::Notify.push("获得银两 ×#{n}", kind: :loot, merge_key: [:gold],
                            amount: n, label: "获得银两")
      end
    end
  end
end

class Game_Actor
  unless method_defined?(:rb_notify_learn_skill)
    alias rb_notify_learn_skill learn_skill
    def learn_skill(skill_id)
      had = skill_learn?(skill_id)
      rb_notify_learn_skill(skill_id)
      if !had && skill_learn?(skill_id) && $scene.is_a?(Scene_Map) && $data_skills && $data_skills[skill_id]
        sk = $data_skills[skill_id]
        RB::UI::Notify.push("领悟武学 · #{sk.name}", kind: :story, icon: sk.icon_name,
                            merge_key: [:skill, skill_id])
      end
    end
  end
end
