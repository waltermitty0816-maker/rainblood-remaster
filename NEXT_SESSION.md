# NEXT_SESSION.md — 阶段交接与继续指引

## 当前所处阶段
- **当前里程碑**：Sprint 2（`v0.3`）已完成交付，进入 **Sprint 3（`v0.4` 探索与剧情辅助系统）**
- **已完成（Sprint 1 & Sprint 2）**：
  - `v0.3` 全套 UI 重制（`T00–T12`）：标题、对白/回看、战斗 HUD、通知管理器、主菜单、人物状态、背包、技能、装备、统一存读档、20 项游戏内设置与 `Rainblood.exe` 启动器、战斗结算与战败原地重挑战。
  - 全套 7 项回归（`smoke`/`dialogue`/`review`/`menu_ui`/`slots`/`legacy`/`combat`）PASS、`Game/` 843 文件零变动、Agent 12 第二轮独立视觉审查通过（**93 / 100**）。
  - 独立可玩版本已交付：`builds/Rainblood-v0.3/`。
- **下一步（Sprint 3 — `v0.4` -> `builds/Rainblood-v0.4`）**：
  1. **T19**：实现 `.rbext.json` 扩展存档引擎 `src/save_ext.rb`（严格按 `docs/technical/v0.4-扩展存档与剧情数据架构.md`，旧档可安全回溯重建且绝不泄未来剧透）。
  2. **T13**：可探索江湖拓扑地图 `src/ui/map.rb`（基于 29 张真实可玩图/163 转移，隐藏未探索区域与过场/测试图，支持缩放平移与玩家自定标记）。
  3. **T14**：江湖手记 `src/ui/journal.rb`（已历剧情、当前调查方向、疑点与已完成关键事件）。
  4. **T15 & T16**：人物志 `src/ui/characters.rb`（按真实开关/变量渐进解锁身份与经历）与水墨档案风人物关系图 `src/ui/relationships.rb`。
  5. **T17 & T18**：线索自动收集 `src/ui/clues.rb`（支持回看原始对白与轻度提示）与探索交互提示 `src/ui/explore_hints.rb`。
  6. 接入 `RB::UI::MenuRegistry`，补充 `v0.4` 自动化测试（含旧档读取零剧透校验），交付 `builds/Rainblood-v0.4` 并由 Agent 12 独立视觉审查。

## 关键注意事项
- 严禁改动 `Game/`（843 文件）及既有 `builds/` 历史版本（`v0.1`, `v0.2`, `v0.2.1`, `v0.3-alpha1`, `v0.3`）。
- PowerShell 5.1 中使用 `;` 分隔命令，不要用 `&&`。
- 所有 v0.4 剧情数据必须受真实游戏开关/变量/地图历史门控，严禁剧透。
