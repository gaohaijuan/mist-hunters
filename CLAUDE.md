# 迷雾猎手：兽潮爆发 / Mist Hunters: Horde Burst

> 腾达游戏（Tengda Games）的割草游戏。**游戏名 12-09 起叫「迷雾猎手：兽潮爆发」**，英文 Mist Hunters: Horde Burst（`docs/00` 决定 #59；目录名、包名 `com.tengdagames.hordeburst` 和代码里的 HordeBurst 暂不改）。**先做竖屏手机版上 Google Play**，数据好再做横屏版（Google Play Games 电脑版和 Steam）（用户 2026-12-08，取代 12-07 的「横屏三端共用」，`docs/00` 决定 #45）：全自动施法、走位加冲刺、升级三选一、打首领。**引擎改用 Cocos 底座**（用户 2026-12-07，`docs/00` 决定 #1、第 7 节）：先过压力样机关口（300 只怪 + 200 发弹道，中低端安卓机稳定 60 帧、最低 45），过了正式迁；不过才留在 Godot。仓库里现有的 Godot 4.7.2 + GDScript 代码是迁移前的旧版（tag `godot-0.4.6` 存档），下面的硬性约束和命令里提到 Godot 的条目只适用于它。着色器、特效、批量绘制等引擎相关的设计按 Cocos 做。Android 上 Google Play，之后 iOS 上 App Store，只上海外。
>
> - 开发流程、广告、统计、上架照**底座**：喷喷小龙仓库 `/home/dev/orca/projects/新游戏`（GitHub `gaohaijuan/dragonpuffs`，master）的 `CLAUDE.md`、`docs/05`、`docs/06`、`docs/12`、`docs/14`（用户 2026-12-07）。底座是 Cocos 工程：和引擎无关的规定照做，`client/`、`ui/kit.ts`、主题表这些 Cocos 实现不搬。本文件和本仓库 `docs/` 写了的以本仓库为准。
> - 不再按工作室手册 game-studio-pipeline 走（用户 2026-12-04）；那份手册只在查公司账号、合规细节、Godot 安卓打包写法（05 / 06 分册）时当资料翻。
> - 现状、题材玩法评估、接下来的顺序和决定表：`docs/00-项目梳理与评估.md`。**B 步（玩法定稿）和爽感研究完成：玩法和数值照对标（`docs/01`、`docs/02`），内容原创（`docs/03`），2D 画面和手感规格（`docs/04` + 样机 `prototypes/feel/`）。12-08 插入「找卖点」（`docs/06`，用户：现在的玩法太平庸）：核心玩法定下来之前不扩内容；卖点「兽栏招兵」（打怪攒金币，在兽栏里招兵、两只合一只升星；12-08 取代最早的「圈怪成军」画圈收兵）样机 `prototypes/hook-army/`（竖屏）。12-09 起先把第 1 章做成能玩的游戏（`docs/00` 第 5 节 E0–E4、决定 #52）：压力样机 `prototypes/stress-cocos/` → Cocos 工程 → 规则层 → 局内画面 → 完整一局；第 2、3 章的怪、开屏和加载页往后放。测试全归 Dots，用户偶尔试玩给建议。**

## 文档索引（动手前先读对应文档）

| 文档 | 内容 |
|---|---|
| `docs/00-项目梳理与评估.md` | 现状、题材和玩法评估、底座怎么用、开发顺序、决定表（用户定的 / Claude 定的 / 待定的） |
| `docs/05-开发规范.md` | 代码、测试、CI、GitHub 流程、广告与埋点、完成标准、机器分工 |
| `docs/01-玩法.md` | 玩法规则 v4：照对标的 16 分钟一章框架 + 我们的竖屏操作和冲刺、签名系统、验证版范围、2D 画面 |
| `docs/02-数值.md` | 数值：直接照对标的公式和常量（主角、怪物、刷怪、首领、经验、选卡、遗物、宝箱、天赋经验、装备掉落、难度）；`tools/balance/pace_sim.py` 核对节奏 |
| `docs/04-爽感.md` | 2D 视角和大小、数量档（×2 拆小）、打击反馈链、技能特效、提灯光圈、强化发光、出图要求（第 8.5 节怪物辨识规则和第 1 章 9 只怪，第 8.6 节画风在 Google Play 的受欢迎程度，第 8.7 节主角做 2D 和设定图）、性能预算；配套可玩样机 `prototypes/feel/index.html` |
| `docs/08-界面.md` | 验证版的页面清单（加载、主页、装备、升星、天赋、局内、结算）、每页的内容和布局、画风和材质、效果图记录 |
| `docs/06-卖点.md` | 找卖点：为什么要有、选的标准、看过没选的方向、卖点「兽栏招兵」的规则（第 4 节；第 3 节是被取代的「圈怪成军」）和样机 `prototypes/hook-army/`、自测数字、试玩要回答的问题 |
| `docs/07-变现.md` | 广告和内购怎么长在玩法里：同类怎么做、账算得过来吗、激励位（刷新 / 屏蔽技能和装备、结算洗炼、复活、翻倍、凑对刷新）、两种首领的掉落、局外装备升星、内购商品和出现顺序、待定问题 |
| `docs/03-借鉴与原创.md` | 借鉴边界（能照用 / 要改 / 不能碰、判例）和我们原创的职业技能、天赋、装备、遗物、签名系统 |
| `docs/gameplay_v2.md` | 旧玩法 v2（2026-11-11），只对应存档代码 `godot-0.4.6`；已被 `docs/01` / `docs/02` 取代 |
| `docs/changes_2026-11-30.md` | 用户 11-30 定的三处修改：竖屏单手（12-07 改成横屏，12-08 又定先做竖屏手机版）、首版做减法、画面调亮 |
| `docs/ads_analytics.md` | 现有的广告和统计接入（安卓桥、事件表、年龄规则；年龄题按 `docs/00` 第 4 节要去掉） |
| `docs/windows_heavy_work.md` | Windows 上的重活规矩（低优先级、不弹窗口） |
| `docs/baseline-audit.md` | 2026-11-29 按旧工作室基线做的自查（存档，条目以底座为准） |
| `docs/research/azs/` | 《艾泽拉斯幸存者》调研 |

文档是唯一事实来源：改规则或数值时，先改文档再改代码，放同一个 PR。

## 分工

- **Claude（本会话）**：全部代码、数值、文档；写出图提示词；项目里的判断。
- **模型**：平时用 Opus 5.5；轮到视觉活（概念图和出图提示词、界面质感、动效、特效、打击感）先停下来通知用户切到 Fable 5.2，做完提醒切回（用户 2026-12-07）。
- **Codex**：一条画图命令（**在 252 上跑 `tools/art_gen.sh`**，用户 2026-12-09：不用 Windows 上的 Codex；一份英文提示词文件 + 附自己的图 + 画一张；模型 `gpt-6-luna`、推理档 `low`，脚本里写死；回复用中文；同时最多 2 条。Windows 的 `tools/art_gen.ps1` 留着不用）和跑既定打包脚本的帮手。要判断的事不交给它，不给它发「做一批图」的任务单。
- **Dots 机器人**（用户本机 Codex，GitHub 账号 `yxstart666`）：**全部测试**——试玩、手感、难度、真机、回归、点测，结果写进 GitHub issue（用户 2026-12-07：「以后测试都由 dots 完成」）。
- **用户**：方向、平台账号与资质、要本人动手的操作；偶尔试玩给建议，不等他试玩再往下走。

## 硬性约束

1. **分层**：`scripts/sim/`、`scripts/data/` 是纯规则，不碰节点、不读系统时间、随机数用传入的种子；`scripts/ui/` 只做表现和输入；`scripts/services/` 管广告、统计；原生调用只在 `android_bridge/` 和 `scripts/services/`。规则层要能无头跑完整局。
2. **数值不进代码**：数值放 `scripts/data/` 的表或 `data/*.json`。
3. **文案不进代码**：玩家看得见的字都走 `Lang.t()`；开发期只维护英文 + 简体中文，定版后才译其余语言。美术图里不带字。
4. **变现 = 内购 + 广告**：首版只做激励视频（用户 2026-11-29），经济从现在按带内购设计；广告 SDK 在同意之前不跑，测试包只用 Google 测试广告位。
5. **受众 general**：13 岁以上，不面向儿童，不问年龄；地区差异全交给 UMP，代码不读国家（底座 docs/06 第 4 节）。
6. **无自建服务器**：存档在本机；统计只用 Firebase。
7. **密钥和 Firebase 配置不进仓库**；`art/raw/`、构建产物、`.godot/` 不进仓库。
8. **版本号**只在 `project.godot` 的 `config/version`；末位 0–9，`x.y.9` 之后是 `x.(y+1).0`。每处理一个玩家看得见的问题末位 +1，和那件事同一个 PR；只动文档、流程、工具的 PR 不升。
9. **不在用户的 Windows 桌面弹游戏窗口**（用户 2026-11-30）：能无头就无头；非弹不可先问用户，用完立刻关并核对没有残留进程。252 上不装 Godot。

## 工作方式

**和用户说话**
- 用中文，先说结论。每段工作的最后一条回复：做了什么、结论（带实测数字或看过的图）、下一步、还有哪些没处理。
- 项目里的判断自己拍板、直接做，汇报里讲清理由和数字；拿不准的选最稳的先做，说明备选。定了的事写进 `docs/00` 的决定表。
- **只在这些时候找用户**：① 要他本人动手（手机上点同意、账号登录验证）；② 花钱；③ 送审、公开发布、建 Play 应用和 Firebase 项目这类对外、改不回来的事，动手前说一句；④ 要推翻他交代过的方向（换题材、换玩法）。
- 做不到的直接说，讲清原因和替代办法；没验证过的明写「未在 X 验证」。

**做事的节奏**
1. 顺序照 `docs/00` 第 5 节：上游没定不做下游（玩法 → 概念图 → 样板 → 铺开 → 数值 → 定版 → 多语言 → 上架）。
2. 先文档后代码，同一个 PR；每改完一块跑 `./run.sh check`。
3. 一件能单独验收的事做完就主动开 PR、CI 绿了合并（下一节）。
4. 测试归 Dots：要测什么在 GitHub issue 里写测试请求（目标、版本和提交号、步骤、要看的指标、规则、报告格式）。**issue 自己拉，不等用户转**：开工时、合并 PR 后 5–10 分钟、汇报前跑 `gh issue list`；干别的活时挂后台哨兵（命令在 `docs/05` 第 5 节）。
5. 给用户看的图放 Windows 桌面的文件夹，回复里写文件夹名。
6. **用户桌面只放一个游戏快捷方式**（用户 2026-12-09）：名字「迷雾猎手 v版本号」（版本号取 `config/version`），图标用游戏 Logo（`art/logo/logo_en.png` 转的 `C:\work\hordeburst-play\mist_hunters.ico`）；版本号变了就改名，换了能玩的版本就改目标，不另建第二个。
7. 机器资源：252 和 win-orca 是同一台机器，同一时间只跑一个重活；开的终端、服务、模拟器用完都关。

## GitHub 流程（用户 2026-12-04 定，细则 `docs/05` 第 5 节）

仓库 `gaohaijuan/mist-hunters`（私有），远端 `origin`。**主干 `master` 始终能跑，不直接往主干提交。**

1. `git checkout master && git pull` → `git checkout -b claude/<主题>-<月日>` → 提交（`类型(范围): 说明`，中文）→ `./run.sh check` → `git push -u origin <分支>` → `gh pr create`（正文三块：改了什么 / 怎么验证的 / `Closes #n`）→ CI 绿了 `gh pr merge --squash --delete-branch` → `git checkout master && git pull`。
2. 合并前等 CI 真的跑完（刚推送时 `gh pr checks` 可能显示没有检查就退出）。CI 红了在同一个分支修到绿，不绕过。
3. 问题开 issue：一次复核一个总单，按 P1 / P2 / P3 分级，每条写现象、复现、期望、验收标准。
4. 送审的包打 tag `v主.次.修`，GitHub Release 写构建号和改了什么；商店里的更新说明只写正向内容。

## 常用命令

```bash
./run.sh parse     # 252 上：全部脚本语法检查（gdparse）
./run.sh check     # 语法检查 + Godot 无头测试（CI 用这条；252 上没有 Godot 时只跑语法检查并明说）；还会跑 client/ 规则层的类型检查和单测
cd client && npm run sim -- --seeds=77,1,2 --until=1060 --plan=army   # 规则层：机器人无头打整局
# Windows：Cocos 局内网页包（命令行构建，出 client\build\web-mobile；网址参数 ?auto=1&speed=8 机器人快进整局、?dev=1 帧率和绘制次数）
powershell -NoProfile -ExecutionPolicy Bypass -File client\tools\build_web.ps1 -Repo C:\work\hordeburst
# Windows（要 Godot 4.7.2）
godot --headless --path . --script res://tests/balance.gd -- --runs=12 --until=600   # 平衡模拟
powershell -ExecutionPolicy Bypass -File tools\android\build_android.ps1 -Godot <godot.exe> -Kind qa   # 安卓 QA 包
```

```bash
# 252：画一张图（Codex，gpt-6-luna、low；出 art/raw/<输出名>.png）
tools/art_gen.sh <提示词名> [参考图1,参考图2] [输出名]
```
