# frozen_string_literal: true
# 《雨血：死镇 Remastered》v0.4.3 高清 UI 渲染层 (HiRes UI Layer)
#
# 实测结论（CR-13 / mkxp-z a8f9d9e）：
#   - 在 mkxp.json 启用 enableHires=true + textureScalingFactor=2.0 + framebufferScalingFactor=2.0 时，
#     引擎为所有 Bitmap.new(w, h) 原生分配 2w×2h 的 lo.hires 纹理；调用 Bitmap#hires=nil 会触发 C 层段错误，绝不可调用。
#   - 因此明确区分两个语义：
#       * engine_hires? ：底层 mkxp.json 是否启用了硬件 2× 帧缓冲（决定 GLScissorBox 刷新探针是否挂载）；
#       * enabled?      ：Rainblood.ini [Options] HiResUI=1（控制高清立绘优先加载与 2× 物理分辨率遮罩羽化路径；
#                         设为 0 时安全回退原版 1× 头像与逻辑分辨率羽化，零段错误、零死代理代码）。

module RB
  module UI
    module HiRes
      @engine_hires = nil
      @probe_win = nil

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

      # 创建 UI 位图：直接返回原生 Bitmap.new(w, h)，在 enableHires=true 下引擎自动提供 2× 物理纹理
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
