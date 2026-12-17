# frozen_string_literal: true
# 《雨血：死镇 Remastered》克制交互动画与缓动工具（100–250ms，不阻塞输入）
module RB
  module UI
    module Anim
      def self.enabled?
        Theme.anim_enabled?
      end

      def self.ease_out_cubic(t)
        u = 1.0 - t.to_f.clamp(0.0, 1.0)
        1.0 - u * u * u
      end

      def self.approach(cur, target, rate = 0.26, eps = 0.003)
        return target unless enabled?
        diff = target - cur
        return target if diff.abs <= eps
        cur + diff * rate
      end

      class SmoothValue
        attr_reader :current, :target

        def initialize(initial = 0.0)
          @current = initial.to_f
          @target = initial.to_f
        end

        def target=(val)
          @target = val.to_f
          @current = @target unless Anim.enabled?
        end

        def snap(val)
          @current = @target = val.to_f
        end

        def step(rate = 0.25, eps = 0.003)
          @current = Anim.approach(@current, @target, rate, eps)
        end

        def moving?
          (@current - @target).abs > 0.0001
        end
      end

      class Pulse
        def initialize(phase = 0.0)
          @phase = phase.to_f
        end

        def step(speed = 0.09)
          @phase = (@phase + speed) % (Math::PI * 2)
          0.5 + 0.5 * Math.sin(@phase)
        end
      end
    end
  end
end
