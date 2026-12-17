# TASKS.md — 《雨血：死镇 Remastered》全任务追踪表

| 任务编号 | 所属版本 | 任务名称 | 优先级 | 前置依赖 | 当前状态 | 负责代理 | 修改/产出文件 | 测试结果 | 实际交付位置 | 未解决问题 |
|---|---|---|---|---|---|---|---|---|---|---|
| `T00` | v0.3.1 | 项目治理文档、目录与构建升级 | P0 | — | 已完成 | Agent 01 | `AGENTS.md` 等 10 份文档, `tools/build.py`, `tools/modern.py` | PASS (`v31smoke`) | 根目录 & `tools/` | 待确认 `STXingkai`/`STSong` 渲染效果 |
| `T00b` | v0.3.1 | AAA 游戏 UI 视觉研究与 v2.0 规范 | P0 | `T00` | 已完成 | Agent 02 | `docs/design/AAA-UI视觉研究.md`, `docs/design/v0.3-UI设计规范.md` | — | `docs/design/` | 完成8款AAA调研与原图实测取样 |
| `T00c` | v0.3.1 | 原创水墨 UI 素材与 3 套构图方案 | P0 | `T00b` | 已完成 | Agent 02/03/05 | `assets/ui/**` (17 张透明PNG), `assets/previews/proposals/**` (8张图) | 经 `read_file` 视觉验收通过 | `assets/ui/`, `assets/previews/proposals/` | — |
| `T01` | v0.3.1 | 标题界面二次艺术重制 | P0 | `T00c` | 进行中 | Agent 03 | `src/ui/title.rb`, `src/ui/theme.rb`, `src/ui/assets.rb` | 待测 | `src/ui/title.rb` | — |
| `T02` | v0.3.1 | 对白系统与 F1 回看二次艺术重制 | P0 | `T00c` | 待启动 | Agent 03 | `src/ui/dialogue.rb`, `src/reader.rb` | 待测 | `src/ui/dialogue.rb` | 需强化头像融合并记录说话者 |
| `T03` | v0.3.1 | 战斗 HUD 二次艺术重制 | P0 | `T00c` | 待启动 | Agent 05 | `src/ui/battle.rb`, `src/enemy_bars.rb` | 待测 | `src/ui/battle.rb` | 必须移除“攻击积蓄杀气”错误文案 |
| `T04` | v0.3.2 | 游戏内主菜单重制 | P1 | `T01-T03` | 未开始 | Agent 04 | `src/ui/menu.rb` | — | — | 须按已实现功能裁剪菜单项 |
| `T05` | v0.3.2 | 人物状态界面重制 | P1 | `T04` | 未开始 | Agent 04 | `src/ui/status.rb` | — | — | — |
| `T06` | v0.3.3 | 背包系统重制 | P1 | `T04` | 未开始 | Agent 04 | `src/ui/inventory.rb` | — | — | — |
| `T07` | v0.3.3 | 技能界面重制 | P1 | `T04`, `T20c` | 未开始 | Agent 05 | `src/ui/skills.rb` | — | — | 需覆盖灭杀 8000 杀气与习得条件 |
| `T08` | v0.3.4 | 装备界面重制 | P1 | `T04` | 未开始 | Agent 04 | `src/ui/equipment.rb` | — | — | 需适应黑伤/黑之心精简规模 |
| `T09` | v0.3.5 | 统一存档与读档界面重制 | P1 | `T04` | 未开始 | Agent 04/07 | `src/ui/save_load.rb`, `src/save_features.rb` | — | — | 含自动/快存/12 手动与旧档兼容 |
| `T10` | v0.3.6 | 游戏内设置与启动器同步完善 | P1 | `T04` | 未开始 | Agent 03/01 | `src/ui/settings.rb`, `src/Launcher.cs` | — | — | — |
| `T11` | v0.3.7 | 战斗胜利与失败重挑战界面 | P1 | `T03` | 未开始 | Agent 05 | `src/ui/battle.rb` / `src/battle.rb` | — | — | 失败重战须精准恢复战前状态 |
| `T12` | v0.3.8 | 统一通知管理器 | P1 | `T01-T03` | 未开始 | Agent 03 | `src/runtime.rb`, `src/ui/notify.rb` | — | — | 排队、合并、优先级 |
| `T13` | v0.4 | 可探索江湖地图系统 | P1 | `T00d` | 未开始 | Agent 06 | `src/ui/map.rb` | — | — | 严禁暴露 Map063/测试图 |
| `T14` | v0.4 | 江湖手记剧情日志 | P1 | `T00d`, `T19` | 未开始 | Agent 06 | `src/ui/journal.rb` | — | — | 无剧透 |
| `T15` | v0.4 | 人物志档案 | P1 | `T00d`, `T19`, `T20` | 未开始 | Agent 07 | `src/ui/characters.rb` | — | — | — |
| `T16` | v0.4 | 人物关系图网络 | P1 | `T15`, `T19` | 未开始 | Agent 07 | `src/ui/relationships.rb` | — | — | 水墨档案风格 |
| `T17` | v0.4 | 线索自动收集与轻度提示 | P1 | `T14`, `T19` | 未开始 | Agent 07 | `src/ui/clues.rb` | — | — | 不替玩家解谜 |
| `T18` | v0.4 | 探索交互体验优化 | P2 | `T13` | 未开始 | Agent 06 | `src/ui/explore_hints.rb` | — | — | — |
| `T19` | v0.4 | 扩展数据与旧档兼容机制 | P0 | `T00d` | 数据架构中 | Agent 07 | `docs/technical/v0.4-扩展存档与剧情数据架构.md`, `src/save_ext.rb` | — | — | 严禁串档与未来剧透 |
| `T20` | v0.5 | 全量人物资源索引与美术档案 | P0 | `T00` | 待启动 | Agent 08 | `tools/asset_pipeline/build_character_index.py`, `docs/design/人物美术档案.md` | — | — | — |
| `T21` | v0.5 | 人物头像高清修复（含魂验证） | P0 | `T20` | 待启动 | Agent 08 | `assets/hd/portraits/**`, `work/comparisons/soul_hd/` | — | — | Sprint 1 先验证“魂”3 路线 |
| `T22` | v0.5 | 人物行走图高清化（含魂验证） | P0 | `T20` | 待启动 | Agent 09 | `assets/hd/characters/**`, `work/comparisons/soul_hd/` | — | — | 非 4 整除尺寸边界保护 |
| `T23` | v0.5 | 战斗人物高清化（含魂验证） | P0 | `T20` | 待启动 | Agent 09 | `assets/hd/battlers/**`, `work/comparisons/soul_hd/` | — | — | 保留 `ox/oy` 与 28/32 帧节奏 |
| `T24` | v0.5 | 剧情插画中的人物高清化 | P1 | `T20` | 未开始 | Agent 09/10 | `assets/hd/pictures/**` | — | — | 连续图防逐帧闪烁 |
| `T25` | v0.5 | 高清人物运行时渲染适配研究 | P0 | `T00` | 待启动 | Agent 11 | `docs/technical/v0.5-高清渲染管线研究报告.md`, `work/experiments/hd_render/` | — | — | 严禁复发 `GLScissorBox` 1/4 裁切 |
| `T26` | v0.5 | 场景三联远景高清化 | P1 | `T25` | 未开始 | Agent 10 | `assets/hd/panoramas/**` | — | — | 保持 2:2:1 速比与像素对齐 |
| `T27` | v0.5 | 物品与技能图标高清化 | P1 | `T25` | 未开始 | Agent 10 | `assets/hd/icons/**` | — | — | — |
| `T28` | v0.5 | 战斗背景高清化 | P1 | `T25` | 未开始 | Agent 10 | `assets/hd/battlebacks/**` | — | — | 保持地平线与脚底贴合 |
| `T29` | v0.5 | 标题与过场图片高清化 | P1 | `T25` | 未开始 | Agent 10 | `assets/hd/pictures/**` | — | — | 不添加原图不存在的建筑人物 |
| `T30` | v0.6 | 动态雨景（多层/溅射/室内外） | P2 | `T26` | 未开始 | Agent 11 | — | — | — | 室内屏蔽室外降雨 |
| `T31` | v0.6 | 动态雾气流动性 | P2 | `T26` | 未开始 | Agent 11 | — | — | — | 保留人物可读性 |
| `T32` | v0.6 | 局部动态光影（烛光/窗光/闪电） | P2 | `T26` | 未开始 | Agent 11 | — | — | — | — |
| `T33` | v0.6 | 环境音频过渡与音量分层 | P2 | `T10` | 未开始 | Agent 11 | — | — | — | — |
