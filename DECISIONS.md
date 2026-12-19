# DECISIONS.md — 《雨血：死镇 Remastered》技术与设计决策记录

> 整合自 `docs/decisions/v0.3-技术决策记录.md` 并持续追加后续架构决策。

## ADR-001：保留 640×480 逻辑画布与显示端 Lanczos3 高清缩放
- **背景**：v0.2 启用 `enableHires=true` (`framebufferScalingFactor=2.0`) 触发固定版本 `mkxp-z` (`a8f9d9e`) 内部 `GLScissorBox` 状态缓存与 PingPong FBO 切换不同步缺陷，导致 1/4 裁切黑屏与闪烁。
- **决策**：稳定主线严格维持 `enableHires=False`、三项缩放因子 `1.0`、`smoothScaling=3` (Lanczos3)、`smoothScalingDown=2`、`fontHinting=0`、`vsync=True`。
- **影响**：零引擎 `BUG:` 警告、零闪烁、10 分钟稳定运行无内存泄漏。任何 v0.5 高清渲染方案必须先在 `work/experiments/hd_render/` 通过 0 闪烁独立实测，严禁直接污染主线。

## ADR-002：采用独立 Sprite / 材质图册与受管 UI 图层替代原生 Windowskin
- **背景**：RGSS1 `Window` 默认矩形边框与半透明灰框无法表达《雨血》“雨夜、古卷、残剑、血痕”水墨气质。
- **决策**：保留原生 `Window_*` 类的状态机、焦点与滚动契约以保证事件解释器与自动化测试兼容，将其默认 `opacity` 置 `0`、清空 `cursor_rect`，由受管 `Sprite` 组合真实水墨透明素材（`Graphics/UI/`）进行非对称、无硬框渲染。

## ADR-003：保障测试契约与原始战斗/对话语义零破坏
- **决策**：
  1. `Window_FukiMessage` 主对白逐字绘制维持 5 参数 `draw_text(x, y, w, h, c)`，阴影与装饰文字使用 2 参数 `draw_text(Rect.new(...), str)`；`\C[6]` 保持 `blue == 128`。
  2. `Scene_Battle` 保留 `@actor_command_window` `0..4` 索引、`@skill_window`/`@item_window` `@data` 与 `RB::EnemyBars#debug_bars` 接口。
  3. 严禁修改 `phase4` 幻杀反击步骤 `5→7→6`、状态 `20/26` 判定及 `CE10/CE11` 胜利回调。
  4. **真实机制校准**：`012.rb` `attack_effect` 不增加杀气，所有 UI 说明文案必须以代码实证为准，禁止臆造机制。

## ADR-004：游戏内设置与外部启动器共用 `Rainblood.ini`
- **决策**：沿用 `Rainblood.ini` 的 `[Options]` 节作为唯一真实配置源，游戏内与启动器双向无损保留各自扩展键。

## ADR-005：UI 视觉升级至 v2.0（禁止 AI 模板化矩形与均质高亮）
- **决策**：废除 `alpha1` 中通用的 1px 青灰方框 + 5px 金角标 + 红竖线渐隐条模板。全面引入 `assets/ui/` 原创透明水墨素材，区分标题（开放红丝/枯笔牵引）、对白（漫散墨底+融合头像）、战斗（局部压暗无硬框+手绘墨血/剑气槽）各自的构图语法，并严格控制朱砂使用面积。

## ADR-006：v0.5 高清运行时路线与双模式资源路由
- **背景**：`work/experiments/hd_render/` 实测证明，`enableHires=True` 加 `34×34` Window 剪裁探针虽可将裁切从 `103/178` 帧降至 `0/178`，但仍会触发 `105× megaSurface` 与 `21× Tilemap autotiles` 引擎警告且使帧率降至 `40.6–41.0 FPS` 临界线。
- **决策**：v0.5 稳定主线维持 `640×480` 逻辑帧缓冲与显式显示端 `Lanczos3` 缩放，大尺寸展示槽位（`160×202`–`240×303`）直接调用 `4×` 高清母版，原版 `80×101` 窄槽位采用离线抗锯齿 `1×` 高清衍生物，通过 `src/hd_loader.rb` 在原生与高清模式间安全切换与回退。

## ADR-007：v0.4.2 沿用 v0.4.1 独立高清 UI 输出路径并全量统一霞鹜文楷
- **决策**：保留 v0.4.1 `enableHires=True, textureScalingFactor=2.0, framebufferScalingFactor=2.0, atlasScalingFactor=1.0, fontHinting=1, vsync=True` 与 `34×34 GLScissorBox` 探针路径（实测 4 缩放模式帧间差 `0.006`、0 裁切），不开启 `atlasScalingFactor=2.0`。全游戏及 WinForms 启动器（GDI+ `PrivateFontCollection`）统一标准比例 **LXGW WenKai v1.530**（SIL OFL-1.1），仅保留原画 `1title.jpg` 题字。

## ADR-008：v0.4.2 联合对白、无剧透状态机、战斗空间模型与独立 UI 音频
- **决策**：
  1. 对白以 `DialogueGroup` 为最小整体布局单元先算包围盒再定坐标；
  2. 一切剧情提示/人物解锁/线索统一经由 `RB::StoryState` 溯源，无确凿方向则留白 `nil`；
  3. 一切战斗 UI（血条、准星、鼠标 Alpha 掩码、键盘空间导航、调试层）统一以 `RB::UI::BattleSpatial`（按 `enemy.index` 索引）为唯一几何源，收口 `RB::EnemyBars` 至 `src/enemy_bars.rb`；
  4. UI 音效统一经 `RB::UI::Audio` 节流去重，`UISeVol` 完全独立于全局 `SE`。
