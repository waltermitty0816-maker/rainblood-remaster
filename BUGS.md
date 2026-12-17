# BUGS.md — 《雨血：死镇 Remastered》已知问题与缺陷追踪

| 编号 | 发现阶段 | 严重度 | 问题描述 | 复现路径/证据 | 状态 | 修复/应对方案 |
|---|---|---|---|---|---|---|
| `BUG-001` | v0.2 | P0 | `enableHires=true` (`fb=2.0`) 导致 `mkxp-z` `GLScissorBox` 1/4 裁切与闪烁 | `docs/technical/v0.2.1-渲染异常排查与修复报告.md` | 已规避（主线关闭 Hires） | v0.5 将在 `work/experiments/hd_render/` 独立验证规避探针或局部高清方案 |
| `BUG-002` | v0.3-alpha1 | P1 | `src/ui/battle.rb:9` 战斗指令“攻击”文案写为“剑刃直击，积蓄杀气”，与 `012.rb` 不符 | `work/scripts/012.rb` `attack_effect` 不加杀气 | 待修复 (v0.3.1) | 核实真实战斗机制后全面修正为准确武侠描述 |
| `BUG-003` | v0.3-alpha1 | P1 | 标题、对白、战斗 UI 存在过多规则矩形框、机械细边框、重复副标题与软件控制栏感 | `docs/design/screenshots/alpha1/*.png` | 待修复 (v0.3.1) | 制作 `assets/ui/` 透明水墨素材并进行二次艺术重构 |
| `BUG-004` | v0.3-alpha1 | P2 | `src/reader.rb`（F1 对白回顾）尚未接入新水墨视觉规范，且未关联说话者与头像，也缺少完整菜单/背包/技能/装备/统一存读档/结算界面 | `docs/v0.3-已知问题与更新日志.md` (`UI-01`, `UI-02`) | 规划中 (v0.3.1–v0.3.9) | Sprint 1 升级 `src/reader.rb`；Sprint 2 完成剩余全套界面 |
| `BUG-005` | 原版遗留 | P2 | `Launcher.cs` 暂未暴露 `UIAnim` / `TextSpeed` 等全部新增设置项 | `src/Launcher.cs` vs `src/Rainblood.ini` | 待修复 (v0.3.6) | Task 10 统一游戏内设置与启动器控件 |
