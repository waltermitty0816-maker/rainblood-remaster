# Runtime-specific UI, loaded after the original scene definitions.
module RB
  def self.screen
    mode=setting("Screen","auto")
    fit=[(Graphics.display_width-48)/640.0,(Graphics.display_height-110)/480.0].min
    factor=mode.to_i
    factor=2.0 if factor==0
    factor=[[factor,fit].min,1.0].max
    units=(factor*160).floor
    Graphics.resize_window(4*units,3*units,true)
    Graphics.fullscreen=true if mode=="full"
    Graphics.show_cursor=option("Mouse",true)
  end
  def self.patch_guide
    list=$data_common_events[94].list
    keys=setting("MoveKeys","WSAD")
    list[6].parameters[0]="方向键或 #{keys[0]} #{keys[1]} #{keys[2]} #{keys[3]} 移动，按住 Shift 切换走跑。"
    list[7].parameters[0]="空格 / #{setting('ActionKey','E')} 确认，Esc 菜单或取消。"
    list[8].parameters[0]="F1 对话回顾，F12 暂停，按住 Tab 加速。"
    list[10].parameters[0]="自由行动时停步按 F5 快存，双按 F9 快读。"
    if list[11].code==0
      list.insert(11,RPG::EventCommand.new(401,1,["双按 F8 读取自动存档。F6 自动战斗，F7 调速。"]))
    end
  end
end
RB.screen

# Display mode comes from the launcher. Remove the Windows-specific
# start prompt in memory, retaining the prologue and the title transition.
class Game_Event
  alias rb_event_init initialize
  def initialize(map_id,event)
    if map_id==63 && event.id==1
      list=event.pages[0].list
      list.slice!(3,18) if list[4].code==102 && list[20].code==404
    elsif map_id==59 && event.id==1
      list=event.pages[0].list
      list.slice!(21,9) if list[22].code==102 && list[29].code==404
      list.insert(-2,RPG::EventCommand.new(354,0,[]))
    end
    rb_event_init(map_id,event)
  end
end
class Scene_Title
  alias rb_start_new command_new_game
  def command_new_game
    RB.patch_guide
    rb_start_new
  end
end

