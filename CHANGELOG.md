# CHANGELOG.md — 《雨血：死镇 Remastered》更新日志

## [v0.4.2] — 六项核心体验修复与霞鹜文楷统一版 (`builds/Rainblood-v0.4.2`)
- **统一字体 (LXGW WenKai v1.530)**：全游戏与 WinForms 启动器（GDI+ `PrivateFontCollection` 直载）统一采用开源标准比例版霞鹜文楷（Regular + Medium，SIL OFL-1.1，1,848 CJK/标点 100% 覆盖、0 缺字），保留原画 `1title.jpg` 红色书法题字；移除旧字体族切换器改为 `小 / 标准 / 大` 字号档位。
- **对白布局与头像修复**：新增 `RB::UI::DialogueGroup` 联合布局单元，5 套候选构图（`above_left`/`above_right`/`below_left`/`below_right`/`bottom_compact`），严格钳制安全区 `[8..632, 8..472]`、等比防拉伸、内容驱动紧凑缩宽、收紧头像间距至 `2px`、收纳停顿金点入框，并重构 CJK 智能重排（消除 `年纪相/近` 断裂、避头避尾、句末优先分页、保护 `那个人` 等词组）。
- **剧情状态机与右上角提示**：修复 `char_zuoshang`/`char_leidan` 头像与解锁错配，消除 `S014`/`S011`/`S025` 剧透；新建 `src/story_state.rb` 与三模式 `src/ui/story_hint.rb`（`immersion`/`brief`/`persistent`），对白/过场/战斗/阅读/菜单自动隐藏，切档/返回标题统一清空通知队列，修复 `notify.rb` 临时位图泄漏与 `explore_hints.rb` 遮挡 `▽`。
- **战斗坐标、选敌与血条重构**：新建 `src/ui/battle_entities.rb`（`BattleEntityView`/`BattleSpatial`/`BattleAlphaCache`/`BattleDebugOverlay`/`BattleAudit`），收口 `RB::EnemyBars` 至 `src/enemy_bars.rb`（修复 `best_cost` 优先级缺陷、天空带无重叠避让、高对比聚焦血条与金线引导），重写 `Arrow_Enemy` 彻底修复 `Spriteset_Battle` 逆序点击错敌 Bug，支持空间方向键、Alpha 掩码/血条点击、滚轮切重叠与完整 36 段脚底椭圆。
- **UI 音效重制**：基于原版自然器物/纸木/衣袂素材精修 12 个 `Audio/SE/UI/ui_*.ogg`（0 削波、>4kHz 显著压降）；新建 `RB::UI::Audio`（`immersive`/`original`/`silent`、同帧去重、优先级抑制、冷却节流）；修复 `src/fx.rb` 中 `UISeVol` 误乘全局 `SE` 音量与真静音。
- **内存与句柄泄漏修复**：将 `Draw.fade_edges` 与 `Assets.masked_portrait` 从 `get_pixel`/`set_pixel` 迁移为单次 `raw_data`/`raw_data=` CPU 批处理（消除 `enableHires=true` 下 +13.8 MB/次 GPU 回读泄漏并提速 42×）；补齐 `Draw.bottom_mist` 缓存释放、消除 `Window_FukiMessage#dispose` 重复分配 `contents`、及时清理 `BattleSpatial.@bar_rects` 并限制 `BattleAlphaCache` 容量、接入节流 `RB.maybe_gc(2.0)`。
- **验证与审查**：全部自动化回归（`smoke`、`dialogue`、`review`、`menu_ui` 16/16、`v04_systems` 23/23、`slots` 115/115、`legacy` 2/2、`combat`、`v042_polish` 22/22）与 4 模式多分辨率校验 PASS；**30 分钟（1,800.1s / 10,753 轮）正常渲染烤机 PASS**（RSS 322.70 → 293.55 MB、存活 `Bitmap` 恒定 44、零崩溃零 `Fail.txt`）；独立 Agent 12 两轮视觉审查 `75/100 → 90/100 PASS`。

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
