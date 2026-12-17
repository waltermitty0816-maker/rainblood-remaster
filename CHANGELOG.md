# CHANGELOG.md — 《雨血：死镇 Remastered》更新日志

## [Unreleased] — v0.3.1（开发中）
- 建立 10 份项目治理与持续追踪文件及 `assets/`、`work/` 规范目录体系。
- 升级 `tools/build.py`（支持同步 `assets/ui/` 至 `Graphics/UI/` 及 `assets/hd/` 可选同步）与 `tools/modern.py`（打包 `STXINGKA.TTF`、`STSONG.TTF`、`STFANGSO.TTF` 字体族）。

## [v0.3.0-alpha1] — 已归档基线 (`941524a`)
- 建立 `src/ui/` 框架（`theme.rb`, `typography.rb`, `animation.rb`, `components.rb`）。
- 完成标题、对白、战斗主界面首轮重制与 6 项回归测试验证（`builds/Rainblood-v0.3-alpha1`）。

## [v0.2.1] — 稳定基线 (`925b1fd`)
- 彻底定位并修复 `mkxp-z` 全局 `enableHires` 引起的 1/4 裁切黑屏与闪烁，回归 `640×480` + Lanczos3 + VSync，修复 `Save/shot.png` 黑屏与脚本资源泄漏。

## [v0.2] — (`62fc18a`)
- 改善对白高亮、自动战斗、战斗倍速、敌人血条、过场跳过与快存/自动存档。

## [v0.1] — (`2541155`)
- 归档中文启动器与最初现代兼容试玩版。
