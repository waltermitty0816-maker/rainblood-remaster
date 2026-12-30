# ROADMAP.md — 《雨血：死镇 Remastered》开发路线图

## 里程碑总览

### Sprint 1：v0.3.1 核心界面二次艺术重制 + 关键技术研究（当前）
- **目标**：消除 `alpha1` 残余的 AI 模板化矩形与均质排版，建立“雨夜、古卷、残剑、血痕”专属视觉语言；完成主角“魂”高清化三路线验证、v0.4 底层数据与无剧透存档架构设计、v0.5 高清渲染兼容性隔离实验。
- **关键产出**：
  - `docs/design/AAA-UI视觉研究.md` 与 `docs/design/v0.3-UI设计规范.md` (v2.0)
  - 原创 `assets/ui/` 透明水墨/笔触/残卷素材集
  - 标题与战斗各 3 套构图方案原型对比（`assets/previews/proposals/`）
  - 重制版 `v0.3.1` 核心界面（标题、对白+F1回看、战斗HUD）及实机对比截图
  - `docs/design/人物美术档案.md`、`work/comparisons/soul_hd/`、`docs/technical/HD人物修复技术验证报告.md`
  - `assets/original-index/` 结构化数据提取 + `docs/technical/v0.4-扩展存档与剧情数据架构.md`
  - `docs/technical/v0.5-高清渲染管线研究报告.md`
  - 独立视觉审查报告（`VISUAL_REVIEW.md`）+ 6 项回归测试全 PASS

### Sprint 2：v0.3.2–v0.3.9 剩余 UI 全面重制与 v0.3 正式交付
- **任务 4–12**：游戏内主菜单、人物状态、背包系统、技能界面、装备界面、统一存读档（自动/快存/12手动+旧档兼容）、设置系统与外部启动器同步、战斗胜利/失败结算（含真实战前状态重挑战）、统一通知管理器。
- **交付**：`builds/Rainblood-v0.3` + `menu`/`inventory`/`equipment`/`settings` 自动化测试 + 实机对比图与独立视觉审查。

### Sprint 3：v0.4 探索与剧情辅助系统
- **任务 13–19**：手绘江湖拓扑地图、江湖手记、人物志、水墨档案风格人物关系图、线索系统、探索交互提示、版本化附属扩展存档（严防串档与剧透）。
- **交付**：`builds/Rainblood-v0.4` + `quest_log`/`character_archive`/`relationship`/`map`/`save_migration` 测试。

### Sprint 4（归档终止）：v0.5 全量美术高清化与运行时适配
- **结项说明**：已完成主角“魂”三路线验证与高清渲染管线隔离实验（`T20–T23`、`T25`）。鉴于全量 250+ 素材 AI 走形/闪帧风险及固定版 `mkxp-z` 引擎限制，决定终止批量推进并在 `v1.0.0` 正式封版（仅保留已验证母版与研究报告）。

### Sprint 5（归档终止）：v0.6-preview 动态环境样板
- **结项说明**：因 `mkxp-z` 渲染与性能天花板，不再实施；项目以 `builds/Rainblood-v1.0` / `builds/Rainblood-v1.0.zip` 正式收官。
