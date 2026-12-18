# Runtime-specific UI, loaded after the original scene definitions.
module RB
  def self.screen
    mode = setting("Screen", "auto").to_s
    prev = @rb_last_screen_mode
    @rb_last_screen_mode = mode
    @rb_screen_tick = (@rb_screen_tick || 0) + 1

    if mode == "full"
      Graphics.fullscreen = true
      # 触发 1px 尺寸扰动确保 mkxp-z SDL2 事件线程立即消费 fullscreen 请求
      Graphics.resize_window(640 + (@rb_screen_tick % 2), 480, false)
      2.times { Graphics.update }
      Graphics.show_cursor = option("Mouse", true)
      return
    end

    was_full = (prev == "full") || Graphics.fullscreen
    dw = Graphics.display_width.to_f
    dh = Graphics.display_height.to_f
    fit_auto = [(dw - 48) / 640.0, (dh - 96) / 480.0].min
    fit_max  = [(dw - 16) / 640.0, (dh - 48) / 480.0].min

    factor = case mode
             when "1" then 1.0
             when "2" then [2.0, fit_max].min
             when "3" then [3.0, fit_max].min
             else          [fit_auto, 1.0].max
             end
    factor = 1.0 if factor < 1.0
    w = (factor * 640).round
    h = (factor * 480).round

    # 无条件退出全屏；刚从全屏返回时先触发一次事件刷新退出全屏，再精确设置目标窗口尺寸
    Graphics.fullscreen = false
    if was_full
      Graphics.resize_window(w + 1, h, false)
      2.times { Graphics.update }
    end
    Graphics.resize_window(w, h, true)
    Graphics.show_cursor = option("Mouse", true)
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

