# frozen_string_literal: true
# 《雨血：死镇 Remastered》v0.3.1 统一视觉主题 Token（v2.0「雨夜、古卷、残剑、血痕」）
# 基于 Game/Graphics/ 原版美术资源冷青灰/墨黑/血剑实测采样制定
module RB
  module UI
    module Theme
      # 墨黑与深夜冷青基色
      INK_DEEP        = Color.new(12, 15, 18, 255)    # #0C0F12 墨影、压暗底
      INK_BLACK       = INK_DEEP
      INK_BASE        = Color.new(19, 24, 28, 255)    # #13181C 1title.jpg 第一主色
      INK_DARK        = Color.new(29, 34, 38, 255)    # #1D2226 墨池暗底
      INK_INKWELL     = Color.new(29, 34, 38, 232)    # 对话/卷宗透明墨底
      INK_FOG         = Color.new(34, 39, 43, 212)    # #22272B 轻量浮层
      INK_PANEL       = Color.new(19, 24, 28, 226)
      INK_PANEL_SOFT  = Color.new(19, 24, 28, 198)
      INK_PANEL_SOLID = Color.new(19, 24, 28, 242)
      INK_OVERLAY     = Color.new(10, 13, 16, 192)
      INK_GROOVE      = Color.new(12, 15, 18, 238)
      INK_INNER       = Color.new(12, 15, 18, 145)

      # 冷青灰（烟雨、青瓦、剑气）
      ASH_SLATE       = Color.new(44, 51, 57, 255)    # #2C3339
      ASH_CYAN        = Color.new(76, 91, 93, 235)    # #4C5B5D
      ASH_BORDER      = Color.new(76, 91, 93, 170)
      ASH_LINE        = Color.new(64, 78, 82, 145)
      ASH_MIST        = Color.new(116, 123, 123, 210) # #747B7B
      ASH_SILVER      = Color.new(152, 158, 163, 255) # #989EA3

      # 宣纸白（冷调去黄，来自 Heads/1.png 实测）
      PAPER_BRIGHT    = Color.new(240, 241, 236, 255) # #F0F1EC (15.74:1)
      PAPER_WHITE     = Color.new(226, 228, 223, 255) # #E2E4DF (13.95:1)
      PAPER_MUTED     = Color.new(167, 176, 174, 255) # #A7B0AE (8.05:1)
      PAPER_DIM       = Color.new(116, 125, 123, 255) # #747D7B (4.22:1)

      # 暗褐（古卷装帧/剑鞘）
      UMBER_DARK      = Color.new(56, 46, 40, 230)    # #382E28
      UMBER_MID       = Color.new(97, 82, 77, 255)    # #61524D

      # 深血红与朱砂（严格控量 <= 5%，来自 soulbattler.png 与 1title.jpg）
      VERMILION_DARK  = Color.new(115, 25, 26, 255)   # #73191A
      VERMILION_DEEP  = Color.new(139, 33, 27, 255)   # #8B211B
      VERMILION_CORE  = Color.new(174, 41, 13, 255)   # #AE290D
      VERMILION       = VERMILION_CORE
      VERMILION_BRIGHT = Color.new(200, 71, 50, 255)  # #C84732
      VERMILION_TEXT  = Color.new(226, 122, 102, 255) # #E27A66 (6.14:1 危险提示文字)
      VERMILION_WASH  = Color.new(139, 33, 27, 72)

      # 少量做旧枯金
      GOLD_MUTED      = Color.new(169, 150, 107, 255) # #A9966B (6.18:1)
      GOLD_CORNER     = Color.new(169, 150, 107, 120)
      GOLD_LINE       = Color.new(169, 150, 107, 85)
      # 兼容原版对话高亮色 \C[6]（严格保持 blue == 128 供 tests/dialogue.rb 识别）
      GOLD_TEXT       = Color.new(236, 204, 128, 255) # #ECCC80

      # 生命 / 杀气 / 状态色
      HP_HI           = Color.new(196, 60, 44, 255)
      HP_MID          = VERMILION_CORE
      HP_LO           = VERMILION_DARK
      HP_TRAIL        = Color.new(212, 128, 110, 185)

      SP_HI           = ASH_SILVER
      SP_MID          = ASH_CYAN
      SP_LO           = ASH_SLATE
      SP_TRAIL        = Color.new(178, 198, 200, 175)

      HEAL_JADE       = Color.new(148, 208, 158, 255)
      CRISIS_AMBER    = Color.new(216, 158, 92, 255)
      SHADOW          = Color.new(10, 12, 15, 225)
      TRANSPARENT     = Color.new(0, 0, 0, 0)

      TEXT_COLORS = [
        PAPER_WHITE,
        Color.new(146, 178, 190, 255),
        VERMILION_TEXT,
        HEAL_JADE,
        Color.new(136, 190, 194, 255),
        Color.new(192, 142, 168, 255),
        GOLD_TEXT,
        PAPER_MUTED
      ].freeze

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
