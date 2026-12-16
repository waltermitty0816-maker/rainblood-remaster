class Scene_Map;alias:ord_call_battle:call_battle
def call_battle;$bgsm = $game_system.playing_bgs.name
Audio.bgs_play("Audio/BGS/#{$bgsm}", 0, 100)
ord_call_battle;end;end;class Scene_Battle
alias:ord_main:main;def main;ord_main
Audio.bgs_play("Audio/BGS/#{$bgsm}", 100, 100)
end;end
