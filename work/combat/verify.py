"""Reproduce the static examples in docs/technical/03-战斗与数值.md."""
from analyze import (
    Actors, Classes, Enemies, Troops, Items, Weapons, Armors, Skills, System,
    CommonEvents, States, data, read,
)


def check(label, actual, expected):
    if actual != expected:
        raise ValueError(f'{label}: {actual!r} != {expected!r}')
    print(f'PASS {label}: {actual}')


def command(commands, n):
    event = commands[n-1]
    return event['code'], event['parameters']


def experience(level, actor):
    q = 2.4 + actor['exp_inflation'] / 100.0
    return sum(int(actor['exp_basis'] * (i+3)**q / 5**q) for i in range(2,level+1))


def eligible_weights(enemy, percent_hp, switches):
    # The chosen examples have no turn or player-level constraints on turn 1.
    rows = Enemies[enemy]['actions']
    assert all((v['condition_turn_a'], v['condition_turn_b'], v['condition_level'])
               == (0,1,1) for v in rows)
    actions = [v for v in rows if percent_hp <= v['condition_hp'] and
               (not v['condition_switch_id'] or v['condition_switch_id'] in switches)]
    cutoff = max(v['rating'] for v in actions) - 3
    return [(v['kind'], v['skill_id'] if v['kind'] else v['basic'], v['rating']-cutoff)
            for v in actions if v['rating'] > cutoff]


def main():
    maps = {int(p.stem[3:]): read(p.stem) for p in data.glob('Map[0-9]*.rxdata')}
    battles = [(m, e['id'], i, j, c['parameters']) for m, obj in maps.items()
               for e in obj['events'].values() for i,p in enumerate(e['pages'],1)
               for j,c in enumerate(p['list'],1) if c['code']==301]
    encounters = [m['encounter_list'] for m in maps.values() if m['encounter_list']]
    check('maps / encounters / scripted 301 / distinct troops',
          (len(maps),len(encounters),len(battles),len({b[-1][0] for b in battles})),
          (62,11,17,12))
    check('scripted 301 escape/lose flags',
          sorted({tuple(b[-1][1:]) for b in battles}), [(False,False)])
    check('troop pages / enemy actions',
          (sum(len(t['pages']) for t in Troops[1:]),
           sum(len(e['actions']) for e in Enemies[1:])), (29,46))
    check('skills with events / event-only scope=0',
          (sum(s['common_event_id']>0 for s in Skills[1:]),
           sum(s['scope']==0 and s['common_event_id']>0 for s in Skills[1:])), (26,24))
    check('map 1 E9 page 1 command 104',command(maps[1]['events'][9]['pages'][0]['list'],104),
          (301,[19,False,False]))
    check('troop 19',[v['enemy_id'] for v in Troops[19]['members']], [3,3])
    check('initial party',System['party_members'],[1])
    soul = Actors[1]
    level = soul['initial_level']
    weapon, charm = Weapons[soul['weapon_id']], Armors[soul['armor4_id']]
    base = soul['parameters']['values'][level*6:(level+1)*6]
    check('level 88 parameters',base,(5235,4972,552,526,562,520))
    strength,dex,agi,mind = [min(999,base[i+2]+weapon[k]+charm[k])
                             for i,k in enumerate(['str_plus','dex_plus','agi_plus','int_plus'])]
    check('equipped attributes', (strength,dex,agi,mind), (752,826,662,520))
    check('initial skills', sorted(v['skill_id'] for v in Classes[soul['class_id']]['learnings']
                                  if v['level']<=level),[1,2,3,4,6])
    check('experience 88/89/90',[experience(i,soul) for i in (88,89,90)],
          [1900732,1978738,2059054])
    enemy = Enemies[3]
    check('troop 19 exp/gold/item/chance', (enemy['exp']*2, enemy['gold']*2, enemy['item_id'], enemy['treasure_prob']), (6000,3000,54,60))
    a = max(0,weapon['atk'] - enemy['pdef']//2) * (20+strength) // 20
    check('normal hit / variance / critical / evasion',
          (a,a*15//100,4*dex//enemy['agi'],8*enemy['agi']//dex+enemy['eva']),
          (9650,1447,33,0))
    skill = Skills[3]
    power = skill['power'] + weapon['atk']*skill['atk_f']//100
    power -= enemy['pdef']*skill['pdef_f']//200 + enemy['mdef']*skill['mdef_f']//200
    check('skill 3 pre-variance', power*(20+mind*skill['int_f']//100)//20,23625)
    check('skill 3 element/rank', (skill['element_set'], enemy['element_ranks']['values'][17]),
          ([17],3))
    check('map 20 E3 page 2 command 57',command(maps[20]['events'][3]['pages'][1]['list'],57),
          (317,[1,1,0,0,3000]))
    check('skill 7 SP / boosted max SP 88/89/90',
          (Skills[7]['sp_cost'],[soul['parameters']['values'][i*6+1]+3000 for i in (88,89,90)]),
          (8000,[7972,8073,8175]))
    check('CE44 damage',command(CommonEvents[44]['list'],41),(338,[0,-1,1,20]))
    check('enemy 5, switch 24 off',eligible_weights(5,100,[]),[(1,10,3),(0,0,1)])
    check('enemy 5, switch 24 on',eligible_weights(5,100,[24]),[(0,0,3)])
    check('enemy 6 at half hp',eligible_weights(6,50,[]),[(1,13,3)])
    check('items 49-52 event IDs',[v['common_event_id'] for v in Items[49:53]], [62,63,2,12])
    check('states 20+26 exclusion lists',[States[i]['minus_state_set'] for i in (20,26)],[[],[]])


if __name__=='__main__':
    main()

