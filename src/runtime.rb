module RB
  UI_VERSION = "0.3.0-alpha1"
  @settings = {}
  if File.file?("Rainblood.ini")
    File.readlines("Rainblood.ini", encoding: "UTF-8").each do |l|
      k, v = l.strip.split("=", 2)
      @settings[k] = v.strip if v && !k.start_with?("[", ";", "#")
    end
  end

  def self.setting(k, default)
    @settings.fetch(k, default)
  end

  def self.option(k, default)
    setting(k, default ? "1" : "0") == "1"
  end

  def self.set_setting(k, v)
    @settings[k.to_s] = v.to_s
    @font = nil if k.to_s == "Font"
  end

  def self.save_settings
    lines = File.file?("Rainblood.ini") ? File.readlines("Rainblood.ini", encoding: "UTF-8").map(&:chomp) : ["[Options]"]
    out = []
    inside = false
    written = {}
    insert_at = nil
    lines.each do |raw|
      s = raw.strip
      if s.start_with?("[")
        if inside && insert_at.nil?
          insert_at = out.size
        end
        inside = (s.casecmp("[Options]") == 0)
        out << raw
        next
      end
      if inside && (eq = raw.index("="))
        k = raw[0, eq].strip
        if @settings.key?(k)
          unless written[k]
            out << "#{k}=#{@settings[k]}"
            written[k] = true
          end
          next
        end
      end
      out << raw
    end
    insert_at ||= out.size
    missing = @settings.keys.reject { |k| written[k] }.map { |k| "#{k}=#{@settings[k]}" }
    unless missing.empty?
      out.insert(insert_at, *missing)
    end
    unless out.any? { |l| l.strip.casecmp("[Options]") == 0 }
      out = ["[Options]"] + @settings.map { |k, v| "#{k}=#{v}" }
    end
    File.open("Rainblood.ini", "wb") { |f| f.write(out.join("\r\n") + "\r\n") }
    true
  rescue StandardError
    false
  end

  def self.font
    @font ||= begin
      choices = %w[KaiTi SimHei]
      choices.reverse! if setting("Font", "kaiti") == "hei"
      choices.find { |name| Font.exist?(name) } || "SimSun"
    end
  end

  def self.edge?(scancode)
    @pressed && @pressed[scancode]
  end

  def self.hit?(vk)
    @pressed && @pressed[vk - 112 + 58]
  end

  def self.toast(msg)
    compact = msg.start_with?("已自动存档", "已快速存档")
    if !@note || @note.disposed?
      @note = Sprite.new
      @note.z = 31000
      @note.bitmap = Bitmap.new(540, 38)
    end
    b = @note.bitmap
    b.clear
    b.font.name = font
    b.font.size = compact ? 15 : 17
    msg = msg.gsub(/ +F([89]) 读取/) { " · F#{$1} 读取" }
    w = [b.text_size(msg).width + (compact ? 26 : 38), 540].min
    h = compact ? 26 : 34
    @note.x = compact ? 12 : (640 - w) / 2
    @note.y = compact ? 480 - h - 12 : 12
    if defined?(RB::UI::Draw) && defined?(RB::UI::Theme)
      t = RB::UI::Theme
      RB::UI::Draw.panel(b, 0, 0, w, h, bg: t::INK_PANEL, border: t::ASH_BORDER, corners: false, accent: :left, shadow: false)
      b.fill_rect(0, 0, 3, h, t::VERMILION)
      RB::UI::Type.draw(b, 6, 0, w - 8, h, msg, 1, size: compact ? 15 : 17, color: t::PAPER_BRIGHT)
    else
      b.fill_rect(0, 0, w, h, Color.new(18, 21, 21, 232))
      b.fill_rect(0, 0, w, 1, Color.new(64, 78, 79, 215))
      b.fill_rect(0, h - 1, w, 1, Color.new(64, 78, 79, 215))
      b.fill_rect(w - 1, 0, 1, h, Color.new(64, 78, 79, 215))
      b.fill_rect(0, 0, 3, h, Color.new(182, 58, 46))
      b.font.color = Color.new(244, 240, 228)
      b.draw_text(4, 0, w - 6, h, msg, 1)
    end
    @note.opacity = 255
    @until = Time.now + (compact ? 1.65 : 2.7)
  end

  def self.tick
    if @note
      if @note.disposed?
        @note = nil
      elsif Time.now > @until
        if Time.now > @until + 0.18
          @note.bitmap.dispose if @note.bitmap && !@note.bitmap.disposed?
          @note.dispose
          @note = nil
        else
          rem = (@until + 0.18 - Time.now) / 0.18
          @note.opacity = (rem * 255).to_i.clamp(0, 255)
        end
      end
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
    keys = Input.raw_key_states
    @pressed = {}
    [62, 63, 64, 65, 66, 30, 31, 32, 89, 90, 91].each { |n| @pressed[n] = keys[n] && !(@previous && @previous[n]) }
    @previous = keys
  end
end

class << Input
  alias rb_track_update update
  def update
    rb_track_update
    RB.track_keys
  end
end
