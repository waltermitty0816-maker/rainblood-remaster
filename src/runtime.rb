module RB
  @settings={}
  File.readlines("Rainblood.ini").each do |l|
    k,v=l.strip.split("=",2)
    @settings[k]=v.strip if v
  end
  def self.setting(k,default)
    @settings.fetch(k,default)
  end
  def self.option(k,default)
    setting(k,default ? "1" : "0")=="1"
  end
  def self.font
    setting("Font","kaiti")=="hei" ? "SimHei" : "KaiTi"
  end
  def self.hit?(vk)
    @pressed && @pressed[vk-112+58]
  end
  def self.toast(msg)
    if !@note || @note.disposed?
      @note=Sprite.new
      @note.z=31000
      @note.bitmap=Bitmap.new(460,36)
      @note.x=90
      @note.y=12
    end
    b=@note.bitmap
    b.clear
    b.font.name=font
    b.font.size=19
    w=[b.text_size(msg).width+42,460].min
    x=(460-w)/2
    b.fill_rect(x,0,w,36,Color.new(18,20,21,238))
    b.fill_rect(x,0,4,36,Color.new(178,55,40))
    b.draw_text(x+5,0,w-10,36,msg,1)
    @note.opacity=255
    @until=Time.now+2.7
  end
  def self.tick
    if @note && Time.now>@until
      @note.bitmap.dispose
      @note.dispose
      @note=nil
    end
  end
end
class << Graphics
  alias rb_base_update update
  def update
    RB.tick
    rb_base_update
  end
end


class << RB
  def track_keys
    keys=Input.raw_key_states
    @pressed={}
    [62,65,66].each { |n| @pressed[n]=keys[n] && !(@previous && @previous[n]) }
    @previous=keys
  end
end
class << Input
  alias rb_track_update update
  def update
    rb_track_update
    RB.track_keys
  end
end
