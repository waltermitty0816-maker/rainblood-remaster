# 雨血：死镇 · v0.1 试玩版

[下载 Windows x64 试玩版](https://github.com/waltermitty0816-maker/Rainblood-Workspace/releases/tag/v0.1) · [操作指南](docs/试玩指南.md) · [原版技术档案](技术档案.md)

解压后运行 **Rainblood.exe**。启动器可以设置等比显示、键位、音量、字体和战斗演出速度。新游戏从“拔剑”进入，F1 回看对白，F5 快存，双按 F8 或 F9 读取自动档或快存。安装包的 Save 目录为空，首次运行时启动器会从本机 Windows 获取楷体或黑体。

## 归档内容

- [v0.1](https://github.com/waltermitty0816-maker/Rainblood-Workspace/releases/tag/v0.1) 保存本次试玩版、源码及测试。初版技术档案和原游戏基准保留在 `phase-1-baseline` 标签。
- `src/` 包含中文启动器、默认设置和游戏增强脚本。`tools/` 包含构建与校验工具，`tests/` 保存游戏内测试驱动。
- `Game/` 为 843 个文件的原版基准，含第一阶段已归档的两份旧存档。`baseline-sha256.csv` 记录其校验值。试玩包不包含个人存档或系统字体。
- `docs/` 包含试玩指南、六章技术分析和数据索引。[第一阶段交接记录](HANDOFF.md) 反映改造前的状态。

本版已在 Windows 验证开场至教学战胜利回图、3 倍速配置的抽帧回归、115 项存档检查、两份旧档载入及地图渲染、基础改键与对白回看布局。尚未完整通关。

## 从归档恢复 Windows 构建

运行游戏只需下载发行包。若要重建，解压发行包，将包内的 `Game.exe` 和 `mkxp-z-LICENSE.txt` 分别复制为 `work/phase2/engine/mkxp-z.x86_64.exe` 和 `work/phase2/engine/LICENSE.txt`。在装有楷体、黑体、Python 3.12 和 .NET Framework 的 Windows 电脑上，从仓库根目录运行以下 PowerShell 命令。

```powershell
python tools/build.py local-preview --modern --full
./tools/build_launcher.ps1 -Destination builds/local-preview
```

重建副本的启动器为 `builds/local-preview/Rainblood.exe`。运行时对应 [mkxp-z 源码版本 a8f9d9e](https://github.com/mkxp-z/mkxp-z/tree/a8f9d9ee331034b7778d0f6c3a5603de8b87388f)，许可文件随发行包提供。
