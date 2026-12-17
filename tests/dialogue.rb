# Exercise two original dialogue pages. Drawn strings are logged before rasterisation.
class Bitmap
  alias rb_check_text draw_text
  def draw_text(*args)
    if $glyphs && args[4].is_a?(String)
      $glyphs << [args[4],font.color.blue.to_i]
    end
    rb_check_text(*args)
  end
end
class Scene_Intro
  alias rb_dlg_intro main
  def main
    rb_dlg_intro
    $game_map.setup(1)
    $game_player.moveto(9,17)
    $game_map.update
    lines=load_data('Data/Map001.rxdata').events[9].pages[0].list
    $game_system.message_position=1
    $game_system.message_frame=0
    log=File.open("Playtest.log","w")
    log.sync=true
    log.puts "Font #{RB.font} #{Font.exist?(RB.font)}, version #{RUBY_VERSION}"
    [[50,'color'],[198,'quote']].each do |start,label|
      win=Window_FukiMessage.new
      chat(9,"3")
      original=lines[start,2].map{|c| c.parameters[0]}.join("\n")+"\n"
      $game_temp.message_text=original.dup
      $glyphs=[]
      32.times { win.update; Graphics.update }
      drawn=$glyphs
      $glyphs=nil
      text=drawn.map(&:first).join
      log.puts "#{label} original=#{original.inspect} drawn=#{text.inspect} #{drawn.inspect}"
      Graphics.transition(1)
      Graphics.update
      RBTest.shot(label)
      if defined?(RB::UI_VERSION)
        raise "unexpected character #{text.inspect}" unless text==original.gsub(/\\c\[\d+\]|\n/i,'')
        if label=='color'
          raise "highlight lost" unless drawn.select{|t,c| c==128}.map(&:first).join=="那个人"
        end
      end
      win.terminate_message
      win.dispose
    end
    RB.toast("已自动存档    F8 读取")
    Graphics.update
    RBTest.shot("toast")
    log.close
    File.write("Done.txt","PASS dialogue")
    exit
  end
end
