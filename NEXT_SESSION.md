# NEXT_SESSION.md — 阶段交接与继续指引

## 当前所处阶段
- **当前里程碑**：Sprint 2 启动（`v0.3.2–v0.3.9` 全套剩余界面重制 -> 交付 `builds/Rainblood-v0.3`）
- **已完成（Sprint 1）**：
  - 核心文档与构建管线（`T00`）、AAA 视觉研究与 v2.0 规范（`T00b`/`T00c`）、全量游戏数据提取与 v0.4 存档设计（`T00d`/`T19`）。
  - `v0.3.1` 标题、对白/回看与战斗 HUD 二次艺术重制（`T01–T03`），6/6 回归 PASS 且 Agent 12 第二轮审查通过（89/100）。
  - 主角“魂”头像/行走图/战斗图三路线 HD 验证（`T20–T23`）与高清渲染隔离实验（`T25`）。
- **正在进行 / 下一步（Sprint 2）**：
  1. **T12**：实现统一通知管理器 `src/ui/notify.rb` 并挂接物品/银两/技能提示。
  2. **T04 & T05**：重制江湖档案主菜单 `src/ui/menu.rb` 与人物状态页 `src/ui/status.rb`（使用 `1_4x.png` 头像母版）。
  3. **T06, T07, T08**：重制背包 `src/ui/inventory.rb`、武学技能 `src/ui/skills.rb`、双槽装备对比 `src/ui/equipment.rb`。
  4. **T09, T10, T11**：统一存读档 `src/ui/save_load.rb`、游戏内全量设置 `src/ui/settings.rb` + `Launcher.cs` 同步、战斗结算与重挑战。
  5. 新增 `tests/menu_ui.rb`，跑通 7 项回归、构建 `builds/Rainblood-v0.3`、采集实机截图并由 Agent 12 独立视觉复核，随后进入 `[plan review]`。

## 关键注意事项
- 严禁改动 `Game/`（843 文件）及既有 `builds/` 历史版本。
- PowerShell 5.1 中使用 `;` 分隔命令，不要用 `&&`。
- 所有 UI 变更必须通过 `smoke`/`dialogue`/`slots`/`legacy`/`review`/`combat`/`menu_ui` 全部回归并核查真实实机截图。
