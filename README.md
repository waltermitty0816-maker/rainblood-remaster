# 《雨血：死镇 Remastered》v1.0 正式版

国产经典黑暗武侠 RPG《雨血：死镇》（RPG Maker XP / RGSS1）现代化复刻最终封版。基于 `mkxp-z` 运行时，在严格保持原版 843 个基础文件、剧情脚本、战斗数值与 12 段 Marshal 存档语义零破坏的前提下，完成全套水墨 UI 重制、统一字体与拟音、无剧透探索辅助及战术自动战斗升级。

- [更新日志](CHANGELOG.md) · [项目总览](PROJECT.md) · [视觉审查记录](VISUAL_REVIEW.md) · [原版技术档案](技术档案.md)

## 运行方式

打开独立发行目录 `builds/Rainblood-v1.0`（或解压 `builds/Rainblood-v1.0.zip`），运行 **`Rainblood.exe`** 即可通过中文启动器配置并启动游戏（亦可直接运行 `Game.exe`）。

- **显示与字体**：内置开源标准比例 **霞鹜文楷（LXGW WenKai v1.530，SIL OFL-1.1）**，0 缺字，默认启用 2× 高清 UI 渲染层（`1280×960` 锐利输出），支持自适应 / 1× / 2× / 3× / 全屏。
- **常用快捷键**：`F1` 对白回看 · `F5` 快速存档 · `F6` 战斗自动/手操切换 · `F7` 战斗倍速 · `F8` 读取自动档 · `F9` 读取快速档 · 菜单内 `Q/W` 切换人物志与人物关系图谱。
- **旧存档兼容**：完整支持读取原版 `Yuxue1_*.rxdata` 存档，自动按当前进度无剧透重建舆图、手记、人物志与线索档案。

## 核心特性总览（v0.1 → v1.0）

1. **全套水墨 UI 重制**：重制标题、联合对白气泡与 F1 回看、战斗 HUD/选敌/血条/胜利结算/战败快照重挑战、江湖卷宗主菜单、人物状态、行囊背包、武学技能、兵甲对比、统一存读档（自动/快存/12 手动）与 3 页签 20 项游戏内设置（与 `Rainblood.exe` 双向同步 `Rainblood.ini`）。
2. **无剧透探索与剧情辅助**：内置 29 张真实可玩地图手绘舆图、江湖手记、分阶段人物志、水墨人物关系图谱、线索案卷、探索出口微标及版本化伴生扩展存档（`.rbext.json` + 主副档同代原子 `.bak` 轮转）。
3. **体验与战斗增强**：12 个自然器物/纸木拟音 UI 音效与独立音量控制；针对各敌群与 Boss 机制定制的战术自动战斗策略（`src/auto.rb`）；30 分钟正常渲染稳定性烤机零内存泄漏验证。

## 仓库结构

- `Game/`：843 个原版只读基准文件，`baseline-sha256.csv` 校验零变动。
- `src/`：Ruby 游戏增强与 UI 模块（`src/ui/`、`src/data/`）、C# 中文启动器（`src/Launcher.cs`）与默认配置（`src/Rainblood.ini`）。
- `assets/`：原创透明水墨 UI 素材（`assets/ui/`）、UI 拟音（`assets/audio/ui/`）、原始数据索引与主角“魂”HD 验证母版（`assets/hd/`）。
- `vendor/fonts/lxgw-wenkai/`：随发行包附带的霞鹜文楷字体及 `OFL.txt` / `SOURCE.txt` 许可文件。
- `tools/`、`tests/`：构建、校验与 11 套游戏内自动化回归测试套件。
- `docs/`：设计规范、技术研究报告、测试验证报告与各阶段实机截图。

## 从源码重建 Windows 发行版

在装有 Python 3.12 与 .NET Framework 4.x 的 Windows 环境下，确保 `work/phase2/engine/mkxp-z.x86_64.exe` 与 `work/phase2/engine/LICENSE.txt`（对应 [mkxp-z a8f9d9e](https://github.com/mkxp-z/mkxp-z/tree/a8f9d9ee331034b7778d0f6c3a5603de8b87388f)）就位后，在仓库根目录执行：

```powershell
python tools/build.py Rainblood-v1.0 --modern --full
./tools/build_launcher.ps1 -Destination builds/Rainblood-v1.0
```
