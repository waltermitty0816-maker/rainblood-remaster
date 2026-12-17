class Scene_Intro
  alias rb_review_main main
  def main
    rb_review_main
    msg = Window_FukiMessage.new
    $game_temp.choice_max=0
    4.times do
      $game_temp.message_text = "雨夜。\n庞镇。"
      msg.refresh_create
      msg.terminate_message
    end
    $game_temp.message_text = "这条路，似乎还很长。"
    msg.refresh_create
    msg.dispose
    $game_temp.message_text = nil
    bm=Bitmap.new(640,480)
    lines=DialogueBacklog.wrap_all(bm,466)
    raise "record count #{lines.size}" unless lines.size==9
    DialogueBacklog.draw(bm,lines,8,0)
    view=Sprite.new
    view.bitmap=bm
    Graphics.transition(1)
    Graphics.update
    RBTest.shot("reader")
    view.dispose
    bm.dispose
    File.write("Done.txt","PASS history layout")
    exit
  end
end
