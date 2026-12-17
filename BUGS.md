# BUGS.md — 《雨血：死镇 Remastered》已知问题与缺陷追踪

| 编号 | 发现阶段 | 严重度 | 问题描述 | 复现路径/证据 | 状态 | 修复/应对方案 |
|---|---|---|---|---|---|---|
| `BUG-001` | v0.2 | P0 | `enableHires=true` (`fb=2.0`) 导致 `mkxp-z` `GLScissorBox` 1/4 裁切与闪烁 | `docs/technical/v0.2.1-渲染异常排查与修复报告.md` | 已规避（主线关闭 Hires） | v0.5 将在 `work/experiments/hd_render/` 独立验证规避探针或局部高清方案 |
| `BUG-002` | v0.3-alpha1 | P1 | `src/ui/battle.rb:9` 战斗指令“攻击”文案写为“剑刃直击，积蓄杀气”，与 `012.rb` 不符 | `work/scripts/012.rb` `attack_effect` 不加杀气 | 已修复 (v0.3.1) | 改为真实描述 `"挥剑斩击单个敌人（几率触发会心）"` |
| `BUG-003` | v0.3-alpha1 | P1 | 标题、对白、战斗 UI 存在过多规则矩形框、机械细边框、重复副标题与软件控制栏感 | `docs/design/screenshots/alpha1/*.png` | 已修复 (v0.3.1) | 标题、对白与战斗 HUD 已全面水墨化重制并过 R2 独立审查（89/100）；菜单/背包等其余页面于 Sprint 2 继续重制 |
| `BUG-004` | v0.3-alpha1 | P2 | `src/reader.rb`（F1 对白回顾）尚未接入新水墨视觉规范，且未关联说话者与头像，也缺少完整菜单/背包/技能/装备/统一存读档/结算界面 | `docs/v0.3-已知问题与更新日志.md` (`UI-01`, `UI-02`) | 已修复 (v0.3.0) | 全部 12 项 UI 模块均已落地并通过 R2 审查（93/100） |
| `BUG-005` | 原版遗留 | P2 | `Launcher.cs` 暂未暴露 `UIAnim` / `TextSpeed` 等全部新增设置项 | `src/Launcher.cs` vs `src/Rainblood.ini` | 已修复 (v0.3.0) | `Launcher.cs` 已升级 v0.3.0.0 并与游戏内 20 项设置双向同步 |
| `BUG-006` | v0.3.1 R2 | P3 | 标题设置遮罩打开时底层主菜单文字微有透出，战斗技能说明分割线右端收口偏直，选项框弹出时偶见底层地图事件 `▽` | `VISUAL_REVIEW.md` 第 5 节 | 已修复 (v0.3.0) | `TitleMenu#visible=` 即时清底、全局 `ink_divider` 两端渐隐收笔 |
