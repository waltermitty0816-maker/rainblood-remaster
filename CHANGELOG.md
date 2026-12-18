# CHANGELOG.md — 《雨血：死镇 Remastered》更新日志

## [v0.4.1] — 独立 2× 真高清 UI 渲染层 (`builds/Rainblood-v0.4`)
- 新增独立高清 UI 渲染层 `src/ui/hires_layer.rb`，在 `mkxp.json` 启用 `enableHires=true`、`framebufferScalingFactor=2.0`、`textureScalingFactor=2.0`、`fontHinting=1`，并自动挂载经验证的 `GLScissorBox` 刷新探针（`34×34, z=-99999`）彻底杜绝 1/4 裁切与闪烁。
- 将全部 18 个现代 UI 模块（标题、对白、战斗 HUD、主菜单、状态、背包、技能、装备、存读档、设置、通知、舆图、手记、人物志、关系图、线索、探索微标）统一接入 `RB::UI::HiRes.bitmap` 与 `2×` 真高分文字/羽化头像渲染，逻辑坐标保持 `640×480` 不变而物理画面达到原生 `1280×960` 锐利清晰度。
- 全部 8 项回归测试（`smoke` / `dialogue` / `review` / `menu_ui` / `v04_systems` / `slots` / `legacy` / `combat`）及原版 843 文件完整性校验全数通过。

## [v0.4.0] — 探索与剧情辅助系统正式版 (`builds/Rainblood-v0.4`)
- 新增 `.rbext.json` 扩展存档与防剧透引擎（`src/save_ext.rb`），通过指纹校验、读档重置与旧档重建彻底杜绝回读早期存档泄露未来剧情，完全兼容原版 12 段 Marshal 存档。
- 新增六大无剧透探索与剧情辅助模块并接入主菜单：可探索江湖舆图（`src/ui/map.rb`）、江湖手记（`src/ui/journal.rb`）、人物志（`src/ui/characters.rb`）、人物关系图谱（`src/ui/relationships.rb`）、线索案卷（`src/ui/clues.rb`）与探索微标（`src/ui/explore_hints.rb`）。
- 新增 23 项 v0.4 防剧透/旧档重建/侧车校验自动化测试（`tests/v04_systems.rb`），全部 8 项回归测试 PASS，并通过 Agent 12 第二轮独立视觉审查（89 / 100）。

## [v0.3.0] — 全套 AAA 级水墨 UI 重制正式版 (`builds/Rainblood-v0.3`)
- 完成剩余全部系统界面重制：统一通知管理器（`src/ui/notify.rb`）、江湖卷宗主菜单（`src/ui/menu.rb`）、高清人物状态（`src/ui/status.rb`）、分类行囊背包（`src/ui/inventory.rb`）、黑伤武学技能（`src/ui/skills.rb`）、精简兵甲对比（`src/ui/equipment.rb`）、统一自动/快存/12 手动存读档（`src/ui/save_load.rb`）、战斗结算横卷与战败原位重挑战（`src/ui/battle.rb`）。
- 完善 3 页签 20 项游戏内设置（`src/ui/settings.rb`），实现音乐/环境/战斗/UI 四路分层音量、震动与环境效分级、自动播放对白、字号与原位改键，并同步升级编译 `Rainblood.exe` 启动器（`src/Launcher.cs`）。
- 消除 `BUG-004`、`BUG-005`、`BUG-006`，并通过全套 7 项自动化回归及 Agent 12 第二轮独立视觉审查（93 / 100）。

## [v0.3.1-preview] — Sprint 1 核心 UI 二次重制与技术验证
- 建立 `docs/design/AAA-UI视觉研究.md` 与 v2.0 视觉规范，落地 17 张原创透明水墨资产（`assets/ui/`）并完成 A/B/C 三套构图方案对比（`assets/previews/proposals/`）。
- 重制标题（开放构图 + 悬丝牵引）、对白与 F1 回看（漫散墨云 + 笔锋甩尾 + 说话者头像归档）与战斗 HUD（暗雾底 + 血痕/残剑气槽 + `456px` 不遮挡技能栏 + 真实战斗文案修正）。
- 提取全量 62 图/163 转移/69 技能/53 道具/34 装备规则至 `assets/original-index/`，产出 `v0.4-扩展存档与剧情数据架构.md` 与 `v0.5-高清渲染管线研究报告.md`。
- 完成全角色美术档案与主角“魂”头像/行走图/战斗图三路线 HD 验证（`assets/hd/`、`work/comparisons/soul_hd/`）。
- 通过全部 6 项回归测试及 Agent 12 第二轮独立视觉审查（89 / 100）。

## [v0.3.0-alpha1] — 已归档基线 (`941524a`)
- 建立 `src/ui/` 框架（`theme.rb`, `typography.rb`, `animation.rb`, `components.rb`）。
- 完成标题、对白、战斗主界面首轮重制与 6 项回归测试验证（`builds/Rainblood-v0.3-alpha1`）。

## [v0.2.1] — 稳定基线 (`925b1fd`)
- 彻底定位并修复 `mkxp-z` 全局 `enableHires` 引起的 1/4 裁切黑屏与闪烁，回归 `640×480` + Lanczos3 + VSync，修复 `Save/shot.png` 黑屏与脚本资源泄漏。

## [v0.2] — (`62fc18a`)
- 改善对白高亮、自动战斗、战斗倍速、敌人血条、过场跳过与快存/自动存档。

## [v0.1] — (`2541155`)
- 归档中文启动器与最初现代兼容试玩版。
