# 激励广告、年龄分流与 Firebase 统计

> 依据:用户拍板(2026-11-28)、工作室首发统计标准(2026-11-29,统一 Firebase Analytics / GA4)、工作室统一基线 12(2026-11-29,自查见 docs/baseline-audit.md)、流程手册 07(广告)/ 08(统计)/ 11 第 4 节(最少弹窗)。版本 0.4.1 起,0.4.5 按基线修订。

## 1. 用户拍板
- 只做**激励视频**(玩家自愿看),不做插屏、横幅。
- 广告位 3 个:
  1. **倒下复活**:每局 1 次,满血 + 3 秒无敌 + 震退周围怪物(复活十字、不死鸟先生效,都没了才问广告)。
  2. **结算雾晶 ×2**:本局雾晶再入账一份,只能一次。
  3. **看广告重掷**:免费重掷用完后,每局最多 3 次;广告没加载好时照旧花金币重掷。
- 先做 Android;iOS 以后(要 Mac)。

## 2. 年龄与地区(沿用工作室已批准的默认规则,与 Candy House、Block Spree 一致)
- **中性年龄题**只问一次,时机是第一次可能出广告之前:打完第一局回到主菜单时(老存档进主菜单同理);第一局本身没有广告和统计,也不在点广告按钮那一刻问。选项:12 岁及以下 / 13–15 / 16–17 / 18 岁及以上 / 暂不回答。五个按钮样式相同,不预选,不说回答会改变什么,答案只存本机;安卓返回键算"暂不回答"。只有能出广告的版本才问。
- 判定(`scripts/services/eligibility.gd`,规则表 `data/teen_rules.json` 复制自 Candy House):

| 玩家 | 广告 | 统计 |
|---|---|---|
| 未答 / 12 岁及以下 / 暂不回答 | 无(不问 UMP、SDK 不启动、没有广告按钮,倒下直接结算) | 关,事件直接丢弃、不排队 |
| 13–17,规则开放的地区(首发只开英国) | CHILD 待遇 + G 级上限 | 自动开;只授予统计存储,3 种广告信号一律拒绝 |
| 13–17,其它地区或地区未知 | 无 | 关 |
| 18+ | 成人(T 级上限) | 自动开;欧洲随 UMP,其它地区默认允许 |

- 地区:SIM 卡国家和当前网络国家一致才算已知;多卡、缺失、冲突、漫游都算未知。不用语言、时区、结算国家。回到游戏时重新判定;失去资格就丢掉已加载的广告。

## 3. 同意与撤回
- 清单默认:不在启动时运行广告 SDK(去掉 MobileAdsInitProvider)、去掉 3 个 ADSERVICES 权限;Firebase 收集关、Crashlytics 收集关、统计不取广告 ID、4 种同意默认拒绝。
- 有资格的玩家才问 UMP:欧洲经济区、英国、瑞士和美国受监管的州会弹 Google 的同意表单。
- **广告**:`canRequestAds` 为真,且 GDPR 适用时 TCF 第 1 项已同意,才设请求配置 → 启动 SDK → 加载。请求配置启动前和每次加载前都读回核对,对不上就不加载。
- **统计**(`Eligibility.statistics`)以下情况都不收集,也不发任何事件:
  - UMP 没答复(离线、没有已存状态);
  - 需要同意但没同意;
  - GDPR 适用但第 1 项没同意或已撤回;
  - 设置里「数据统计」关掉(撤回)。

  可以收集时先设同意、再开收集;不能收集时先关收集、再撤同意。成人在 GDPR 下的广告信号:第 1 项 → 广告存储;第 1+7 项 → 广告用户数据;第 3+4 项 → 个性化广告。
- 统计**不弹窗**(公司表,基线 33);设置页「数据统计 开/关」默认开,随时撤回;UMP 要求时出现「隐私选项」;另有「隐私政策 / 用户协议 / 联系我们」(基线 25,网址在 `data/game.json`,法律页面 P5 上线)。海外版没有首启隐私同意弹窗、没有同意后提示。
- 等 UMP 答复期间事件先排队(最多 100 条、20 秒),答复允许才补发,否则丢弃。

## 4. 统计事件(基线 34–35)
参数里要做 GA 维度的一律发字符串(真假发 "1"/"0");上架前在 GA「自定义定义」登记 level_name、success、result、mode、placement、available、format、code。

| 事件 | 参数 | 时机 |
|---|---|---|
| `app_ready` | seconds | 第一次显示菜单 |
| `screen_view` | screen_name、screen_class | 菜单各页、进入战斗(同页重画不记) |
| `level_start` | level_name(如 `M1_D0`:地图 1、难度 0,与语言无关)、mode | 开一局 |
| `level_up` | level、character | 局内升级 |
| `level_end` | level_name、success("1"/"0")、result(won/died/quit)、seconds、level、kills、crystals、mode(run/endless) | 结算 |
| `earn_virtual_currency` | virtual_currency_name=crystals、value、source(run/ad_double) | 雾晶到账 |
| `ad_offer` | placement、available("1"/"0") | 激励入口该出现时(没加载好也记,看少给了多少次;每个机会一次) |
| `rewarded_ad_complete` | placement | 看完到奖励 |
| `rewarded_ad_skipped` | placement | 中途关掉 |
| `reward_granted` | placement | 奖励**实际到账**(复活生效、雾晶入账、重掷完成);计入每日上限 |
| `ad_load_fail` | format(rewarded/show/consent)、code | 同一种同一错误码一次启动只记一次 |

- 没有教学流程,所以不记 `tutorial_begin` / `tutorial_complete`;以后加教学时补上。
- `ad_impression`(带收入)由 SDK 在 AdMob 关联 Firebase 后自动记录,代码里不手动记。
- 不设用户 ID,不传年龄段,不传自由文本。
- 发行包只向 Firebase 上报;电脑调试版写 `user://analytics_preview.log`,机器人和无头测试不记。

## 4b. 频控与重试(基线 9、32)
- `data/ad_placements.json`:复活每局 1、每天 20;雾晶 ×2 每局 1、每天 20;广告重掷每局 3、每天 60。每天计数存 `user://ad_caps.json`(本机日期),到上限的入口隐藏(倒下直接结算)。
- 激励广告加载失败、UMP 请求失败(且没有已存答复)都按 15 秒起加倍、最长 5 分钟重试,成功重置。

## 5. 包名与 Firebase 项目
- 正式包 `com.tengdagames.hordeburst`,QA 包 `com.tengdagames.hordeburst.qa`(工作室约定)。
- **兽潮爆发用自己的 Firebase 项目**(目前还没建;没有旧后台需要保留)。两个包名都登记在同一个项目里,QA 数据和正式数据分开(按应用数据流区分)。`google-services.json` 不进仓库。
- Firebase 后台设置(按 08 分册):数据保留 2 个月、Google 信号关、数据共享全关;AdMob 先开「展示层级广告收入」再关联 Firebase。

## 6. 代码
| 文件 | 作用 |
|---|---|
| `android_bridge/com/hordeburst/bridge/HordeAds.java` | 地区信号、UMP(含未达同意年龄标记)、请求配置及读回、激励广告、丢弃缓存;Godot v2 插件 `HordeAds` |
| `android_bridge/com/hordeburst/bridge/HordeFirebase.java` | Firebase Analytics:同意、收集开关、事件;插件 `HordeFirebase` |
| `scripts/services/eligibility.gd` | 年龄、地区、同意 → 广告与统计的判定(纯函数,测试全覆盖) |
| `scripts/services/ads.gd` / `analytics.gd` | 服务层;QA 日志行 `AGE eligibility …`、`UMP …`、`ADS …`(不含任何 ID) |
| `scripts/sim/sim.gd` | `down` 状态、`ad_revive_now()`、`give_up()`、`ad_reroll()`(只在 cfg 打开时有) |
| `scripts/ui/hud.gd` / `menu.gd` | 倒下弹层、重掷钮、结算三按钮;年龄题、设置页 |
| `tools/android/build_android.ps1` | Windows 打包 |
| `tests/ads_check.gd` | 无头测试:年龄/地区矩阵、同意与撤回、事件名、调用顺序、广告流程、弹层 |

- 电脑调试版:测试广告画面(1.5 秒后可领,也能「不领奖励关闭」),年龄规则照样生效;`--region=gb` 可模拟英国,测青少年规则。

## 7. 打包
```
powershell -ExecutionPolicy Bypass -File tools\android\build_android.ps1 -Godot <Godot_v4.7.2-stable_win64_console.exe> -Kind qa [-Secrets <文件夹>] [-QaRegion eea -QaTestDevice <哈希>]
```
- QA 包:APK,包名带 `.qa`,带 `qa` 特性;用 Google 测试广告 ID,用编辑器调试密钥签名。
- 正式包:`-Kind store`,输出 AAB,versionCode 由版本号算出(0.4.1 → 401)。
- 依赖:play-services-ads 25.5.0、UMP 4.0.0、firebase-bom 35.2.0。这套组合清单合并没有 AD_SERVICES_CONFIG 冲突,不需要 07 分册 2b 节的覆盖写法(加了反而报"资源找不到",0.4.3 QA 实测)。
- 0.4.3 QA 包已验收:包名 com.tengdagames.hordeburst.qa、403;合并清单没有 MobileAdsInitProvider 和 ADSERVICES 权限、Firebase 收集默认关;模拟器冷启动日志 `ADS launch init_provider_present=false`、未答年龄 `mode=none`;两个插件都注册了。

## 8. 剩余项(按项目排期,进入测试阶段 P5 时做)
1. 新建兽潮爆发 Firebase 项目,登记两个包名,下载 `google-services.json` 放到 `C:\work\secrets\hordeburst\`(第一次动后台前要用户授权)。
2. AdMob 建应用和激励广告单元,开展示层级收入,关联 Firebase。
3. 真机/模拟器 DebugView 验收:未答 → 无事件;12 岁及以下 → 无事件;18+ 同意后 → DebugView 收到 `level_start` / `level_end`;撤回后 → 无事件;英国青少年 → 有事件、广告信号拒绝。
4. Crashlytics(08 分册建议,需改 Gradle 插件)。
5. 隐私政策(中英,法律页面站)和 Play「数据安全」:大致位置、应用互动、设备或其他 ID(应用实例 ID、Firebase 安装 ID)、AdMob 那几行。与实际行为逐项核对。
