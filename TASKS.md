# TASKS.md — 《雨血：死镇 Remastered》全任务追踪表

| 任务编号 | 所属版本 | 任务名称 | 优先级 | 前置依赖 | 当前状态 | 负责代理 | 修改/产出文件 | 测试结果 | 实际交付位置 | 未解决问题 |
|---|---|---|---|---|---|---|---|---|---|---|
| `T00` | v0.3.1 | 项目治理文档、目录与构建升级 | P0 | — | 已完成 | Agent 01 | `AGENTS.md` 等 10 份文档, `tools/build.py`, `tools/modern.py` | PASS (`v31smoke`) | 根目录 & `tools/` | 待确认 `STXingkai`/`STSong` 渲染效果 |
| `T00b` | v0.3.1 | AAA 游戏 UI 视觉研究与 v2.0 规范 | P0 | `T00` | 已完成 | Agent 02 | `docs/design/AAA-UI视觉研究.md`, `docs/design/v0.3-UI设计规范.md` | — | `docs/design/` | 完成8款AAA调研与原图实测取样 |
| `T00c` | v0.3.1 | 原创水墨 UI 素材与 3 套构图方案 | P0 | `T00b` | 已完成 | Agent 02/03/05 | `assets/ui/**` (17 张透明PNG), `assets/previews/proposals/**` (8张图) | 经 `read_file` 视觉验收通过 | `assets/ui/`, `assets/previews/proposals/` | — |
| `T01` | v0.3.1 | 标题界面二次艺术重制 | P0 | `T00c` | 已完成 | Agent 03 | `src/ui/title.rb`, `src/ui/theme.rb`, `src/ui/assets.rb`, `src/ui/components.rb` | PASS (6/6 回归 + R2 89/100) | `src/ui/title.rb` | 轻微优化项归入 T10 遮罩底透层 |
| `T02` | v0.3.1 | 对白系统与 F1 回看二次艺术重制 | P0 | `T00c` | 已完成 | Agent 03 | `src/ui/dialogue.rb`, `src/reader.rb` | PASS (`v31dialogue`, `v31review` + R2 89/100) | `src/ui/dialogue.rb`, `src/reader.rb` | — |
| `T03` | v0.3.1 | 战斗 HUD 二次艺术重制 | P0 | `T00c` | 已完成 | Agent 05 | `src/ui/battle.rb`, `src/enemy_bars.rb` | PASS (`v31combat` 2182帧 + R2 89/100) | `src/ui/battle.rb` | 分割线收口飞白化并入 v0.3.2 打磨 |
| `T04` | v0.3.2 | 游戏内主菜单重制 | P1 | `T01-T03` | 已完成 | Agent 04 | `src/ui/menu.rb` | PASS (`v30menu` + R2 93/100) | `builds/Rainblood-v0.3` | 无占位按钮，预留 `MenuRegistry` 供 v0.4 接入 |
| `T05` | v0.3.2 | 人物状态界面重制 | P1 | `T04` | 已完成 | Agent 04 | `src/ui/status.rb` | PASS (`v30menu` + R2 93/100) | `builds/Rainblood-v0.3` | 居中展示 `1_4x.png` 高清母版（160×202） |
| `T06` | v0.3.3 | 背包系统重制 | P1 | `T04` | 已完成 | Agent 04 | `src/ui/inventory.rb` | PASS (`v30menu` + R2 93/100) | `builds/Rainblood-v0.3` | 4分类+排序+旧金新标+去1px灰框图标 |
| `T07` | v0.3.3 | 技能界面重制 | P1 | `T04`, `T20c` | 已完成 | Agent 05 | `src/ui/skills.rb` | PASS (`v30menu` + R2 93/100) | `builds/Rainblood-v0.3` | 纯武侠语义、覆盖夜色/灭杀8000杀气/增强技 |
| `T08` | v0.3.4 | 装备界面重制 | P1 | `T04` | 已完成 | Agent 04 | `src/ui/equipment.rb` | PASS (`v30menu` + R2 93/100) | `builds/Rainblood-v0.3` | 精简兵刃/佩饰双槽对比，取消零漂移 |
| `T09` | v0.3.5 | 统一存档与读档界面重制 | P1 | `T04` | 已完成 | Agent 04/07 | `src/ui/save_load.rb`, `src/save_features.rb` | PASS (`v30slots` 115项 + `v30legacy` + R2 93/100) | `builds/Rainblood-v0.3` | 整合自动/快存/12手动、损毁检测与覆盖确认 |
| `T10` | v0.3.6 | 游戏内设置与启动器同步完善 | P1 | `T04` | 已完成 | Agent 03/01 | `src/ui/settings.rb`, `src/fx.rb`, `src/Launcher.cs`, `src/Rainblood.ini` | PASS (`v30menu` + csc编译 + R2 93/100) | `builds/Rainblood-v0.3/Rainblood.exe` | 20项配置双向同步、原位改键与恢复默认 |
| `T11` | v0.3.7 | 战斗胜利与失败重挑战界面 | P1 | `T03` | 已完成 | Agent 05 | `src/ui/battle.rb`, `src/battle.rb` | PASS (`v30combat` + `v30menu` 快照还原 + R2 93/100) | `builds/Rainblood-v0.3` | 战前状态精准快照还原，零重复掉落/开关污染 |
| `T12` | v0.3.8 | 统一通知管理器 | P1 | `T01-T03` | 已完成 | Agent 03 | `src/runtime.rb`, `src/ui/notify.rb` | PASS (`v30menu` + R2 93/100) | `builds/Rainblood-v0.3` | 队列、同类+N合并、优先级与错位防遮挡 |
| `T13` | v0.4 | 可探索江湖地图系统 | P1 | `T00d` | 已完成 | Agent 06 | `src/ui/map.rb`, `src/data/v04_data.rb` | PASS (`v40r_sys` 23项 + `v40r_menu` + R2 89/100) | `builds/Rainblood-v0.4` | 29 张真实可玩图/未探雾点/手绘圆印与地名避让，彻底过滤测试/过场图 |
| `T14` | v0.4 | 江湖手记剧情日志 | P1 | `T00d`, `T19` | 已完成 | Agent 06 | `src/ui/journal.rb` | PASS (`v40r_sys` + `v40r_menu` + R2 89/100) | `builds/Rainblood-v0.4` | 10 阶段实据里程碑，零剧透 |
| `T15` | v0.4 | 人物志档案 | P1 | `T00d`, `T19`, `T20` | 已完成 | Agent 07 | `src/ui/characters.rb` | PASS (`v40r_sys` + `v40r_menu` + R2 89/100) | `builds/Rainblood-v0.4` | 9 名关键人物分阶解锁，支持 Q/W 切换关系图 |
| `T16` | v0.4 | 人物关系图网络 | P1 | `T15`, `T19` | 已完成 | Agent 07 | `src/ui/relationships.rb` | PASS (`v40r_sys` + `v40r_menu` + R2 89/100) | `builds/Rainblood-v0.4` | 水墨档案图谱、红/金/青灰连线与缩放，P2 羽化可于 v0.5 顺手补强 |
| `T17` | v0.4 | 线索自动收集与轻度提示 | P1 | `T14`, `T19` | 已完成 | Agent 07 | `src/ui/clues.rb` | PASS (`v40r_sys` + `v40r_menu` + R2 89/100) | `builds/Rainblood-v0.4` | 8 条真实物证/见闻、完整原话摘录与可选轻度提示 |
| `T18` | v0.4 | 探索交互体验优化 | P2 | `T13` | 已完成 | Agent 06 | `src/ui/explore_hints.rb` | PASS (`v40r_sys` + R2 89/100) | `builds/Rainblood-v0.4` | 自由探索态克制出口/探查微标，对话/战斗自动隐退 |
| `T19` | v0.4 | 扩展数据与旧档兼容机制 | P0 | `T00d` | 已完成 | Agent 07 | `src/save_ext.rb`, `tests/v04_systems.rb`, `docs/technical/v0.4-扩展存档与剧情数据架构.md` | PASS (`v40r_sys` 23/23 + `v40r_slots` 115/115 + `v40r_legacy` 2/2) | `builds/Rainblood-v0.4` | `.rbext.json` 附属档三层防剧透校验、旧档安全重建、零串档 |
| `T20` | v0.5 | 全量人物资源索引与美术档案 | P0 | `T00` | 已完成 | Agent 08 | `tools/asset_pipeline/build_character_index.py`, `assets/original-index/character_asset_index.json`, `docs/design/人物美术档案.md` | 160 资产完整映射 | `assets/original-index/` | — |
| `T21` | v0.5 | 人物头像高清修复（含魂验证） | P0 | `T20` | 魂验证完成 | Agent 08 | `tools/asset_pipeline/soul_hd_pipeline.py`, `assets/hd/portraits/`, `work/comparisons/soul_hd/` | 3 路线对比完成 | `assets/hd/portraits/` | Sprint 4 精修 `1-2` 嘴部并全量扩批 |
| `T22` | v0.5 | 人物行走图高清化（含魂验证） | P0 | `T20` | 魂验证完成 | Agent 09 | `assets/hd/characters/`, `work/comparisons/soul_hd/`, `docs/technical/HD人物修复技术验证报告.md` | GIF 验证 + 非整除边界提取 | `assets/hd/characters/` | Sprint 4 整改 `soul4` 路线并全量扩批 |
| `T23` | v0.5 | 战斗人物高清化（含魂验证） | P0 | `T20` | 魂验证完成 | Agent 09 | `assets/hd/battlers/`, `work/comparisons/soul_hd/` | GIF 验证通过 | `assets/hd/battlers/` | Sprint 4 增加 `soulbattler` 左缘留白并全量扩批 |
| `T24` | v0.5 | 剧情插画中的人物高清化 | P1 | `T20` | 未开始 | Agent 09/10 | `assets/hd/pictures/**` | — | — | 连续图防逐帧闪烁 |
| `T25` | v0.5 | 高清人物运行时渲染适配研究 | P0 | `T00` | 研究完成 | Agent 11 | `docs/technical/v0.5-高清渲染管线研究报告.md`, `work/experiments/hd_render/` | 0/178 裁切实测完成 | `docs/technical/` | Sprint 4 实现 `src/hd_loader.rb` 双模式 |
| `T26` | v0.5 | 场景三联远景高清化 | P1 | `T25` | 未开始 | Agent 10 | `assets/hd/panoramas/**` | — | — | 保持 2:2:1 速比与像素对齐 |
| `T27` | v0.5 | 物品与技能图标高清化 | P1 | `T25` | 未开始 | Agent 10 | `assets/hd/icons/**` | — | — | — |
| `T28` | v0.5 | 战斗背景高清化 | P1 | `T25` | 未开始 | Agent 10 | `assets/hd/battlebacks/**` | — | — | 保持地平线与脚底贴合 |
| `T29` | v0.5 | 标题与过场图片高清化 | P1 | `T25` | 未开始 | Agent 10 | `assets/hd/pictures/**` | — | — | 不添加原图不存在的建筑人物 |
| `T30` | v0.6 | 动态雨景（多层/溅射/室内外） | P2 | `T26` | 未开始 | Agent 11 | — | — | — | 室内屏蔽室外降雨 |
| `T31` | v0.6 | 动态雾气流动性 | P2 | `T26` | 未开始 | Agent 11 | — | — | — | 保留人物可读性 |
| `T32` | v0.6 | 局部动态光影（烛光/窗光/闪电） | P2 | `T26` | 未开始 | Agent 11 | — | — | — | — |
| `T33` | v0.6 | 环境音频过渡与音量分层 | P2 | `T10` | 未开始 | Agent 11 | — | — | — | — |
