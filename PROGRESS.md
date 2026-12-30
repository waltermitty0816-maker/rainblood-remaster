# PROGRESS.md — 《雨血：死镇 Remastered》开发进度日志

## 2026-12-30 · v1.0.0 最终封版正式结项（方案 A 收尾）
- **结项决策**：基于 `HD人物修复技术验证报告.md` 与 `v0.5-高清渲染管线研究报告.md` 的实测结论，全量 `v0.5`（250+ 美术资源批处理）存在 AI 走形/闪帧与风格割裂风险，固定版 `mkxp-z` 在 Hires 与像素级动态光影上已近天花板；按用户确认的方案 A，在现有高完成度基线上收尾封版为 `v1.0.0` 正式结项。
- **已完成并验证**：
  1. **战术自动战斗合入**：纳入 `src/auto.rb` 与 `tests/auto_strategy.rb` 并注册至 `tools/build.py --test auto_strategy`。
  2. **`BUG-016` 封版视觉精修**：修复 `Window_Item#refresh` 空态 `contents=nil` 导致未缩高的问题（收束至 `68px` 单行紧凑墨带）；为 `Assets.masked_portrait` 小尺寸肖像（`<= 56×68`）加入椭圆水墨软羽化并默认裁除 `2px` 原图边；收紧 `PORTRAIT_GAP = 0` 与非对称 `Draw.fade_edges` 缩小对白气泡与头像衔接缝。
  3. **版本统一与全量回归**：升级至 `v1.0.0`（`runtime.rb` / `Launcher.cs` / `modern.py`）；全套 **11 组自动化回归 `11/11 PASS`**；原版 `Game/` 843 文件零变动。
  4. **独立视觉复核**：Agent 12（`edf3f5df-d9bc-4db7-b6a8-f5d9ccb70d42`）独立复审 `docs/design/screenshots/v1.0/` 全部 22 张实机图，评定 **`93 / 100 PASS`**（0 P0 / 0 P1 / 15 条红线零触犯），正式准予封版。
  5. **正式发行构建**：独立交付 `builds/Rainblood-v1.0/`（含通过 `--preview` 校验的 `Rainblood.exe` 启动器）与 `builds/Rainblood-v1.0.zip`（882 文件，189.54 MB，SHA-256 `fdb0df4415c6c9a2393bc733dda5b166dfb848153fb481daa2c1444499dd7f7c`），既有历史构建目录全部保持零改动。

## 2026-12-20 · v0.4.3 全量 22 项核心代码审查与实机反馈修复收官
- **已完成并验证**：
  1. **P0（4 项）**：`FB-01`（`visible=` 即时同步 + 技能/道具面板展开隐藏敌血条与引线）、`FB-02`（方案 A 隐藏选敌顶部冗余 `Window_Help` + 动态避障）、`FB-03`（`MIN_Y=14`、头脸/脚环保护、限制漂移、高对比暗墨描边点划线引导线）、`FB-04`（移除 3 个 `trigger>=3` 过场假出口与 `M028→34` 误边，`ExploreHintsOverlay` 运行时精确校验激活页与页内门控）。
  2. **P1（6 项）**：`CR-01`（手动存档原子写入+失败回滚+预览图解耦）、`CR-02`（`.new`/`.bak` 伴生路径修复与主副档同代原子提交）、`CR-03`（战斗空物品栏安全拦截与空态提示）、`FB-05`（`fade_edges` 移至文字前、`+2000` 右缘基线 `w-24` 对齐）、`FB-06`（移除 `ink_wash` `180` 硬下限实现精确合成透明度 `115.0/191.0/242.0`，全局默认 `DialogueAlpha=75`、范围 `45–95`，书籍模式响应透明度与短选项紧凑宽 `180px`）、`FB-07`（重建 `320×6` 纤细暖浅灰金飞白 `ink_divider.png`）。
  3. **P2（8 项）**：`FB-08`（单人选己方精简提示+互斥金弧环）、`FB-09`（闭环 `BUG-013` 亮砖 `battle1` 对比度）、`CR-04`/`CR-05`（`items_all`/`up_items`、`Q_J05B`、严格门控 `Item 37`、分阶段姓名/称号/肖像、拆分 `影魅` 与新 `隐狗`、修正 `白头客`/`雷当`/`神秘客` 剧透与设定、恢复 `J03`/`CLUE_06_MOSHA_TOKEN`、关系图篆印/抗锯齿/碰撞避让）、`CR-06`（滚轮切敌锁定原位左键确认）、`CR-07`（孤字平衡 `cut` 修复零重复吐字）、`CR-08`（即时操作反馈无视非地图阻塞+`clear_deferred`）、`CR-09`（Phase 5 左键关闭结算）。
  4. **P3（4 项）**：`CR-10`（`BattleSEVol` 与地图 SE 隔离）、`CR-11`（装备预览克隆体计算，99 满栈零丢件）、`CR-12`（恢复默认重置战斗会话倍速）、`CR-13`（实测 `mkxp-z` `Bitmap#hires=nil` 触发段错误，清理死代理代码并让 `HiResUI=0/1` 真实切换高清立绘与 2× 羽化路径）。
  5. **测试、审查与交付**：全部 10 套自动化回归测试 PASS（含 `v043_fixes` 31/31），4 模式多分辨率校验 `ok: True`，180s 稳定性烤机 PASS（748 轮、`LIVE_BMPS` 恒定 44、RSS 356.14→377.49MB、零 `Fail.txt`），`Rainblood-v0.4.3` 独立构建及 `Rainblood.exe` 启动器编译验证通过；Agent 12 两轮独立视觉审查 **`76/100 → 91/100 PASS`**（0 P0 / 0 P1 / 15 条红线零触犯）；基准 `Game/` 843 文件零变动。
- **详细交付报告**：`docs/testing/v0.4.3-修复验证与交付报告.md`。

## 2026-12-20 · v0.4.2 六项体验修复与霞鹜文楷统一专项收官
- **已完成并验证**：
  1. **任务 5（统一霞鹜文楷 LXGW WenKai v1.530）**：官方标准比例版 Regular + Medium + SIL OFL-1.1 归档至 `vendor/fonts/lxgw-wenkai/`；全游戏 1,848 CJK/标点字形 **100.00% 覆盖（0 缺字）**；重构 `tools/modern.py`、`src/runtime.rb`、`src/ui/typography.rb`、`src/ui/settings.rb`、`src/ui/components.rb`、`src/Launcher.cs`（GDI+ `PrivateFontCollection` 直载真文楷，移除旧字体族切换器，保留 `1title.jpg` 题字）。
  2. **任务 1 & 2（联合 `DialogueGroup` 布局与中文智能重排）**：重构 `src/ui/dialogue.rb` 与 `src/ui/typography.rb`、`src/ui/assets.rb`；修复 `PAD_X/Y=16`、`M005E004P01` 宽缩至 `397px (62.0%)`、9 宫格边界 100% 安全、头像等比无裁切、消除 `年纪相/近` 撕裂、句末优先分页、紧缩头像间距至 `2px` 并收纳停顿金点入框。
  3. **任务 3（剧情状态机与右上角提示重构）**：修正 `src/data/v04_data.rb` 中 `char_zuoshang`/`char_leidan` 头像与解锁错配及 `S014`/`S011`/`S025` 剧透；新建 `src/story_state.rb`、`src/ui/story_hint.rb`（三模式 + 全场景自动隐藏）；修复 `src/ui/notify.rb` 测量泄漏与阻塞逻辑；`src/save_ext.rb` 切档/标题/读档统一清队列并修正 `Map005` 回填条件；抬升 `src/ui/explore_hints.rb` 避让原版 `▽`。
  4. **任务 6（战斗实体空间模型、选敌与血条重构）**：新建 `src/ui/battle_entities.rb`（`BattleEntityView`、`BattleSpatial`、`BattleAlphaCache`、`BattleDebugOverlay`、`BattleAudit`）；收口 `RB::EnemyBars` 至 `src/enemy_bars.rb`（修复 `best_cost` 优先级缺陷，新增天空带无重叠避让与金线引导、聚焦满透明度高对比血条）；重写 `Arrow_Enemy` 修复 `Spriteset_Battle` 逆序错选 Bug，支持空间方向键、Alpha 掩码+血条鼠标点击、滚轮切换与完整 36 段脚底椭圆。
  5. **任务 4（UI 音效重制与去重）**：编写 `tools/audio/build_ui_audio.py` 生成 12 个自然器物/纸木/衣袂拟音（`assets/audio/ui/*.ogg`，0 削波、>4kHz 显著降低）；新建 `src/ui/audio.rb`（`immersive`/`original`/`silent`、同帧去重、优先级抑制、冷却节流）；修复 `src/fx.rb` 独立 `UISeVol` 音量控制与真静音。
  6. **验收与交付**：全套回归（`smoke`、`dialogue`、`review`、`menu_ui` 16/16、`v04_systems` 23/23、`slots` 115/115、`legacy` 2/2、`combat`、`v042_polish` 22/22）与 4 模式多分辨率校验全部 PASS；定位并修复 5 项内存/句柄泄漏（`fade_edges`/`masked_portrait` `get_pixel`/`set_pixel` GPU 回读泄漏等），完成 **30 分钟（1,800.1s / 10,753 轮）正常渲染稳定性烤机**（RSS 322.70 → 293.55 MB、净漂移 −29.15 MB、存活 `Bitmap` 恒定 44、句柄平稳 8,335–12,890、零崩溃零 `Fail.txt`，见 `docs/testing/v0.4.2_soak_metrics.csv`）；独立 Agent 12 两轮视觉审查 `75/100 → 90/100 PASS`；`builds/Rainblood-v0.4.2/` 与 `builds/Rainblood-v0.4.2.zip` 已重新构建并通过解压冷启动校验，基准 `Game/` 843 文件零变动。
- **待用户实机确认**：主观 UI 音效听感（试听样本位于 `docs/testing/audio_samples/`）与 Agent 12 R2 轻微 P2 项（`BUG-013`）。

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

## 2026-12-18 · Sprint 2 收官（v0.3 全套 UI 重制封版交付）
- **已完成并验证**：
  1. **全套系统级 UI 重制（T04–T12）**：
     - 统一通知管理器 `src/ui/notify.rb`（同类 `+N` 合并、优先级排队、左下存档/右上战利品错位、新物追踪）。
     - 江湖档案主菜单 `src/ui/menu.rb`（开放非对称布局 + `MenuRegistry` 扩展点，零占位按钮）与人物状态 `src/ui/status.rb`（以 `1_4x.png` `160×202` 高清头像为中心，8 项可聚焦属性真实释义）。
     - 行囊背包 `src/ui/inventory.rb`（4 分类、Tab 排序、旧金新物标、记忆光标、丹药与事件器物使用）、武学技能 `src/ui/skills.rb`（11 招真实武学机制与平时运功《夜色》）、随身兵甲 `src/ui/equipment.rb`（精简兵刃/佩饰双槽对比与零漂移取消还原）。
     - 统一存读档 `src/ui/save_load.rb`（整合自动/快存/12 手动、覆盖确认、损坏识别与安全回退，完整兼容 `Window_File` 与 `slots.rb`）。
     - 全量设置 `src/ui/settings.rb` + `src/fx.rb` + `src/Launcher.cs` + `src/Rainblood.ini`（20 项参数双向同步、四路分层音量、震动与环境效分级、原位改键与恢复默认，编译交付 `builds/Rainblood-v0.3/Rainblood.exe`）。
     - 战斗结算横卷 `Window_BattleResult`（经验/银两/升级/分组掉落 `×N`）与战败重挑战 `BattleDefeatModal`（战前 10 段状态快照精准回溯，零重复掉落/开关污染）。
  2. **独立视觉双轮审查与 7 项全回归闭环**：
     - Agent 12 首轮 80/100（指出 2 项 P0、5 项 P1）→ 全面整改（设置右移 `x=290` 避让题字、清洗源码词条、单屏唯一朱砂焦点、统一 `内力/技防` 术语、`Draw.item_icon` 裁去原版 1px 灰框、34–38% 开放左栏非对称重构、去方括号页脚）→ 第二轮复核 **93 / 100** 正式通过（`VISUAL_REVIEW.md` 第 7 节，P0/P1 清零，15 条设计红线零触犯）。
     - 最终代码上 `build.verify()` 确认 `Game/` 843 文件零变动；全部 7 项回归（`v30smoke` / `v30dialogue` / `v30review` / `v30menu` 16项 / `v30slots` 115项 / `v30legacy` 2旧档 / `v30combat` T019）全部 PASS，零引擎 `BUG:` 警告。
     - 可独立运行版本已交付于 `builds/Rainblood-v0.3/`（含 `Game.exe` 与 `Rainblood.exe` 启动器）。
- **下一步**：进入 Sprint 3 规划与执行（`v0.4`：可探索江湖地图、江湖手记、人物志、人物关系图、线索系统、探索交互提示与 `.rbext.json` 扩展存档 -> `builds/Rainblood-v0.4`）。

## 2026-12-18 · Sprint 3 收官（v0.4 探索与剧情辅助系统封版交付，按用户指示暂停于此）
- **已完成并验证**：
  1. **真实剧情与拓扑数据生成（`tools/asset_pipeline/build_v04_data.py` -> `src/data/v04_data.rb`）**：
     - 提炼 29 张真实可玩地图（过滤测试/过场图）与无重叠手绘坐标、10 个主线里程碑、9 名关键人物分阶档案、9 条人物关系脉络与 8 条含原话摘录的线索，彻底清洗内部开关/变量编号。
  2. **`.rbext.json` 扩展存档与零剧透核心引擎（`T19`，`src/save_ext.rb`）**：
     - 实现纯 Ruby `RB::MiniJSON` 与 `RB::ExtState`，建立三层防剧透机制（标题/新游戏/读档强制清零、附属档 `save_count/magic_number/frame_count/map_id/actor1_level` 严格指纹绑定、实时开关/变量/物品裁剪）、原子 `.new`/`.bak` 写入与旧版 `.rxdata` 安全回溯重建，完整兼容原 12 段 Marshal 存档格式。
  3. **六大探索与剧情辅助界面（`T13–T18`）**：
     - 江湖舆图 `src/ui/map.rb`（已探区域、未知 `?` 雾点、缩放平移、自定义落笔标记、手绘圆印与防穿字地名避让）。
     - 江湖手记 `src/ui/journal.rb`（当前查探方向与已历章节卷目）。
     - 人物志 `src/ui/characters.rb` 与人物关系图谱 `src/ui/relationships.rb`（按真实进度渐进解锁、红/金/青灰三类关系连线、无框墨扫标签、`Q/W` 互切与缩放）。
     - 线索案卷 `src/ui/clues.rb`（器物物证/江湖见闻分栏、连贯原话摘录与可开关轻度思路提示）。
     - 探索微标 `src/ui/explore_hints.rb`（自由探索态邻近事件/出口克制提示，对话/过场/战斗自动隐退）。
     - 同步更新 `src/ui/menu.rb`（12 项完整江湖卷宗菜单动态行高）、`src/runtime.rb`（`UI_VERSION = "0.4.0"`）、`tools/build.py` 与 `tools/modern.py`（`Preview040`）。
  4. **全量 8 项自动化回归与 Agent 12 双轮独立视觉审查闭环**：
     - `build.verify()` 确认 `Game/` 843 文件零变动；全部 8 项回归（`v40r_smoke` / `v40r_dialogue` / `v40r_review` / `v40r_menu` / `v40r_sys` 23项含回读早期旧档防剧透与篡改拒绝 / `v40r_slots` 115项 / `v40r_legacy` 2旧档 / `v40r_combat`）全部 PASS。
     - Agent 12 独立视觉审查 R1 76/100（指出 2 项 P0、1 项 P1）→ 全数修复（原话合并连句、雷当胸像精准裁切、去硬红框改墨晕剑痕、去纯黑标签框、舆图圆印与地名避让）→ R2 复审 **89 / 100** 正式通过（`VISUAL_REVIEW.md` 第 8 节，P0/P1 清零）。
     - 独立可玩版本已交付：`builds/Rainblood-v0.4/`（含 `Game.exe`、`Rainblood.exe` 启动器与 7 张实机截图 `docs/design/screenshots/v0.4/`）。
- **暂停说明**：按用户明确指示「0.4做完就停下吧」，在 v0.4 封版提交后停止；v0.5 批量高清化与 v0.6 动态环境留待后续会话继续。

## 2026-12-18 · v0.4.1 独立 2× 真高清 UI 渲染层升级
- **已完成并验证**：
  1. 新增独立高清 UI 渲染层 `src/ui/hires_layer.rb`（`RB::UI::HiRes.bitmap` + 自动维护 `GLScissorBox` 34×34 刷新探针），并在 `tools/modern.py` 启用 `enableHires=true, framebufferScalingFactor=2.0, textureScalingFactor=2.0, atlasScalingFactor=2.0, fontHinting=1`，在 `src/Rainblood.ini` 增加 `HiResUI=1` 配置项。
  2. 将全部 18 个现代 UI 模块（80 处 UI 画布）与 `src/ui/typography.rb`、`src/ui/assets.rb` 接入 `2×` 真高清渲染：所有中文文字（含 12px 细字）按 2× 真物理像素（`1280×960`）锐利栅格化，魂高清立绘与透明水墨素材按原生高分直出，同时保持全部地图/事件/战斗逻辑坐标在 `640×480` 下零改动。
  3. 实测全部 8 项自动化回归（`v41hr_smoke`/`dialogue`/`review`/`menu_ui`/`v04_systems`/`slots`/`legacy`/`combat`）与 `Game/` 843 文件校验全数 PASS，零崩溃、零 1/4 黑屏裁切、零闪烁；实机重截全部 7 张 `1280×960` v0.4 画面交付至 `builds/Rainblood-v0.4/` 与 `docs/design/screenshots/v0.4/`。
