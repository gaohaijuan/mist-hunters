# 在 Windows（win-orca）上出局内画面的网页包。用法：
#   powershell -NoProfile -ExecutionPolicy Bypass -File client\tools\build_web.ps1 -Repo C:\work\hordeburst
# 用 Cocos Creator 3.8.8 命令行构建（不开编辑器界面、不弹窗口；退出码 36 = 成功），进程降到 BelowNormal，
# 构建完去掉 Cocos 启动画面（prototypes/stress-cocos/tools/no_splash.mjs）。出包在 client\build\web-mobile。
# 第一次构建会给新资源生成 .meta，要拷回仓库提交。
param([string]$Repo = 'C:\work\hordeburst')
$ErrorActionPreference = 'Stop'
$proj = Join-Path $Repo 'client'
$cocos = 'C:\ProgramData\cocos\editors\Creator\3.8.8\CocosCreator.exe'
$cfg = Join-Path $proj 'build-config\web-mobile.json'
$p = Start-Process -FilePath $cocos -ArgumentList @('--project', $proj, '--build', "configPath=$cfg") -PassThru -WindowStyle Hidden
try { $p.PriorityClass = 'BelowNormal' } catch {}
$p.WaitForExit()
$code = $p.ExitCode
if ($code -ne 36) { Write-Output "BUILD_FAIL exit=$code"; exit 1 }
$out = Join-Path $proj 'build\web-mobile'
node (Join-Path $Repo 'prototypes\stress-cocos\tools\no_splash.mjs') $out
if ($LASTEXITCODE -ne 0) { Write-Output 'BUILD_FAIL no_splash'; exit 1 }
Write-Output "BUILD_OK $out"
