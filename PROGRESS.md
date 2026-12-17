# PROGRESS.md — 《雨血：死镇 Remastered》开发进度日志

## 2026-12-18 · Sprint 1 启动
- **状态核查**：
  - 仓库分支 `phase-3/v0.3`，最新提交 `941524a`（`v0.3.0-alpha1`）。
  - 审阅全部 `docs/technical/`（01–06 章）、`v0.2.1-渲染异常排查与修复报告.md`、`docs/design/v0.3-UI设计规范.md` 及 `docs/design/screenshots/alpha1/` 实机截图。
  - **关键事实确认**：
    1. 本机 Python 3.12.10 已安装 `Pillow 12.2.0`、`numpy 2.4.6`、`scipy`。
    2. 本机 `C:\Windows\Fonts` 拥有 `simkai.ttf` (`KaiTi`)、`simhei.ttf` (`SimHei`)、`STXINGKA.TTF` (`STXingkai`)、`STSONG.TTF` (`STSong`)、`STFANGSO.TTF` (`STFangsong`)、`simfang.ttf` (`FangSong`)。
    3. 核查 `work/scripts/012.rb` 与 `docs/technical/03-战斗与数值.md` 证实：普通攻击**不会积蓄杀气**，`src/ui/battle.rb` 第 9 行 `"剑刃直击，积蓄杀气"` 属于机制误写，必须在 v0.3.1 纠正。
    4. 审查 `alpha1` 实机截图确认：标题右侧存在统一半透矩形与“续行卡片”、对白气泡/选项框仍是规则矩形加左侧竖红条、战斗下方两块等高黑框卡片与右上软件按钮条具有明显程序化模板感，需在 v0.3.1 彻底重构。
- **当前动作**：已完成 Sprint 1（`v0.3.1`），正式转入 Sprint 2（`v0.3.2–v0.3.9`）。

## 2026-12-18 · Sprint 1 收官（v0.3.1 核心界面二次重制 + 基础科研闭环）
- **已完成并验证**：
  1. **AAA UI 研究与 v2.0 规范（T00b / T00c）**：完成 `docs/design/AAA-UI视觉研究.md` 与 `docs/design/v0.3-UI设计规范.md`；生成并裁切 17 张透明水墨素材（`assets/ui/`）及 3 套构图方案 8 张预览图（`assets/previews/proposals/`），选定标题 A+C 与战斗 C 方案。
  2. **v0.3.1 标题、对白/回看与战斗 HUD 落地（T01–T03）**：
     - 标题采用右侧开放布局、悬丝延展焦点线、朱砂方印与无框 `[F8]` 提示（`src/ui/title.rb`）。
     - 对白重构为冷墨微底气泡、弧形笔锋甩尾指针、头像边缘羽化融合、枯金停顿微点，并同步升级 `src/reader.rb` 支持说话者名称、头像索引与零剧透记录（`src/ui/dialogue.rb`, `src/reader.rb`）。
     - 战斗 HUD 采用底部暗雾渐隐、羽化立绘、血痕体力条、破剑青银杀气槽、真实机制文案（移除攻击加杀气误写）、收窄至 `456px` 不遮挡魂本体的技能/物品卷轴、以及非红 `F6 自动`/`F7 倍速` 与悬浮说明（`src/ui/battle.rb`）。
  3. **真实游戏数据与架构底座（T00d / T19）**：提取全量 69 技能、53 道具、34 装备、62 图/163 转移与剧情非剧透规则至 `assets/original-index/*.json`，完成 `docs/technical/v0.4-扩展存档与剧情数据架构.md`。
  4. **魂 HD 验证与高清渲染隔离实验（T20–T23 / T25）**：建立 160 个角色关联索引与《人物美术档案.md》，完成“魂”头像/行走图/战斗图三路线高清对比与 `work/comparisons/soul_hd/` 交付；完成 `work/experiments/hd_render/` 渲染实测与《v0.5-高清渲染管线研究报告.md`。
  5. **测试与视觉双审闭环**：6 项回归（`v31smoke`, `v31dialogue`, `v31review`, `v31slots`, `v31legacy`, `v31combat`）全部 PASS，零引擎 `BUG:` 警告；Agent 12 第二轮独立视觉审查通过 **89 / 100**（`VISUAL_REVIEW.md` 第 5 节）。
- **待跟进（转入 Sprint 2 / Sprint 4）**：
  - `T10` / `T01`：`QuickSettingsModal` 打开时彻底隐去底层主菜单淡影；技能说明分割线右端飞白淡出。
  - Sprint 4：按 Agent 12 审核意见精修 `1-2 (Angry)` 嘴部、`soul4` 路线与 `soulbattler` 左缘安全边距后推广全角色 HD。
- **下一步**：全面推进 Sprint 2（`T04–T12` 剩余全部 UI 系统重制，产出 `builds/Rainblood-v0.3`）。
