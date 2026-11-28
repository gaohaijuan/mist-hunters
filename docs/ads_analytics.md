# 激励广告与 Firebase 统计(2026-11-28)

## 用户拍板
- 只做**激励视频**(玩家自愿看),不做插屏、横幅。
- 广告位 3 个:
  1. **倒下复活**:每局 1 次,满血 + 3 秒无敌 + 震退周围怪物(复活十字、不死鸟先生效,都没了才问广告)。
  2. **结算雾晶 ×2**:本局雾晶再入账一份,只能一次。
  3. **看广告重掷**:免费重掷用完后,每局最多 3 次;广告没加载好时照旧花金币重掷。
- 先做 Android;iOS 以后(要 Mac)。

## 代码
| 文件 | 作用 |
| --- | --- |
| `android_bridge/com/hordeburst/bridge/HordeAds.java` | Google Mobile Ads(play-services-ads)+ UMP 同意,Godot v2 插件 `HordeAds` |
| `android_bridge/com/hordeburst/bridge/HordeFirebase.java` | Firebase Analytics,Godot v2 插件 `HordeFirebase` |
| `scripts/services/ads.gd` | `Ads`:UMP → 启动 SDK → 预加载一条激励广告;`Ads.available()/can_show()/show_rewarded()` |
| `scripts/services/analytics.gd` | `Analytics`:`Analytics.event()`;同意前排队;同意模式 v2 |
| `scripts/sim/sim.gd` | 状态 `down`(等玩家选复活/放弃)、`ad_revive_now()`、`give_up()`、`ad_reroll()`;只在 cfg 打开时有,机器人和平衡测试不受影响 |
| `scripts/ui/hud.gd` | 倒下弹层、重掷钮切换、结算页三按钮 |
| `scripts/ui/menu.gd` | 设置页:使用统计 开/关、隐私选项(UMP 要求时才出现) |
| `tools/android/build_android.ps1` | Windows 打包:装模板、拷桥接、改清单和 Gradle、写 Firebase 配置、导出 |
| `tests/ads_check.gd` | 无头测试(规则 + 广告流程 + 弹层按钮 + 同意规则) |

后端按平台自动选:
- 安卓:真广告和 Firebase。
- 电脑调试版(桌面试玩包):**测试广告画面**,1.5 秒后可领奖励,也可以「不领奖励关闭」;统计写到 `user://analytics_preview.log`。
- 其它情况(机器人 `--autoplay`、无头测试、电脑正式版):没有广告钮,不记统计。
- 命令行 `--ads=none|preview` 可以强制指定后端。

## 同意与隐私(全球上架)
- 启动时先由 UMP 判断:欧洲经济区、英国、瑞士和美国受监管的州会弹 Google 的同意表单,其它地区不弹。
- 清单默认关掉 Firebase 收集,并把 4 种同意都设为拒绝。UMP 答复后:
  - 不在 GDPR 范围:全部授予。
  - 在 GDPR 范围:按 TCF 用途授予。用途 1 → 统计存储和广告存储;用途 1+7 → 广告用户数据;用途 3+4 → 个性化广告。
  - 需要同意但还没同意、或离线答不上来:全部拒绝(Firebase 只发不带标识的匿名信号)。
- 设置里「使用统计」关掉后立即停止收集。UMP 要求时,设置里出现「隐私选项」,可重新选择。
- 不面向儿童(目标年龄 13+,不进 Families 计划)。如果以后要进 Families,得像糖果屋一样加年龄门槛和儿童广告设置。
- 上架前还要准备:隐私政策网址;在 Play「数据安全」里申报广告 ID、应用互动、崩溃/诊断数据。

## 统计事件
`screen_view`、`run_start`、`level_up`、`run_end`(结果 won/lost/quit、时长、等级、击杀、雾晶、无尽)、`ad_offer`/`ad_show`/`ad_reward`/`ad_fail`(按广告位)、`ad_impression`(广告收入,Firebase 里能直接看每用户收入)。

## 需要用户提供(放在仓库外的密钥文件夹,打包脚本参数 `-Secrets`)
1. **Firebase 项目**:添加 Android 应用 `com.hordeburst.game` → 下载 `google-services.json`。QA 包有它才有统计,没有也能打包。
2. **AdMob**:建应用(Android)和一个「激励」广告单元 → `admob.json` `{"app_id": "...~...", "rewarded": ".../..."}`。只有正式包需要;QA 包一律用 Google 测试 ID,不会产生无效点击。
3. **正式签名**:`keystore.json` `{"path", "user", "password"}`。只有正式包需要。
4. 包名 `com.hordeburst.game` 定了就不能改;要换请在建 Firebase/AdMob 应用之前说。

## 打包
```
powershell -ExecutionPolicy Bypass -File tools\android\build_android.ps1 -Godot <Godot_v4.7.2-stable_win64_console.exe> -Kind qa [-Secrets <文件夹>] [-QaRegion eea -QaTestDevice <哈希>]
```
- QA 包:APK,带 `qa` 特性;测试广告,用编辑器调试密钥签名。`-QaRegion eea` 可以模拟欧洲,用来看同意表单。
- 正式包:`-Kind store -VersionCode N`,输出 AAB。
- 依赖版本:play-services-ads 25.5.0、UMP 4.0.0、firebase-bom 34.0.0。正式上架前把 BoM 升到最新。
