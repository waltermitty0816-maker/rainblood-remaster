# PROJECT.md — 《雨血：死镇 Remastered》项目总览

## 1. 项目定位
将国产经典黑暗武侠 RPG《雨血：死镇》（RPG Maker XP / RGSS1）现代化复刻，在严格保留原作孤寂阴雨、水墨手绘气质与全部原版剧情/战斗/存档语义的前提下，完成：
- **v0.3**：AAA 级东方黑暗武侠视觉设计语言重建（“雨夜、古卷、残剑、血痕”）与全套游戏 UI 重制。
- **v0.4**：无剧透探索与剧情辅助系统（可探索地图、江湖手记、人物志、人物关系图、线索系统、探索提示、版本化扩展存档）。
- **v0.5**：全量人物头像、行走图、战斗人物、剧情插画、三联远景、战斗背景与图标高清化及安全运行时适配。
- **v0.6-preview**：克制的水墨动态雨景、雾气、局部光影与环境音频过渡样板。

## 2. 当前基线与运行环境
- **原版只读基准**：`Game/`（843 个文件，校验清单 `baseline-sha256.csv`）。
- **运行引擎**：`mkxp-z`（固定版本 `a8f9d9ee331034b7778d0f6c3a5603de8b87388f`，Ruby 3.1.3，RGSS1，ANGLE D3D11）。
- **当前稳定基线**：`v0.3.0-alpha1`（分支 `phase-3/v0.3`，逻辑画布 `640×480`，`enableHires=False`，`smoothScaling=3` Lanczos3，`fontHinting=0`，`vsync=True`）。
- **既有构建归档**：`builds/Rainblood-v0.1`、`Rainblood-v0.2`、`Rainblood-v0.2.1`、`Rainblood-v0.3-alpha1`。

## 3. 核心目录结构
- `Game/`：原版只读基准，严禁改动。
- `src/`：Ruby 游戏增强脚本、`src/ui/` UI 模块、C# 启动器 `Launcher.cs` 与默认配置 `Rainblood.ini`。
- `assets/`：
  - `original-index/`：全量原始资源与数据提取索引。
  - `ui/`：原创透明水墨材质、笔触、残卷边框、符号资产（构建时打包至 `Graphics/UI/`）。
  - `hd/`：高清美术母版（按 `portraits/`、`characters/`、`battlers/`、`panoramas/`、`battlebacks/`、`pictures/`、`icons/` 分类）。
  - `previews/`：三套构图提案及视觉预览图。
- `tools/`：构建脚本（`build.py`、`modern.py`）、测试驱动（`run_test.py`）、`asset_pipeline/` 与 `validation/`。
- `tests/`：游戏内自动化测试套件（`smoke`, `dialogue`, `slots`, `legacy`, `review`, `combat` 及扩展测试）。
- `docs/`：设计文档（`design/`）、技术档案（`technical/`）、决策（`decisions/`）、进度（`progress/`）、测试（`testing/`）。
- `work/`：脚本导出（`scripts/`）、技术实验（`experiments/`）、对比样张（`comparisons/`）。
- `builds/`：各版本独立可运行发行副本。
