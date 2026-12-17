# frozen_string_literal: true
# 《雨血：死镇 Remastered》v0.3 统一视觉主题 Token
module RB
  module UI
    module Theme
      # 主色系：墨、灰、宣纸、朱砂、暗金
      INK_BLACK       = Color.new(16, 18, 18, 255)
      INK_DARK        = Color.new(27, 30, 29, 255)
      INK_PANEL       = Color.new(18, 21, 21, 232)
      INK_PANEL_SOFT  = Color.new(16, 19, 19, 214)
      INK_PANEL_SOLID = Color.new(18, 21, 21, 246)
      INK_OVERLAY     = Color.new(8, 10, 10, 182)
      INK_GROOVE      = Color.new(11, 13, 13, 238)
      INK_INNER       = Color.new(10, 12, 12, 165)

      ASH_CYAN        = Color.new(52, 67, 68, 255)
      ASH_BORDER      = Color.new(64, 78, 79, 215)
      ASH_LINE        = Color.new(52, 63, 64, 155)

      PAPER_WHITE     = Color.new(232, 227, 213, 255)
      PAPER_BRIGHT    = Color.new(244, 240, 228, 255)
      PAPER_MUTED     = Color.new(181, 176, 163, 255)
      PAPER_DIM       = Color.new(124, 120, 112, 255)

      VERMILION_DARK  = Color.new(139, 38, 33, 255)
      VERMILION       = Color.new(182, 58, 46, 255)
      VERMILION_BRIGHT = Color.new(212, 82, 64, 255)
      VERMILION_WASH  = Color.new(139, 38, 33, 96)

      GOLD_MUTED      = Color.new(171, 144, 101, 255)
      GOLD_CORNER     = Color.new(171, 144, 101, 135)
      GOLD_LINE       = Color.new(171, 144, 101, 90)
      # 兼容原版对话高亮色 \C[6]（保持 blue == 128 供测试与剧情高亮识别）
      GOLD_TEXT       = Color.new(236, 204, 128, 255)

      # 生命 / 杀气 / 状态色
      HP_HI           = Color.new(204, 74, 60, 255)
      HP_MID          = Color.new(168, 44, 36, 255)
      HP_LO           = Color.new(112, 24, 22, 255)
      HP_TRAIL        = Color.new(224, 146, 124, 190)

      SP_HI           = Color.new(104, 152, 156, 255)
      SP_MID          = Color.new(66, 104, 110, 255)
      SP_LO           = Color.new(38, 62, 68, 255)
      SP_TRAIL        = Color.new(168, 202, 206, 185)

      HEAL_JADE       = Color.new(148, 208, 158, 255)
      CRISIS_AMBER    = Color.new(218, 156, 86, 255)
      SHADOW          = Color.new(6, 7, 7, 215)
      TRANSPARENT     = Color.new(0, 0, 0, 0)

      TEXT_COLORS = [
        PAPER_WHITE,
        Color.new(142, 174, 188, 255),
        Color.new(214, 96, 84, 255),
        HEAL_JADE,
        Color.new(132, 192, 196, 255),
        Color.new(192, 138, 168, 255),
        GOLD_TEXT,
        PAPER_MUTED
      ].freeze

      # 间距与通用尺寸规范
      PAD_SM   = 8
      PAD_MD   = 12
      PAD_LG   = 16
      CORNER_L = 5

      def self.anim_enabled?
        !defined?(RB) || !RB.respond_to?(:option) || RB.option('UIAnim', true)
      end

      def self.text_color(n)
        TEXT_COLORS[n.to_i] || PAPER_WHITE
      end

      def self.with_alpha(c, a)
        Color.new(c.red, c.green, c.blue, a.to_i.clamp(0, 255))
      end
    end
  end
end
