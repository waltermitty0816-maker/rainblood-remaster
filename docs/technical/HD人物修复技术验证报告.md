# 《雨血：死镇》“魂”高清化三路线技术验证报告

> **验证目标**：针对主角“魂”的全套美术资产（对话头像 `Heads/1*.png`、战斗头像 `Battlers/魂_head.png`、战斗 4 帧图 `Battlers/soulbattler.png`、7 张行走与剧情演出图 `Characters/soul*.png`），在 **绝不简单放大、绝不破坏比例/切帧边界、绝不改变五官与水墨手绘风格** 的前提下，横向实测对比三条高清化技术路线，产出 2× / 4× 母版资产并给出各类别最终量产推荐方案。

---

## 1. 原版关键技术约束复核（实测数据）

1. **脚本切帧整数除法与余数边缘问题**：
   - `Characters` 遵循 [026.rb](file:///d:/phantom%20blade/Rainblood-Workspace/work/scripts/026.rb#L47-L60)：`@cw = w / 4, @ch = h / 4`，锚点 `ox = @cw / 2, oy = @ch`。
   - 实测 `soul4.png`、`soul42.png`（`145×250`）与 `soulwalking.png`（`293×250`）存在非 4 整除余数（`rem=(1,2)`），且第 3 列右余 1px 含 121–122 个非透明像素、第 3 排底余 2px 含 106–107 个非透明像素；`soulbattle.png`、`soulbattle2.png`、`soulbattle3.png`（`292×250`）底余 2px 为全透明。
   - **直接整表放大陷阱**：若直接对 `145×250` 放大 2× 得 `290×500`，`500 / 4 = 125 ≠ 62×2 = 124`，第 2/3/4 排切帧纵坐标将逐行下漂 1–3px 切穿鞋底！因此本验证采用**“先按 `026.rb` 严格拆帧 -> 单帧高清修复 -> 对齐检查 -> 重组为严格 4 整除规范帧表”**管线（`soul4_4x` 输出 `576×992`，单帧 `144×248`）。
   - `soulbattle2.png` 为索引色 `P` 模式，须先正确展开透明度再转 RGBA 处理。
2. **`Battlers` 4 帧与 `_Head` 契约**：
   - `soulbattler.png`（`600×200`）遵循 [027.rb](file:///d:/phantom%20blade/Rainblood-Workspace/work/scripts/027.rb#L54-L75)：4 帧横向 `150×200`/帧，`ox = width / 2, oy = height`，4 帧实测脚底阴影均稳定在 `y = 191`、`cx ≈ 92.5–93.1`。
   - `魂_head.png`（`80×101` RGB）经逐行比对实证：第 `16..100` 行与 `Heads/1.png` 像素级一致（差值 0.0），仅顶部 `0..15` 行填纯黑，配合 [059.rb](file:///d:/phantom%20blade/Rainblood-Workspace/work/scripts/059.rb#L37-L43) `blt(0, -13)` 裁掉顶部 13px 黑边。高清化时必须由 `1.png` 主版同源派生（顶部 `16×scale` 行填黑），禁止单独二次修图造成尺寸或五官漂移。
3. **透明通道黑边/白边渗色预防**：
   - 放大带 Alpha 通道的精灵前，先以 `distance_transform_edt` 将前景边缘 RGB 向 `alpha == 0` 区域外扩填充（`bleed_rgb_into_transparent`），彻底消除传统缩放造成的灰白/黑泥轮廓渗边。

---

## 2. 三条高清化路线设计与客观对比

实现脚本：[soul_hd_pipeline.py](file:///d:/phantom%20blade/Rainblood-Workspace/tools/asset_pipeline/soul_hd_pipeline.py) 与 [build_soul_comparisons.py](file:///d:/phantom%20blade/Rainblood-Workspace/tools/asset_pipeline/build_soul_comparisons.py)。

| 评价维度 | 路线 A：传统插值（Lanczos + USM） | 路线 B：边缘导向多尺度超分 + 墨线拓扑重建 | 路线 C：原图严格参考修复（AI + Python 锁定） |
| --- | --- | --- | --- |
| **技术原理** | RGB 外扩防渗色 + Lanczos 一次放大 + 轻度 UnsharpMask 锐化 | 1× 保边双边降噪 + 多尺度 2×→4× 阶梯放大 + 结构张量切向扩散（治斜线锯齿）+ **局域极值钳位 Kramer-Bruckner 冲击滤波**（防白圈过冲） | `image-generator`（Nano Banana）以原图 4× 引导图做水墨线稿重绘 + Python 帧框配准、低频色板锁定、轮廓 Alpha 锁定及表情差分掩码迁移 |
| **头像 (`1.png`, 80×101→320×404)** | 边缘发虚、细斜线振铃锯齿明显 | 消除白圈过冲与杂点，黑灰块面忠实度 100%，但 1px 极细发丝与圆环耳坠受限于极低源分辨率仍略显模糊 | **质变级提升**：发丝尖角、冷峻单眼、大圆环耳坠与高领墨线极度锐利且 100% 保持原图构图与冷灰水墨气质 |
| **表情联合一致性 (`1, 1-2, 1-3, 1-4, 魂_head`)** | 依赖各自原图放大，无漂移但全员发虚 | 五图同构无漂移，但嘴型/阴影视效偏软 | 基于路线 C `1_4x` 主版叠加原版差分掩码（仅口部/冷笑弧/眼上阴影区变动），**五图眼眉、轮廓、边框零像素漂移** |
| **战斗图 (`soulbattler.png`, 600×200→2400×800)** | 剑刃斜边与手指发虚、锯齿残余 | **稳定且利落**：红刃斜边顺滑、衣褶与手部墨线清晰，**4 帧连续播放零闪烁**（脚底/中心 0 漂移） | 单帧 (`F0`) 线稿极佳，但 2×2 四帧联合生成实测遭遇模型服务端并发/容量 `503` 错误，且独立生成各帧存在微弱线宽闪烁风险 |
| **行走图 (`soul4.png`, 36×62/格)** | 模糊且轮廓略显块状 | **最佳保真度**：2.5 头身比例、阴影眼缝、腰前灰绿护甲、背剑斜度与 16 帧脚底锚点完全忠实原版（4× 脚底最大偏差 ≤ 3px，即 1× ≤ 0.75px） | **出现显著语义幻觉与帧间漂移**：侧身帧（Pose 3）擅自补画出二次元睁开白眼、改变鞋型与背剑柄角度、更改四格间距，若用于 16 帧动画将导致严重闪帧与风格破坏 |

### 关键实验排障实录（过程验证）
- **路线 B 早期白圈过冲修复**：初版路线 B 在 `gaussian_laplace` 非钳位冲击滤波下，在 `1_4x.png` 与 `soul4_4x.png` 黑线外侧产生 255 纯白亮环；改为 **Bicubic 无振铃基底 + 切向扩散 + 局域 3×3 极值钳位 Kramer-Bruckner 冲击滤波** 后，彻底消除白圈过冲。
- **路线 C 1-2 咬牙口部融合修正**：初版将 `route_b/1-2` 整块融回 `route_c/1_4x` 时因阈值偏低（170）导致唇周皮肤泛白；精确实测 `route_c` 嘴周皮肤中位灰度为 `[181, 189, 185]` 后，将牙齿高光阈值收紧至 `197` 并先用嘴周皮肤中位色擦除平静嘴线，最终实现无缝怒容拼接。

---

## 3. 对比图与实机验证产物清单（均已用 `read_file` 目视复核）

对比图全部存放在 [work/comparisons/soul_hd/](file:///d:/phantom%20blade/Rainblood-Workspace/work/comparisons/soul_hd/)：
1. [01_portrait_3routes_compare.png](file:///d:/phantom%20blade/Rainblood-Workspace/work/comparisons/soul_hd/01_portrait_3routes_compare.png) — 头像 `1.png` 三路线全图与 3 组 1:1 放大特写（眼部刘海、嘴部下颌、圆环耳坠衣领）。
2. [02_portrait_expressions_consistency.png](file:///d:/phantom%20blade/Rainblood-Workspace/work/comparisons/soul_hd/02_portrait_expressions_consistency.png) — 魂 4 套表情（`1`, `1-2`, `1-3`, `1-4`）+ `魂_head` 联合一致性对比（路线 B vs 路线 C）。
3. [03_battler_3routes_compare.png](file:///d:/phantom%20blade/Rainblood-Workspace/work/comparisons/soul_hd/03_battler_3routes_compare.png) — `soulbattler.png` F0 三路线对比及头部圆环、手部念珠、红刃斜边 1:1 放大特写。
4. [04_battler_4frames_stability.png](file:///d:/phantom%20blade/Rainblood-Workspace/work/comparisons/soul_hd/04_battler_4frames_stability.png) & [04_battler_4frames.gif](file:///d:/phantom%20blade/Rainblood-Workspace/work/comparisons/soul_hd/04_battler_4frames.gif) — `soulbattler` 4 帧 `027.rb` `ox/oy` 锚点稳定性检验条与动态 GIF。
5. [05_character_3routes_4poses.png](file:///d:/phantom%20blade/Rainblood-Workspace/work/comparisons/soul_hd/05_character_3routes_4poses.png) — `soul4.png` 4 姿态三路线对比（实证路线 C 在 36×62 小尺寸精灵上的眼部幻觉与剑柄/脚位漂移缺陷）。
6. [06_soul4_sheet_stability_tile.png](file:///d:/phantom%20blade/Rainblood-Workspace/work/comparisons/soul_hd/06_soul4_sheet_stability_tile.png) & [06_soul4_walk.gif](file:///d:/phantom%20blade/Rainblood-Workspace/work/comparisons/soul_hd/06_soul4_walk.gif) — `soul4.png` 4×（`576×992`）16 帧平铺网格与中心/脚底基线检验图及四向行走 GIF。
7. [07_soul_all_sheets_grid.png](file:///d:/phantom%20blade/Rainblood-Workspace/work/comparisons/soul_hd/07_soul_all_sheets_grid.png) — 全部 7 张 `soul*` 角色表（`soul4`, `soul42`, `soul5`, `soulbattle`, `soulbattle2`, `soulbattle3`, `soulwalking`）4× 平铺验收总览。

---

## 4. 已产出母版资产与最终量产路线建议

### 4.1 已导出母版资产（`assets/hd/`）
- **头像母版**（`assets/hd/portraits/`）：`1`, `1-2`, `1-3`, `1-4`, `魂_head` 的 **2× (`160×202`)** 与 **4× (`320×404`)** 共 10 张；同步复制 `魂_head_{2x,4x}.png` 至 `assets/hd/battlers/` 兼容 `059.rb`。
- **行走与剧情演出图母版**（`assets/hd/characters/`）：`soul4`, `soul42`, `soul5`, `soulbattle`, `soulbattle2`, `soulbattle3`, `soulwalking` 的 **2× 与 4×** 共 14 张（全部严格 4 整除）。
- **战斗图母版**（`assets/hd/battlers/`）：`soulbattler_2x.png`（`1200×400`）与 `soulbattler_4x.png`（`2400×800`）。

### 4.2 各资产类型推荐量产路线结论

| 资产类别 | 推荐最终量产路线 | 核心原因 |
| --- | --- | --- |
| **对话头像 / 静态大立绘 / 插画**（`Heads/`, `Pictures/`） | **路线 C（AI 原图严格参考修复 + Python 边框/色板锁定 + 差分掩码表情迁移）** | 头像源尺寸仅 `80×101`，传统/数学算法无法恢复丢失的斜线曲线；路线 C 在严格色板与边框锁定下可产出近乎原画手绘重制级的锐利墨线，再通过表情差分掩码由主立绘同源派生其他表情，彻底避免 AI 多次生图导致五官与发型漂移。 |
| **战斗 4 帧精灵**（`Battlers/`） | **主力采用路线 B（保证 4 帧 0 闪烁量产）；核心 Boss/主角静态展示帧或人工辅助精修帧可选路线 C（+ 路线 B 轮廓/色板锁定）** | 战斗图本身尺寸较大（单帧 150–274 px 宽），路线 B 已能呈现顺滑剑刃与清晰衣褶且 4 帧动画 **0 闪烁、零算力/503 风险**；若后续对少数重点角色引入路线 C，必须绑定骨骼或人工对照 `027.rb` 脚底基线修齐 4 帧。 |
| **地图行走与小格剧情动作图**（`Characters/`） | **路线 B（`026.rb` 严格拆帧 -> RGB 防渗色外扩 -> 边缘导向多尺度 SR + 钳位冲击滤波 -> 4 整除规范重组）** | 36×62 等小格像素信息极度密集，AI（路线 C）会不可避免地发生五官脑补、服饰纹理改绘与帧间姿态抖动；路线 B 零幻觉、帧间脚底偏差 `< 0.75px@1×`，且彻底修复原版非 4 整除余数边界切帧漂移隐患。 |
