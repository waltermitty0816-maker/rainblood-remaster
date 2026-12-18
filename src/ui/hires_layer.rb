# frozen_string_literal: true
# 《雨血：死镇 Remastered》独立高清 UI 渲染层 (HiRes UI Rendering Layer)
#
# 设计目标：
#   1. 保持全部原版地图、事件、三联远景与战斗逻辑坐标在 640×480 体系下零改动；
#   2. 当 mkxp.json 启用 enableHires=true（framebufferScalingFactor=2.0，物理 1280×960）
#      且 Rainblood.ini [Options] HiResUI=1 时，为现代 UI 位图挂载 2× 真高分后备画布
#      （Bitmap#hires），使所有中文文字、透明水墨材质与高清立绘均按 2× 物理像素直接栅格化；
#   3. 自动挂载经实测验证的 GLScissorBox 刷新探针（34×34, z=-99999, opacity=255,
#      windowskin=nil, contents=1×1, contents_opacity=0），彻底消除 1/4 黑屏裁切与闪烁；
#   4. 任何普通游戏位图（非 UI 标记位图）完全不走代理，零额外开销；
#      若关闭 HiResUI 或处于 640×480 回退模式，自动退化为原生 1× Bitmap，零破坏。

module RB
  module UI
    module HiRes
      @engine_hires = nil
      @probe_win = nil

      # 检测当前 mkxp.json 是否启用了硬件高分帧缓冲
      def self.engine_hires?
        return @engine_hires unless @engine_hires.nil?
        @engine_hires = begin
          if Bitmap.method_defined?(:hires) && FileTest.exist?("mkxp.json")
            raw = File.read("mkxp.json")
            !!(raw =~ /"enableHires"\s*:\s*true/i)
          else
            false
          end
        rescue StandardError
          false
        end
      end

      def self.enabled?
        return false unless engine_hires?
        if defined?(RB) && RB.respond_to?(:option)
          RB.option("HiResUI", true)
        else
          true
        end
      end

      def self.scale
        enabled? ? 2 : 1
      end

      # 创建独立高清 UI 位图：
      # 在 mkxp-z enableHires=true + textureScalingFactor=2.0 下，Bitmap.new(w, h)
      # 已自带 2× 物理高分纹理（lo.hires，尺寸为 2w×2h），直接在其上绘制即按 2× 真物理像素栅格化，
      # 无需再手动创建 2w×2h 后备图并二次乘以 2（否则会造成 2× 重复放大）。
      def self.bitmap(w, h)
        w = [w.to_i, 1].max
        h = [h.to_i, 1].max
        Bitmap.new(w, h)
      end

      # 经实测验证的 GLScissorBox 刷新探针（规避 mkxp-z enableHires 下 1/4 黑屏裁切）
      def self.ensure_probe
        return unless engine_hires?
        if @probe_win.nil? || @probe_win.disposed?
          w = Window.new
          w.x = 0
          w.y = 0
          w.width = 34
          w.height = 34
          w.z = -99999
          w.opacity = 255
          w.windowskin = nil
          w.contents = Bitmap.new(1, 1)
          w.contents_opacity = 0
          w.visible = true
          @probe_win = w
        end
      rescue StandardError
        nil
      end

      def self.dispose_probe
        return unless @probe_win
        unless @probe_win.disposed?
          @probe_win.contents.dispose if @probe_win.contents && !@probe_win.contents.disposed?
          @probe_win.dispose
        end
        @probe_win = nil
      rescue StandardError
        @probe_win = nil
      end
    end
  end
end

class Bitmap
  def rb_attach_hires(hi_bmp, scale)
    @rb_hires_bmp = hi_bmp
    @rb_ui_scale = scale
  end

  def rb_ui_scale
    @rb_ui_scale || 1
  end

  def rb_hires_backing
    return nil unless @rb_hires_bmp && !@rb_hires_bmp.disposed?
    @rb_hires_bmp
  end

  def rb_sync_hires_font(hi, s)
    f = self.font
    hf = hi.font
    hf.name = f.name
    hf.size = [(f.size * s).round, 1].max
    hf.color = f.color
    hf.bold = f.bold
    hf.italic = f.italic
  end

  unless method_defined?(:rb_hires_orig_dispose)
    alias rb_hires_orig_dispose dispose
    def dispose
      hi = @rb_hires_bmp
      @rb_hires_bmp = nil
      @rb_ui_scale = nil
      rb_hires_orig_dispose
      hi.dispose if hi && !hi.disposed?
    end

    alias rb_hires_orig_clear clear
    def clear
      if (hi = rb_hires_backing)
        hi.clear
      else
        rb_hires_orig_clear
      end
    end

    alias rb_hires_orig_fill_rect fill_rect
    def fill_rect(*args)
      if (hi = rb_hires_backing)
        s = @rb_ui_scale
        if args.size == 2
          r, col = args
          hi.fill_rect((r.x * s).round, (r.y * s).round, (r.width * s).round, (r.height * s).round, col)
        else
          x, y, w, h, col = args
          hi.fill_rect((x * s).round, (y * s).round, (w * s).round, (h * s).round, col)
        end
      else
        rb_hires_orig_fill_rect(*args)
      end
    end

    alias rb_hires_orig_blt blt
    def blt(x, y, src, src_rect, opacity = 255)
      if (hi = rb_hires_backing)
        s = @rb_ui_scale
        if src && (src_hi = src.rb_hires_backing)
          ss = src.rb_ui_scale
          sr = Rect.new((src_rect.x * ss).round, (src_rect.y * ss).round,
                        (src_rect.width * ss).round, (src_rect.height * ss).round)
          if ss == s
            hi.blt((x * s).round, (y * s).round, src_hi, sr, opacity)
          else
            dr = Rect.new((x * s).round, (y * s).round,
                          (src_rect.width * s).round, (src_rect.height * s).round)
            hi.stretch_blt(dr, src_hi, sr, opacity)
          end
        else
          dr = Rect.new((x * s).round, (y * s).round,
                        (src_rect.width * s).round, (src_rect.height * s).round)
          hi.stretch_blt(dr, src, src_rect, opacity)
        end
      else
        rb_hires_orig_blt(x, y, src, src_rect, opacity)
      end
    end

    alias rb_hires_orig_stretch_blt stretch_blt
    def stretch_blt(dest_rect, src, src_rect, opacity = 255)
      if (hi = rb_hires_backing)
        s = @rb_ui_scale
        dr = Rect.new((dest_rect.x * s).round, (dest_rect.y * s).round,
                      (dest_rect.width * s).round, (dest_rect.height * s).round)
        if src && (src_hi = src.rb_hires_backing)
          ss = src.rb_ui_scale
          sr = Rect.new((src_rect.x * ss).round, (src_rect.y * ss).round,
                        (src_rect.width * ss).round, (src_rect.height * ss).round)
          hi.stretch_blt(dr, src_hi, sr, opacity)
        else
          hi.stretch_blt(dr, src, src_rect, opacity)
        end
      else
        rb_hires_orig_stretch_blt(dest_rect, src, src_rect, opacity)
      end
    end

    alias rb_hires_orig_set_pixel set_pixel
    def set_pixel(x, y, color)
      if (hi = rb_hires_backing)
        s = @rb_ui_scale
        hi.fill_rect((x * s).round, (y * s).round, s, s, color)
      else
        rb_hires_orig_set_pixel(x, y, color)
      end
    end

    alias rb_hires_orig_get_pixel get_pixel
    def get_pixel(x, y)
      if (hi = rb_hires_backing)
        s = @rb_ui_scale
        hi.get_pixel((x * s).round, (y * s).round)
      else
        rb_hires_orig_get_pixel(x, y)
      end
    end

    alias rb_hires_orig_draw_text draw_text
    def draw_text(*args)
      if (hi = rb_hires_backing)
        s = @rb_ui_scale
        rb_sync_hires_font(hi, s)
        if args[0].is_a?(Rect)
          r = args[0]
          str = args[1]
          align = args[2] || 0
          hr = Rect.new((r.x * s).round, (r.y * s).round, (r.width * s).round, (r.height * s).round)
          hi.draw_text(hr, str, align)
        else
          x, y, w, h, str = args[0], args[1], args[2], args[3], args[4]
          align = args[5] || 0
          hi.draw_text((x * s).round, (y * s).round, (w * s).round, (h * s).round, str, align)
        end
      else
        rb_hires_orig_draw_text(*args)
      end
    end

    alias rb_hires_orig_text_size text_size
    def text_size(str)
      if (hi = rb_hires_backing)
        s = @rb_ui_scale
        rb_sync_hires_font(hi, s)
        r = hi.text_size(str)
        Rect.new(0, 0, (r.width.to_f / s).ceil, (r.height.to_f / s).ceil)
      else
        rb_hires_orig_text_size(str)
      end
    end
  end
end

# 在每帧 Graphics.update 与 Graphics.transition 自动维护 GLScissorBox 刷新探针
class << Graphics
  unless method_defined?(:rb_hires_orig_update)
    alias rb_hires_orig_update update
    def update
      RB::UI::HiRes.ensure_probe
      rb_hires_orig_update
    end

    alias rb_hires_orig_transition transition
    def transition(*args)
      RB::UI::HiRes.ensure_probe
      rb_hires_orig_transition(*args)
    end
  end
end
