# 压力样机（Cocos）

`docs/00` 第 7 节的关口：300 只怪 + 200 发弹道 + 伤害数字，网页包和中低端安卓机都要稳定 60 帧、最低 45。结果记在 `docs/00` 第 7 节「压力样机结果」。

- 工程：Cocos Creator 3.8.8，照底座的最小骨架（一个场景、一个 `Boot.ts`，画布、相机、精灵都由代码生成）。
- 图集：`assets/resources/atlas.png` + `atlas_frames.json`，由 `tools/pack_atlas.py` 从怪物设计图、主角设定图切出来（设计图在 `art/raw/`，不进仓库）：
  `python3 -I tools/pack_atlas.py <monsters_map1_sheet_d.png> <hero_mage_sheet_c.png> assets/resources/`（要 `google-chrome` 和 `node`）。
- 构建（Windows，win-orca）：`powershell -NoProfile -ExecutionPolicy Bypass -File tools\build_web.ps1 -Repo C:\work\hordeburst`，出 `build\web-mobile`（已去掉 Cocos 启动画面）。
- 网址参数：`?n=怪数`、`&b=弹道数`、`&sort=0`（不按 y 排遮挡）、`&shadow=0`、`&num=0`（不出伤害数字）、`&stats=0`（不显示左上角的数字）。
- 左上角每半秒刷新：帧率、平均和 P95 帧间隔、最慢一帧、慢于 45 帧的帧数（最近 240 帧）、脚本耗时、绘制次数、怪 / 弹道 / 数字的数量。同样的数字在 `window.hbStress`。
