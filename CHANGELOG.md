# CHANGELOG.md — 《雨血：死镇 Remastered》更新日志

## [v1.0.0] — 最终封版正式发布 (`builds/Rainblood-v1.0` / `builds/Rainblood-v1.0.zip`)
- **战术自动战斗升级（`src/auto.rb` + `tests/auto_strategy.rb`）**：
  - 按原版脚本与敌群机制重构自动战斗决策（针对鬼差、双刀、影魅、雷当、替身、傀儡及神秘客分别制定攻防、回复、破线与血刃连携策略；严格限定仅使用 `悲鸣药` 且不干预引擎 RNG 或战斗态）。
  - 新增 `auto_strategy` 多配置（`base`/`enhanced`/`blade`/`full` 含药/无药）批量实战评估测试并接入 `tools/build.py --test auto_strategy`。
- **`BUG-016` 封版视觉收尾**：
  - 修复 `Window_Item#refresh` 空物品栏在原版 `contents=nil` 下跳过缩高逻辑的缺陷，空道具面板实拍收束为 `68px` 单行紧凑墨带并居中显示空态提示。
  - 重构 `RB::UI::Assets.masked_portrait`：为 `>= 60×60` 头像默认裁除 `2px` 原图边框，为关系图 `<= 56×68` 小肖像节点接入柔和椭圆水墨羽化遮罩，彻底消除 4 个节点硬切矩形边角。
  - 收紧 `DialogueHelper::PORTRAIT_GAP = 0` 并新增非对称 `Draw.fade_edges(..., ex_right:)`，显著收窄对白气泡与头像间的透明空缝（同时维持 `win_rect` 与 `portrait_rect` 零重叠契约）。
- **版本定标与独立交付**：
  - 统一升级 `RB::UI_VERSION = "1.0.0"`、`Launcher.cs`（`1.0.0.0` / `雨血：死镇 · v1.0`）与 `mkxp.json`（`雨血之死镇 · v1.0` / `Rainblood10`）。
  - **全量验证与审查**：11 套自动化回归测试 **`11 / 11 PASS`**（`smoke`、`dialogue`、`review`、`menu_ui` 16 项、`v04_systems` 23 项、`slots` 115 项、`legacy` 2 旧档、`combat`、`v042_polish` 22 项、`v043_fixes` 31 项、`auto_strategy`）；**独立 Agent 12 视觉复核 `93 / 100 PASS`（+2 分，0 P0 / 0 P1 / 15 条红线零触犯）**；原版 `Game/` 843 文件零变动。
  - 交付独立运行目录 `builds/Rainblood-v1.0/`（含编译验证通过的 `Rainblood.exe`）及压缩发行包 `builds/Rainblood-v1.0.zip`（882 文件，189.54 MB）。
- **项目结项说明**：经综合评估 `v0.5` 全量 250+ 美术素材 AI/算法量产质量风险与固定版 `mkxp-z` Hires/特效底层天花板，决定按方案 A 于 `v1.0.0` 正式收口封版，原规划的 `v0.5` 批量高清化与 `v0.6` 动态环境归档留存技术验证报告，不再继续投入开发。

## [v0.4.3] — 22 项核心代码审查与实机反馈全量修复版 (`builds/Rainblood-v0.4.3`)
- **P0 战斗与探索提示修复（4 项）**：
  - `FB-01`：`Window_Help` / `Window_Skill` / `Window_Item` 覆写 `visible=` 立即同步底层水墨面板、高亮与帮助精灵，彻底消除选目标时的面板残留；`RB::EnemyBars#update` 在技能/道具面板展开时隐藏全部敌方血条及引线层，零穿透。
  - `FB-02`（方案 A）：战斗中 `Window_Help#set_enemy` 隐藏冗余顶部敌名条，交由聚焦敌方血条承接敌名/状态/血量；`RB::EnemyBars` 动态避让可见 `Window_Help` 与右上 `F6/F7` 状态区。
  - `FB-03`：优化大型/顶边 Boss 与密集 4 敌血条选位（开放 `MIN_Y=14`、保护自身头脸盒与脚底弧环、惩罚沉底拉长线与 >95px/145px 水平漂移），重写高对比暗墨包边点划线引导线与端点锚标；提亮聚焦 Boss 姓名。
  - `FB-04`：`extract_game_data.py` 与 `build_v04_data.py` 过滤全部 3 个 `trigger>=3` 过场假出口（`M001 E008`、`M002 E001`、`M034 E002`）并重算 `:neighbors`（剔除 `M028→34` 误边）；`ExploreHintsOverlay` 运行时精确校验激活页、`trigger 0..2`、匹配 `201` 与页内门控（`:m028_e001` / `:m028_e002` / `:m001_e030`）。
- **P1 存档原子性、战斗防崩与水墨通透度修复（6 项）**：
  - `CR-01` & `CR-02`：修复 `sidecar_path` / `infer_kind_slot` 对 `.new`/`.bak` 尾缀的处理，统一 `RB::Saves.write` 主档与 `.rbext.json` 伴生档两阶段原子提交与同代 `.bak` 轮转；`Scene_Save` 接入原子写入、失败回滚与预览图 `shot.png` 独立容错；`Scene_Load` 全槽位接入 `RB::Saves.restore` 与 `.bak` 自动回退。
  - `CR-03`：战斗空物品栏显示提示文案并将 `@index = -1`，`Scene_Battle#update_phase3_item_select` 安全拦截 `nil` 物品并蜂鸣+提示。
  - `FB-05`：`Window_BattleResult` 与 `BattleDefeatModal` 将 `Draw.fade_edges` 移至底墨之后、文字之前，统一右对齐基线至 `w - 24`，`+2000` 末位锐利无淡出。
  - `FB-06`：移除 `Draw.ink_wash` `180` 硬下限，按 `ink_paper_tile.png` 实测均值 alpha (`214/255`) 反解底层墨色透明度，合成 alpha 精确匹配目标值（实测 `115.0 / 191.0 / 242.0`）；全局默认 `DialogueAlpha = 75`（可调范围 `45–95`）；书籍模式响应 `DialogueAlpha` 且短纯选项（《黑伤武学》）收束为紧凑宽度 `180px`；清理 `Notify` 重复堆叠底墨。
  - `FB-07`：重制 `assets/ui/brushes/ink_divider.png` 为 `320×6` 暖浅灰金飞白细笔锋（顶底行全透明、左右收尖），`Draw.ink_divider` 渲染高度收窄为 `4px`。
- **P2 战斗交互、防剧透与排版通知修复（8 项）**：
  - `FB-08`：单人队列 `Window_Help#set_actor` 精简为顶部动作指向微条；`Arrow_Enemy#visible=` 同步隐藏敌脚底弧环，`Arrow_Actor` 新增己方金色选中弧环。
  - `FB-09`（闭环 `BUG-013`）：加深战斗左下暗雾（`max_alpha: 244`）与右上 `BattleControlBar` 墨晕（`222`），提亮 `Lv.`、`SP`、`手操` 并加阴影。
  - `CR-04` & `CR-05`：`story_state.rb` 支持 `items_all`/`up_items` 与动态分阶段 `name`/`title`/`portrait` + `display_name_for`；新增 `Q_J05B` 衔接 `S029` 至 `Item 37`，严格门控 `J06`/`CLUE_04`/操偶/左殇 T2/冷荼/关系线；分离 `影魅` 与新条目 `隐狗`（10 角色/10 关系），修复 `小女孩（玉儿）`/`白头客`/`神秘客`/`雷当` 名称/称号/肖像与设定误写；修复关系图 `左殇` 篆印占位、Xiaolin Wu 抗锯齿连线与标签碰撞避让；同步恢复 `J03` 与 `CLUE_06_MOSHA_TOKEN`（消除 stale `S025`）。
  - `CR-06`：`Arrow_Enemy#update` 增加 `@rb_wheel_pos` 滚轮锁定，原位左键确认保留所选后排敌目标。
  - `CR-07`：修复 `Type.wrap` 孤字平衡循环 `cut -= 1` 时机，彻底消除换行重复吐字。
  - `CR-08`：`Notify` 区分即时操作反馈（`:system`/`:critical`/`:save` 无视非地图阻塞即时显示）与延迟提示（`:loot`/`:story`），新增 `clear_deferred`；胜利结算展开时清旧提示条防压边。
  - `CR-09`：`Scene_Battle#update_phase5` 在 `wait==0` 且 `battle_interpreter` 完成后驱动 `@result_window.update`，支持左键点击关闭结算。
- **P3 音频、装备、设置与高清开关修复（4 项）**：
  - `CR-10`：`RB::FX` 拆分 `:battle_se` 与 `:map_se`，`BattleSEVol=0` 不再误静音地图事件 SE。
  - `CR-11`：`Scene_Equip#preview_stats` 改为 `Marshal.load(Marshal.dump(@actor))` 克隆体计算，99 满栈零丢件、零误标新道具。
  - `CR-12`：`RB::FX.reload(reset_session: true)` / `reset_session_speed!`，恢复默认设置即时重置战斗会话倍速。
  - `CR-13`：实测 `mkxp-z (a8f9d9e)` 调用 `Bitmap#hires=nil` 触发段错误；清理 `src/ui/hires_layer.rb` 死代理代码，明确 `engine_hires?`（硬件 2× 帧缓冲）与 `enabled?`（`HiResUI=1` 控制高清立绘与 2× 羽化，`0` 安全回退 1× `Heads/`）。
- **验证与审查**：全部 **10 套自动化回归测试 PASS**（含新增 `tests/v043_fixes.rb` 31/31 全覆盖），4 模式多分辨率校验 `ok: True`；**独立 Agent 12 两轮视觉审查 `76/100 → 91/100 PASS`（0 P0 / 0 P1 / 15 条红线零触犯）**；`Rainblood-v0.4.3` 独立构建及 `Rainblood.exe` 启动器验证通过，`Game/` 843 基准文件零变动。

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
