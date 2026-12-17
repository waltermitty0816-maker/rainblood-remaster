# AGENTS.md — 《雨血：死镇 Remastered》多代理协作与职责规范

## 1. 协作原则
- 主代理统筹全局：美术方向、数据接口、任务拆分、依赖管理、代码审查、冲突解决、版本整合、实机测试与 `[plan review]` 汇报。
- 子代理仅使用 `Gemini 4 Neon`（`inherit`）或专职只读/生图代理（`research` / `image-generator`），**严禁调用 GPT 模型**。
- **独立审查原则**：任何 UI 方案、实机截图或高清美术修复产物，不得仅由原作者自行验收，必须由独立视觉审查代理（Agent 12）按 `VISUAL_REVIEW.md` 100 分表打分并提出问题。
- 所有修改不得触碰 `Game/`（843 个原版基准文件）、玩家存档或既有版本归档目录（`builds/Rainblood-v0.1`、`v0.2`、`v0.2.1`、`v0.3-alpha1`）。

## 2. 12 个代理角色与文件归属

| 代理编号 | 角色职责 | 主要负责文件与目录 | 交付与验收标准 |
|---|---|---|---|
| **Agent 01** | 技术架构、版本管理与构建整合 | `tools/build.py`, `tools/modern.py`, `src/runtime.rb`, `AGENTS.md`, `PROJECT.md`, `ROADMAP.md`, `TASKS.md`, `PROGRESS.md`, `DECISIONS.md`, `CHANGELOG.md`, `NEXT_SESSION.md` | 构建可复现、Git 提交清晰、`baseline-sha256.csv` 843 文件零变动 |
| **Agent 02** | AAA 游戏视觉研究、美术总监与规范 | `docs/design/AAA-UI视觉研究.md`, `docs/design/v0.3-UI设计规范.md`, `assets/ui/**`, `assets/previews/proposals/**` | 8 款参考游戏深度研究、原创透明水墨材质、3 套差异化构图对比 |
| **Agent 03** | 标题、对白与通用 UI 组件 | `src/ui/theme.rb`, `src/ui/typography.rb`, `src/ui/assets.rb`, `src/ui/components.rb`, `src/ui/title.rb`, `src/ui/dialogue.rb`, `src/reader.rb` | 彻底消除矩形边框/AI 模板感，保留 5 参数 `draw_text` 与 `\C[6]` (`B=128`) 契约 |
| **Agent 04** | 主菜单、状态、背包与装备界面 | `src/ui/menu.rb`, `src/ui/status.rb`, `src/ui/inventory.rb`, `src/ui/equipment.rb` | 江湖档案气质，无空壳占位按钮，换装预览/取消零漂移 |
| **Agent 05** | 战斗 HUD、技能与战斗结算 | `src/ui/battle.rb`, `src/ui/skills.rb`, `src/enemy_bars.rb`, `src/battle.rb` | 战场视野 ≥ 85%，机制说明 100% 符合 `012.rb`/脚本真实机制，保留 `5→7→6` 与 `CE10/CE11` |
| **Agent 06** | 可探索地图、江湖手记与探索提示 | `src/data/map_topology*`, `src/ui/map.rb`, `src/ui/journal.rb`, `tools/asset_pipeline/extract_game_data.py` | 无剧透、过滤过场/测试图，基于 62 图/163 转移真实数据 |
| **Agent 07** | 人物志、人物关系图、线索与扩展存档 | `src/ui/characters.rb`, `src/ui/relationships.rb`, `src/ui/clues.rb`, `src/save_ext.rb`, `docs/technical/v0.4-扩展存档与剧情数据架构.md` | 读旧档不泄未来信息，不破坏原 12 段 Marshal 存档格式 |
| **Agent 08** | 人物头像高清修复与角色一致性 | `tools/asset_pipeline/build_character_index.py`, `assets/original-index/character_asset_index.json`, `docs/design/人物美术档案.md`, `assets/hd/portraits/**` | 保留原黑白水墨线稿与五官气质，3 路线对比 + 表情联合审查 |
| **Agent 09** | 行走图、战斗人物与连续插画高清修复 | `assets/hd/characters/**`, `assets/hd/battlers/**`, `work/comparisons/soul_hd/**`, `docs/technical/HD人物修复技术验证报告.md` | 解析 `026.rb`/`027.rb` 非 4 整除裁切边界，连续帧零抖动/脚底零滑动 |
| **Agent 10** | 场景远景、图标、战斗背景与标题高清化 | `assets/hd/panoramas/**`, `assets/hd/icons/**`, `assets/hd/battlebacks/**`, `assets/hd/pictures/**` | 保持三联远景像素对齐与 2:2:1 滚动速比，保留地平线与比例 |
| **Agent 11** | 高清渲染管线、素材加载与性能优化 | `work/experiments/hd_render/**`, `docs/technical/v0.5-高清渲染管线研究报告.md`, `src/hd_loader.rb` | 隔离实测 640×480 vs Hires 规避方案，零闪烁、零泄漏 |
| **Agent 12** | 自动化测试、实机截图与独立视觉审查 | `tests/**`, `VISUAL_REVIEW.md`, `BUGS.md`, `docs/design/screenshots/**` | 独立 100 分视觉审查、全部回归 PASS、多分辨率验收与长时烤机 |
