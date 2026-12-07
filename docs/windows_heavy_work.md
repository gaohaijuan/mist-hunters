# win-orca 重活排队(打包锁),2026-11-30 起

> 2026-12-07 注:底座(喷喷小龙 docs/10 第 4 节)写的是「2026-11-30 起不再排队拿锁,只把打包进程降到 BelowNormal」,和下面的拿锁规定不一致。下次打包前先核对 `E:\work\_tools\buildlock.ps1` 还在不在:不在就去掉脚本里的拿锁,只保留低优先级和 Gradle 并发上限(docs/00 待定问题 3)。第 5 条里的「先报狗腿子」改成先问用户(大总管 12-03 起不再处理事务)。

起因:两个项目同时打包,把主人电脑 CPU 跑到 95%。

1. **重活**:打包(Godot 导出、Gradle、签名)、开 Godot 编辑器、开安卓模拟器跑测试。同一时间只许一个项目做。
2. **拿锁 / 放锁**(做完成功或失败都要放;锁超过 2 小时会被自动清掉,一次重活别超过 2 小时):
   ```
   powershell -NoProfile -ExecutionPolicy Bypass -File E:\work\_tools\buildlock.ps1 acquire hordeburst
   powershell -NoProfile -ExecutionPolicy Bypass -File E:\work\_tools\buildlock.ps1 release hordeburst
   powershell -NoProfile -ExecutionPolicy Bypass -File E:\work\_tools\buildlock.ps1 status
   ```
   有人在用时 acquire 每 30 秒等一次,拿到才继续。
3. **低优先级**:打包进程 BelowNormal;Gradle 加 `--max-workers=4`(`org.gradle.workers.max=4`)。
4. 只读查看、改代码、在 252 上跑的轻活不用排队(无头测试 `tests/*.gd` 也算轻活,但别一次开很多个)。
5. 在主人桌面上开游戏窗口(跑游戏、抓图)之前,先报狗腿子同意;能用无头/模拟器/离屏就不弹窗;用完立刻关。

## 已落实
`tools/android/build_android.ps1`:开头自动 acquire,成功、`Stop-Build` 或任何未捕获错误都会 release(`trap`);脚本进程设为 BelowNormal(Godot 和 Gradle 继承);往 Android 模板写 `gradle.properties` 的 `org.gradle.workers.max=4`。锁工具不存在时直接停止(不会无锁开跑);`-NoLock` 只给没有锁工具的机器。
**没有试跑**(项目暂停,按要求只改脚本和文档);恢复后第一次打包时要核对:锁的拿放、优先级、Gradle 并发数是否生效。
手工开 Godot 编辑器或安卓模拟器时,自己先 acquire、用完 release。
