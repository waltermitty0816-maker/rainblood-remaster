# NEXT_SESSION.md — 阶段交接与继续指引

## 当前所处阶段
- **当前里程碑**：Sprint 3（`v0.4` 探索与剧情辅助系统）已全部完成、通过全量 8 项回归测试与 Agent 12 R2 独立视觉审查（**89 / 100**）并完成本地 Git 提交，按用户指示暂停于此。
- **已交付且验证通过的独立可玩版本**：
  - `builds/Rainblood-v0.3/`（全套 AAA 级水墨 UI 重制 + 20 项设置/启动器 + 战斗结算与重挑战，Agent 12 R2 **93 / 100**）
  - `builds/Rainblood-v0.4/`（可探索舆图 + 江湖手记 + 人物志 + 人物关系图谱 + 线索案卷 + 探索微标 + `.rbext.json` 零剧透扩展存档，Agent 12 R2 **89 / 100**）
- **历史已验证研究基础（可直接复用于下一阶段）**：
  - 全角色 160 资产索引与《人物美术档案.md》
  - 主角“魂”头像/行走图/战斗图三路线 HD 验证（`assets/hd/`、`work/comparisons/soul_hd/`、`docs/technical/HD人物修复技术验证报告.md`）
  - 高清渲染管线隔离实验与 ADR-006（`docs/technical/v0.5-高清渲染管线研究报告.md`）

## 下一步（Sprint 4 — `v0.5` 人物与场景全面高清化 -> `builds/Rainblood-v0.5`）
1. **先顺手补强 v0.4 两项轻微 P2**：
   - `src/ui/explore_hints.rb`：将微标垂直锚点微调，让门口原版白色 `▽` 三角完整露出。
   - `src/ui/relationships.rb`：为关系图节点与右栏头像接入软羽化边缘，给姓名垫轻墨雾避开竖金线。
2. **T21–T24 / T26–T29 全量高清资产批量修复**：
   - 头像（25 张 `Heads/*.png` -> 2×/4×/1× AA，优先精修 `1-2` 嘴部）；
   - 行走图（43 张 `Characters/*.png` -> 必须先按 `cw=w/4, ch=h/4` 切帧处理 12 张非 4 整除表，精修 `soul4`）与战斗人物（24 张 `Battlers/*.png` -> 保持 4 帧横向与 `ox/oy`，增加 `soulbattler` 左缘安全边距）；
   - 场景三联远景（31 组，保持 2:2:1 速比与像素对齐）、41 张图标、6 张战斗背景、68 张剧情插画（连续序列防闪烁）与标题图。
3. **T25 运行时双模式加载器 `src/hd_loader.rb`**：
   - 遵循 ADR-006（保持 `640×480` + Lanczos3，`enableHires=False`），提供 `hd` / `original` 切换开关与自动回退，交付 `builds/Rainblood-v0.5/`。
4. **Sprint 5 — `v0.6-preview`**：动态雨景（室内屏蔽）、动态雾气、局部烛光/窗光/闪电、环境音频过渡、30 分钟烤机与最终全量交付报告。

## 关键注意事项
- 严禁改动 `Game/`（843 文件 `baseline-sha256.csv`）及既有 `builds/` 历史版本（`v0.1`, `v0.2`, `v0.2.1`, `v0.3-alpha1`, `v0.3`, `v0.4`）。
- PowerShell 5.1 中使用 `;` 分隔命令，不要用 `&&`。
- 严禁调用 GPT 模型，所有子代理仅使用 `inherit` / `research` / `image-generator`。
