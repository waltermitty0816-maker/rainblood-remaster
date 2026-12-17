module RB
  UI_VERSION = "0.2.1"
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
    @font ||= begin
      choices = %w[KaiTi SimHei]
      choices.reverse! if setting("Font","kaiti")=="hei"
      choices.find { |name| Font.exist?(name) } || "SimSun"
    end
  end
  def self.edge?(scancode)
    @pressed && @pressed[scancode]
  end
  def self.hit?(vk)
    @pressed && @pressed[vk-112+58]
  end
  def self.toast(msg)
    compact=msg.start_with?("已自动存档", "已快速存档")
    if !@note || @note.disposed?
      @note=Sprite.new
      @note.z=31000
      @note.bitmap=Bitmap.new(520,36)
    end
    b=@note.bitmap
    b.clear
    b.font.name=font
    b.font.size=compact ? 15 : 18
    msg=msg.gsub(/ +F([89]) 读取/) { " · F#{$1} 读取" }
    w=[b.text_size(msg).width+(compact ? 22 : 34),520].min
    h=compact ? 25 : 34
    @note.x=compact ? 12 : (640-w)/2
    @note.y=compact ? 480-h-12 : 12
    b.fill_rect(0,0,w,h,Color.new(17,20,20,224))
    b.fill_rect(0,0,3,h,Color.new(177,61,46))
    b.font.color=Color.new(247,241,222)
    b.draw_text(3,0,w-3,h,msg,1)
    @note.opacity=255
    @until=Time.now+(compact ? 1.65 : 2.7)
  end
  def self.tick
    if @note && Time.now>@until
      if !@note.disposed?
        @note.bitmap.dispose if @note.bitmap && !@note.bitmap.disposed?
        @note.dispose
      end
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
    [62,63,64,65,66,30,31,32,89,90,91].each { |n| @pressed[n]=keys[n] && !(@previous && @previous[n]) }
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
