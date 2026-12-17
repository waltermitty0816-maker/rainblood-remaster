# frozen_string_literal: true
module RB
  module Auto
    HEAL_ID = 1
    COUNTER_IDS = [38, 6].freeze
    AOE_IDS = [35, 2].freeze
    SINGLE_IDS = [36, 3].freeze
    COUNTER_STATES = [20, 26].freeze

    # 决策优先级：夜色自疗 > 幻杀反击 > 绝杀群攻 > 瞬杀单体 > 普攻集火
    # 单主角禁道具逃跑：先保命再铺多回合反击，保留SP防断续航，优先消灭低血目标
    def self.choose(actor, enemies)
      return nil unless actor && enemies
      alive = alive_targets(enemies)
      return nil if alive.empty?

      # 按当前HP最低锁定目标（同HP优先低上限与靠前原索引），尽快减员降伤
      target, idx = alive.min_by { |e, i| [e.hp, e.maxhp, i] }
      multi = alive.size > 1
      hp_r = ratio(actor.hp, actor.maxhp)
      sp_r = ratio(actor.sp, actor.maxsp)

      # 1. 低血量优先夜色自疗（多敌抬高阈值），保命不受SP保留线限制
      return [:skill, HEAL_ID, 0] if hp_r <= (multi ? 0.50 : 0.45) && usable?(actor, HEAL_ID)

      # 2. 状态20/26不存在且非残血单敌收尾时优先幻杀(38>6)，兼顾教学战首回合且不重复加buff
      if !buffed?(actor) && sp_r >= 0.20 && (multi || ratio(target.hp, target.maxhp) > 0.25)
        sid = pick_skill(actor, COUNTER_IDS)
        return [:skill, sid, 0] if sid
      end

      # 3. 保留35%SP供自疗与续幻杀；蓝足时多敌优先绝杀(35>2)，否则瞬杀(36>3)集火低血目标
      if sp_r >= 0.35
        sid = (multi && pick_skill(actor, AOE_IDS)) || pick_skill(actor, SINGLE_IDS)
        return [:skill, sid, idx] if sid
      end

      # 4. 控蓝、技能不可用或低血无SP时稳定普攻低血目标，绝不空过
      [:attack, idx]
    end

    def self.alive_targets(enemies)
      enemies.each_with_index.select { |e, _| e && e.exist? && !e.hidden && e.hp > 0 }
    end

    def self.buffed?(actor) = COUNTER_STATES.any? { |st| actor.state?(st) }
    def self.usable?(actor, id) = actor.skills&.include?(id) && actor.skill_can_use?(id)
    def self.pick_skill(actor, ids) = ids.find { |id| usable?(actor, id) }
    def self.ratio(cur, max) = max.to_i > 0 ? cur.to_f / max : (cur.to_i > 0 ? 1.0 : 0.0)

    private_class_method :alive_targets, :buffed?, :usable?, :pick_skill, :ratio
  end
end
