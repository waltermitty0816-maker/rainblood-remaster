class RB::EnemyBars
  def debug_bars
    @bars.transform_values { |value| value.first }
  end
end

module RBCombatChecks
  def self.run(log)
    check = ->(ok, msg) { return if ok; log.puts("FAIL: #{msg}"); raise "RBCombatChecks: #{msg}" }
    snap = lambda do |sp|
      check.call(sp.is_a?(Sprite) && !sp.disposed? && sp.visible && sp.bitmap && !sp.bitmap.disposed?, 'invalid bar sprite/bitmap')
      raw = (sp.bitmap.hires || sp.bitmap).raw_data
      check.call(raw.is_a?(String) && raw.bytesize > 0 && raw.b.count("\x00".b) < raw.bytesize, 'blank bar bitmap')
      raw
    end
    bars = nil; saved = stubbed = false
    ss = $scene&.instance_variable_get(:@spriteset); es = ss&.instance_variable_get(:@enemy_sprites)
    s1, s2 = (es.is_a?(Array) ? es : []).select { |s| s.respond_to?(:battler) && s.battler }
    check.call(s1 && s2, 'need 2 enemy_sprites with battlers')
    e1, e2 = s1.battler, s2.battler
    check.call(!e1.equal?(e2) && e1.name == e2.name && e1.hp > 1 && e2.hp > 1, 'need 2 distinct same-name alive enemies')
    orig_hp, orig_hidden = e1.hp, e1.hidden
    has_imm = e1.respond_to?(:immortal) && e1.respond_to?(:immortal=); has_sp = e1.respond_to?(:sp) && e1.respond_to?(:sp=)
    orig_imm, orig_sp = (has_imm ? e1.immortal : nil), (has_sp ? e1.sp : nil)
    orig_states, orig_turns = e1.instance_variable_get(:@states)&.dup, e1.instance_variable_get(:@states_turn)&.dup
    saved = true; bars = RB::EnemyBars.new
    gone = ->(e) { b = bars.debug_bars[e]; b.nil? || b.disposed? || !b.visible }
    ok0 = ->(b) { b.nil? || b.disposed? || !b.visible || (b.bitmap && !b.bitmap.disposed? && (b.bitmap.hires || b.bitmap).raw_data.is_a?(String)) }
    bars.update(ss); map = bars.debug_bars
    check.call(map.is_a?(Hash), 'debug_bars must be Hash')
    b1, b2 = map[e1], map[e2]; raw1, raw2 = snap.call(b1), snap.call(b2)
    p1, p2 = [b1.x, b1.y], [b2.x, b2.y]
    check.call(!b1.equal?(b2) && (p1 + p2).all?(Integer), 'independent bars with integer x/y required')
    check.call(p1 != p2, 'same-name bars overlap') if [s1.x, s1.y] != [s2.x, s2.y]
    e1.hp = [orig_hp / 2, 1].max; bars.update(ss)
    check.call(snap.call(bars.debug_bars[e1]) != raw1, 'enemy1 bar did not update')
    check.call(snap.call(bars.debug_bars[e2]) == raw2, 'enemy2 bar changed unexpectedly')
    e1.hp = orig_hp; bars.update(ss)
    check.call(snap.call(bars.debug_bars[e1]) == raw1, 'enemy1 bar did not restore')
    e1.hidden = true; bars.update(ss)
    check.call(gone.call(e1) && !gone.call(e2), 'hidden enemy1 bar should disappear')
    e1.hidden = orig_hidden; bars.update(ss)
    check.call(!gone.call(e1), 'enemy1 bar did not reappear')
    e1.immortal = false if has_imm; e1.hp = 0; bars.update(ss)
    check.call(gone.call(e1) && !gone.call(e2), 'dead enemy1 bar should disappear')
    e1.hp = [orig_hp / 2, 1].max; e1.define_singleton_method(:maxhp) { 0 }; stubbed = true; bars.update(ss)
    check.call(ok0.call(bars.debug_bars[e1]), 'maxhp=0 hp>0 invalid bar')
    if has_imm; e1.immortal = true; e1.instance_variable_set(:@hp, 0); bars.update(ss); check.call(ok0.call(bars.debug_bars[e1]), 'maxhp=0 hp=0 invalid bar'); end
    log.puts("RBCombatChecks PASS: pos=#{p1}/#{p2} bytes=#{raw1.bytesize}")
  ensure
    if saved
      e1.singleton_class.send(:remove_method, :maxhp) if stubbed
      e1.hidden = orig_hidden if e1.respond_to?(:hidden=); e1.immortal = orig_imm if has_imm
      e1.instance_variable_set(:@states, orig_states) if orig_states; e1.instance_variable_set(:@states_turn, orig_turns) if orig_turns
      e1.hp = orig_hp; e1.sp = orig_sp if has_sp
    end
    bars&.dispose
  end
end

