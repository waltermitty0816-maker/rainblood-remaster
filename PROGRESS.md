# PROGRESS.md — 《雨血：死镇 Remastered》开发进度日志

## 2026-12-18 · Sprint 1 启动
- **状态核查**：
  - 仓库分支 `phase-3/v0.3`，最新提交 `941524a`（`v0.3.0-alpha1`）。
  - 审阅全部 `docs/technical/`（01–06 章）、`v0.2.1-渲染异常排查与修复报告.md`、`docs/design/v0.3-UI设计规范.md` 及 `docs/design/screenshots/alpha1/` 实机截图。
  - **关键事实确认**：
    1. 本机 Python 3.12.10 已安装 `Pillow 12.2.0`、`numpy 2.4.6`、`scipy`。
    2. 本机 `C:\Windows\Fonts` 拥有 `simkai.ttf` (`KaiTi`)、`simhei.ttf` (`SimHei`)、`STXINGKA.TTF` (`STXingkai`)、`STSONG.TTF` (`STSong`)、`STFANGSO.TTF` (`STFangsong`)、`simfang.ttf` (`FangSong`)。
    3. 核查 `work/scripts/012.rb` 与 `docs/technical/03-战斗与数值.md` 证实：普通攻击**不会积蓄杀气**，`src/ui/battle.rb` 第 9 行 `"剑刃直击，积蓄杀气"` 属于机制误写，必须在 v0.3.1 纠正。
    4. 审查 `alpha1` 实机截图确认：标题右侧存在统一半透矩形与“续行卡片”、对白气泡/选项框仍是规则矩形加左侧竖红条、战斗下方两块等高黑框卡片与右上软件按钮条具有明显程序化模板感，需在 v0.3.1 彻底重构。
- **当前动作**：正在执行步骤 0（治理文档、目录结构、`tools/build.py` 与 `tools/modern.py` 升级），随后并发启动 A1/B/C/D 四条工作线。
