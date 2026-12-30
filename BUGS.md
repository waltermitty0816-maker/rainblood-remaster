# BUGS.md — 《雨血：死镇 Remastered》已知问题与缺陷追踪

| 编号 | 发现阶段 | 严重度 | 问题描述 | 复现路径/证据 | 状态 | 修复/应对方案 |
|---|---|---|---|---|---|---|
| `BUG-001` | v0.2 | P0 | `enableHires=true` (`fb=2.0`) 导致 `mkxp-z` `GLScissorBox` 1/4 裁切与闪烁 | `docs/technical/v0.2.1-渲染异常排查与修复报告.md` | 已规避（主线关闭 Hires） | v0.5 将在 `work/experiments/hd_render/` 独立验证规避探针或局部高清方案 |
| `BUG-002` | v0.3-alpha1 | P1 | `src/ui/battle.rb:9` 战斗指令“攻击”文案写为“剑刃直击，积蓄杀气”，与 `012.rb` 不符 | `work/scripts/012.rb` `attack_effect` 不加杀气 | 已修复 (v0.3.1) | 改为真实描述 `"挥剑斩击单个敌人（几率触发会心）"` |
| `BUG-003` | v0.3-alpha1 | P1 | 标题、对白、战斗 UI 存在过多规则矩形框、机械细边框、重复副标题与软件控制栏感 | `docs/design/screenshots/alpha1/*.png` | 已修复 (v0.3.1) | 标题、对白与战斗 HUD 已全面水墨化重制并过 R2 独立审查（89/100）；菜单/背包等其余页面于 Sprint 2 继续重制 |
| `BUG-004` | v0.3-alpha1 | P2 | `src/reader.rb`（F1 对白回顾）尚未接入新水墨视觉规范，且未关联说话者与头像，也缺少完整菜单/背包/技能/装备/统一存读档/结算界面 | `docs/v0.3-已知问题与更新日志.md` (`UI-01`, `UI-02`) | 已修复 (v0.3.0) | 全部 12 项 UI 模块均已落地并通过 R2 审查（93/100） |
| `BUG-005` | 原版遗留 | P2 | `Launcher.cs` 暂未暴露 `UIAnim` / `TextSpeed` 等全部新增设置项 | `src/Launcher.cs` vs `src/Rainblood.ini` | 已修复 (v0.3.0) | `Launcher.cs` 已升级 v0.3.0.0 并与游戏内 20 项设置双向同步 |
| `BUG-006` | v0.3.1 R2 | P3 | 标题设置遮罩打开时底层主菜单文字微有透出，战斗技能说明分割线右端收口偏直，选项框弹出时偶见底层地图事件 `▽` | `VISUAL_REVIEW.md` 第 5 节 | 已修复 (v0.3.0) | `TitleMenu#visible=` 即时清底、全局 `ink_divider` 两端渐隐收笔 |
| `BUG-007` | v0.4 实机测试 | P0 | `M005E004P01` 对白气泡过宽（478px）撞上右上角通知，且分体定位存在头像越界裁切风险 | `docs/design/screenshots/v0.4.2/before/before_M005E004P01.png` | 已修复 (v0.4.2) | `DialogueGroup` 联合布局、`PAD_X/Y=16`、内容驱动缩宽至 `397px (62%)`、9 宫格边界校验通过 |
| `BUG-008` | v0.4 实机测试 | P0 | 人物志 `char_zuoshang` 误用雷当头像 `Heads/4.png` 且 `S014` 提前剧透左殇/64日/`S011` 替身/`S025` 魔杀令 | `before_characters_zuoshang.png`, `Baseline.log` | 已修复 (v0.4.2) | 修正 `v04_data.rb` 并新建统一 `src/story_state.rb` 与 `src/ui/story_hint.rb`，过场/对白自动隐藏，切档清队列 |
| `BUG-009` | v0.4 实机测试 | P0 | `Spriteset_Battle` 逆序构建导致 `Arrow_Enemy` 点击错敌，且 `ox=2*fw` 致血条与准星偏离/互叠 | `Baseline.log`, `battle_debug_T002.png` | 已修复 (v0.4.2) | 新建 `BattleEntityView`/`BattleSpatial`/`BattleAlphaCache`，严格按 `enemy.index` 选敌与无重叠血条避让，脚底椭圆 36 段完整 |
| `BUG-010` | v0.4 实机测试 | P1 | 全游戏及启动器混用楷/宋/黑/行书/微软雅黑，缺乏统一视觉语言 | `before_menu.png`, `before_launcher.png` | 已修复 (v0.4.2) | 全游戏统一标准比例 **LXGW WenKai v1.530**（0 缺字），启动器改用 GDI+ `PrivateFontCollection` 直载 |
| `BUG-011` | v0.4 实机测试 | P1 | 原版 UI SE 刺耳电子音（`006-System06` 削波），无去重/冷却，`UISeVol` 误乘全局 `SE` | `docs/testing/audio_samples/audio_metrics.json` | 已修复 (v0.4.2) | 新建 `RB::UI::Audio` 与 12 个自然器物/纸木拟音 `ui_*.ogg`，修复独立音量与同帧去重 |
| `BUG-012` | v0.4.1 | P2 | `tests/slots.rb:35` 仍写死 `640×480` 断言，与 HiRes `Screen.shot` 保存 `1280×960` 不匹配 | `t_slots` 首次运行 | 已修复 (v0.4.2) | 更新断言接受精确 `1×` 或 `2×` HiRes 预览图尺寸，115 项全通过 |
| `BUG-013` | v0.4.2 R2 | P2 | 战斗浅石板底上底部 `魂 Lv.88`/`4972/4972` 暗雾对比度偏弱、金引导线点阵偏疏、左右极贴边对白微小缝隙/灰弧 | `VISUAL_REVIEW.md` 第 9.3 节 | 已修复 (v0.4.3) | `FB-09` 加深底墨 `244`/右上胶囊 `222` 并提亮文字加阴影；`FB-03` 升级高对比暗墨描边点划线引导线；`v0.4.3` Agent 12 R2 复审 91/100 PASS |
| `BUG-014` | v0.4.2 烤机 | P0 | `Draw.fade_edges`/`Assets.masked_portrait` 逐像素 `get_pixel`/`set_pixel` 在 `enableHires=true` 下泄漏 GPU 回读内存（120s 飙至 3,628 MB）；伴随 `bottom_mist` 未释缓存、`Window_FukiMessage#dispose` 重建 `contents`、`@bar_rects` 钉死历史 `Game_Enemy` | `docs/testing/v0.4.2-回归与稳定性测试报告.md` | 已修复 (v0.4.2) | 迁移至 `raw_data`/`raw_data=` 批处理、补齐资源释放与节流 `RB.maybe_gc(2.0)`；30 分钟烤机 10,753 轮 RSS 稳定 293.55 MB、存活 `Bitmap` 恒定 44 |
| `BUG-015` | v0.4.2 审查/实机 | P0–P3 | 《v0.4.2-核心代码审查与实机反馈综合报告》汇总全部 22 项问题（`FB-01`..`FB-09` + `CR-01`..`CR-13`） | `docs/testing/v0.4.3-修复验证与交付报告.md` | 已修复 (v0.4.3) | 全部 22 项按 P0→P1→P2→P3 完成根因修复与专项回归（`v043_fixes` 31/31 + 全套 10 套回归 PASS）；Agent 12 R2 91/100 PASS |
| `BUG-016` | v0.4.3 R2 审查 | P2 | 空道具面板 `03_battle_item_empty.png` 底框仍约 180px 高、密集 `T002` 个别短引线略紧凑、关系图 4 肖像硬边与 2 条未标标签、`12_book_long_text` 停顿点略偏、`13–15` 雷当头像留缝 | `VISUAL_REVIEW.md` 第 10.3 / 11 节 | 核心项已修复 (v1.0.0) | 空道具面板收束为 `68px` 单行墨带；关系图 4 个小肖像接入柔和椭圆水墨羽化；对白头像缝隙收窄 ~45%（保持零重叠契约）。Agent 12 v1.0 复审 **93/100 PASS**，余下极轻微 P2/P3（~6px 亮灰微缝、空态文字偏淡）不阻塞封版，随 v1.0 结项归档 |
