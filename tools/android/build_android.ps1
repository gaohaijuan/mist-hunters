# HordeBurst Android build (Windows PowerShell 5+). Builds a copy of the repo, never the repo itself:
#   1. copies the repo to <Work>\project (no .git / build / android)
#   2. installs the Godot Android build template from the export templates (android_source.zip)
#   3. adds HordeBurst's bridges (android_bridge\*.java: HordeAds, HordeFirebase) as Godot v2 plugins,
#      the Google Mobile Ads + UMP + Firebase Analytics dependencies, the AdMob app id, and Firebase
#      collection off / consent denied by default (the game turns them on after UMP answers)
#   4. Firebase config: google-services.json (from -Secrets) turned into Android string resources,
#      the same ones the google-services Gradle plugin would generate
#   5. exports: -Kind qa    -> debuggable-feature APK, Google's TEST ad ids, signed with the editor debug key
#               -Kind store -> AAB with the real AdMob ids, signed with the release key from -Secrets
#
# Secrets (never in the repository; folder given by -Secrets or $env:HORDEBURST_SECRETS):
#   google-services.json   the game's own Firebase project with BOTH Android apps registered:
#                          com.tengdagames.hordeburst (store) and com.tengdagames.hordeburst.qa (QA),
#                          so QA data never mixes with real players' data
#   admob.json             {"app_id": "ca-app-pub-…~…", "rewarded": "ca-app-pub-…/…"}            (store)
#   keystore.json          {"path": "…\\release.keystore", "user": "alias", "password": "…"}      (store)
#
# Heavy-work queue (studio rule 2026-11-30, win-orca): only ONE project may export/Gradle/run an emulator at a
# time. This script takes the lock first (E:\work\_tools\buildlock.ps1 acquire hordeburst; waits 30 s at a time)
# and ALWAYS releases it, on success, failure or error. The build runs at BelowNormal priority and Gradle is
# capped at 4 workers (org.gradle.workers.max=4). A lock older than 2 hours is cleared by the tool: keep a build
# under 2 hours. -NoLock exists only for a machine without the lock tool; never use it on win-orca.
#
# Example:
#   powershell -ExecutionPolicy Bypass -File tools\android\build_android.ps1 -Godot E:\Toolchain\godot\Godot_v4.7.2-stable_win64_console.exe -Kind qa
param(
  [Parameter(Mandatory = $true)][string]$Godot,
  [ValidateSet('qa', 'store')][string]$Kind = 'qa',
  [string]$Repo = '',             # default: the repository this script is in
  [string]$Work = "$env:TEMP\hordeburst-android",
  [string]$Secrets = $env:HORDEBURST_SECRETS,
  [int]$VersionCode = 0,          # 0 = from the version: 0.4.1 -> 401
  [string]$VersionName = '',
  [ValidateSet('real', 'eea', 'us_state', 'other')][string]$QaRegion = 'real',
  [string]$QaTestDevice = '',
  [string]$GodotVersion = '4.7.2.stable',
  [string]$LockTool = 'E:\work\_tools\buildlock.ps1',
  [switch]$NoLock
)
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
$enc = New-Object Text.UTF8Encoding($false)
$script:LockHeld = $false
function Release-Lock {
  if ($script:LockHeld) {
    $script:LockHeld = $false
    try { & powershell -NoProfile -ExecutionPolicy Bypass -File $LockTool release hordeburst } catch { Write-Host "lock release failed: $_" }
  }
}
function Stop-Build($msg) { Write-Host "STOP: $msg"; Release-Lock; exit 1 }
# any unexpected error (ErrorActionPreference = Stop) must still release the lock
trap { Write-Host "ERROR: $_"; Release-Lock; exit 1 }
function Read-Text($p) { [IO.File]::ReadAllText($p) }
function Write-Text($p, $t) { [IO.File]::WriteAllText($p, $t, $enc) }

# ------------------------------------------------------------------ versions
$AdsVersion = '25.5.0'          # com.google.android.gms:play-services-ads
$UmpVersion = '4.0.0'           # com.google.android.ump:user-messaging-platform
$FirebaseBom = '35.2.0'         # com.google.firebase:firebase-bom (bump to the newest when building for the store)
$TestAppId = 'ca-app-pub-3940256099942544~3347511713'   # Google's sample AdMob app id

# PowerShell 5 does not fill $PSScriptRoot in parameter defaults (0.4.3 QA: the default became C:\)
if (-not $Repo) { $Repo = (Resolve-Path (Join-Path (Split-Path -Parent $MyInvocation.MyCommand.Path) '..\..')).Path }
if (-not (Test-Path (Join-Path $Repo 'project.godot')) -or -not (Test-Path (Join-Path $Repo 'android_bridge'))) { Stop-Build "not the HordeBurst repository: $Repo" }
if (-not (Test-Path $Godot)) { Stop-Build "Godot not found: $Godot" }
if ($Secrets -and -not (Test-Path $Secrets)) { Stop-Build "secrets folder not found: $Secrets" }
$pkg = if ($Kind -eq 'qa') { 'com.tengdagames.hordeburst.qa' } else { 'com.tengdagames.hordeburst' }
$P = "$Work\project"; $O = "$Work\out"

# ------------------------------------------------------------------ 0. heavy-work lock + low priority
if (-not $NoLock) {
  if (-not (Test-Path $LockTool)) { Stop-Build "lock tool not found: $LockTool (win-orca heavy work must queue; see header)" }
  & powershell -NoProfile -ExecutionPolicy Bypass -File $LockTool acquire hordeburst
  if ($LASTEXITCODE -ne 0) { Stop-Build "could not take the build lock (exit $LASTEXITCODE)" }
  $script:LockHeld = $true
}
try { (Get-Process -Id $PID).PriorityClass = 'BelowNormal' } catch { }   # children (Godot, Gradle) inherit it
New-Item -ItemType Directory -Force $P, $O | Out-Null

# ------------------------------------------------------------------ 1. copy
robocopy $Repo $P /MIR /XD "$Repo\.git" "$Repo\build" "$Repo\android" "$Repo\.godot" /NFL /NDL /NJH /NJS /NP | Out-Null
if ($LASTEXITCODE -ge 8) { Stop-Build "robocopy failed ($LASTEXITCODE)" }
$gitHead = try { (& git -C $Repo rev-parse --short HEAD) 2>$null } catch { "?" }
"repo $Repo @ $gitHead -> $P"

# ------------------------------------------------------------------ 2. Android build template
$zip = "$env:APPDATA\Godot\export_templates\$GodotVersion\android_source.zip"
if (-not (Test-Path $zip)) { Stop-Build "export templates missing: $zip (install Godot $GodotVersion export templates)" }
$B = "$P\android\build"
Expand-Archive -Path $zip -DestinationPath $B -Force
Write-Text "$P\android\.build_version" $GodotVersion
Write-Text "$B\.gdignore" ''
# Gradle: at most 4 workers (shared PC)
Add-Content -Path "$B\gradle.properties" -Value "`norg.gradle.workers.max=4" -Encoding ASCII
$manifest = @("$B\src\main\AndroidManifest.xml", "$B\AndroidManifest.xml") | Where-Object { Test-Path $_ } | Select-Object -First 1
$gradle = "$B\build.gradle"
if (-not $manifest -or -not (Test-Path $gradle)) { Stop-Build "template layout not recognised under $B" }
$javaRoot = if (Test-Path "$B\src\main\java") { "$B\src\main\java" } else { "$B\src" }
$resRoot = if (Test-Path "$B\src\main\res") { "$B\src\main\res" } else { "$B\res" }
"template ${GodotVersion} manifest=$manifest java=$javaRoot res=$resRoot"

# ------------------------------------------------------------------ 3. bridges, manifest, dependencies
$bj = "$javaRoot\com\hordeburst\bridge"; New-Item -ItemType Directory -Force $bj | Out-Null
Copy-Item "$Repo\android_bridge\com\hordeburst\bridge\*.java" $bj -Force

if ($Kind -eq 'store') {
  if (-not $Secrets -or -not (Test-Path "$Secrets\admob.json")) { Stop-Build "store build needs admob.json in the secrets folder" }
  $admob = Get-Content "$Secrets\admob.json" -Raw | ConvertFrom-Json
  if (-not $admob.app_id -or -not $admob.rewarded) { Stop-Build "admob.json needs app_id and rewarded" }
  $appId = [string]$admob.app_id; $rewarded = [string]$admob.rewarded
} else {
  $appId = $TestAppId; $rewarded = ''      # empty = Google's test rewarded unit (scripts/services/ads.gd)
}
$geo = @{ real = 0; eea = 1; us_state = 3; other = 4 }[$QaRegion]
Write-Text "$P\data\ads.json" ((@{ rewarded = $rewarded; qa_debug_geography = $geo; qa_test_device = $QaTestDevice } | ConvertTo-Json -Compress))
"ads: kind=$Kind app_id=" + ($(if ($Kind -eq 'store') { 'store (len ' + $appId.Length + ')' } else { 'Google test' })) + " qa_region=$QaRegion"

$mx = Read-Text $manifest
if ($mx -notmatch 'xmlns:tools=') { $mx = $mx.Replace('<manifest ', '<manifest xmlns:tools="http://schemas.android.com/tools" ') }
$meta = ''
foreach ($n in 'HordeAds', 'HordeFirebase') {
  if ($mx -notmatch "org.godotengine.plugin.v2.$n") { $meta += "        <meta-data android:name=`"org.godotengine.plugin.v2.$n`" android:value=`"com.hordeburst.bridge.$n`" />`n" }
}
$meta += "        <meta-data android:name=`"com.google.android.gms.ads.APPLICATION_ID`" android:value=`"$appId`" />`n"
# Studio rule (pipeline 07 §2): nothing of the ads SDK runs at launch, before the age answer
$meta += "        <provider android:name=`"com.google.android.gms.ads.MobileAdsInitProvider`" android:authorities=`"`${applicationId}.mobileadsinitprovider`" tools:node=`"remove`" />`n"
# No AD_SERVICES_CONFIG override: with play-services-ads 25.5.0 + firebase-bom 35.2.0 the manifests merge
# cleanly and @xml/gma_ad_services_config does not exist (0.4.3 QA: aapt "resource not found").
# If a later SDK pair conflicts on that property again, see game-studio-pipeline 07 §2b.
# Statistics off by default; the game sets consent, then turns collection on, only for a counted player (pipeline 08 §3)
$meta += "        <meta-data android:name=`"firebase_analytics_collection_enabled`" android:value=`"false`" />`n"
$meta += "        <meta-data android:name=`"firebase_crashlytics_collection_enabled`" android:value=`"false`" />`n"
$meta += "        <meta-data android:name=`"google_analytics_adid_collection_enabled`" android:value=`"false`" />`n"
foreach ($c in 'analytics_storage', 'ad_storage', 'ad_user_data', 'ad_personalization_signals') {
  $meta += "        <meta-data android:name=`"google_analytics_default_allow_$c`" android:value=`"false`" />`n"
}
$perm = ''
foreach ($pn in 'ACCESS_ADSERVICES_AD_ID', 'ACCESS_ADSERVICES_ATTRIBUTION', 'ACCESS_ADSERVICES_TOPICS') {
  $perm += "    <uses-permission android:name=`"android.permission.$pn`" tools:node=`"remove`" />`n"
}
$mx = $mx.Replace('</application>', $meta + '    </application>').Replace('</manifest>', $perm + '</manifest>')
Write-Text $manifest $mx
"manifest: plugins=" + ([regex]::Matches($mx, 'plugin.v2.Horde').Count) + " app_id=" + ([regex]::Matches($mx, 'gms.ads.APPLICATION_ID').Count) + " firebase_defaults=" + ([regex]::Matches($mx, 'google_analytics_default_allow_').Count) + " init_provider_removed=" + ([regex]::Matches($mx, 'MobileAdsInitProvider.*remove').Count) + " adservices_removed=" + ([regex]::Matches($mx, 'ADSERVICES.*remove').Count) + " adid_off=" + ([regex]::Matches($mx, 'adid_collection_enabled').Count)

$g = Read-Text $gradle
$g += "`n// HordeBurst: Google Mobile Ads, UMP and Firebase Analytics (tools/android/build_android.ps1)`ndependencies {`n" +
  "    implementation `"com.google.android.gms:play-services-ads:$AdsVersion`"`n" +
  "    implementation `"com.google.android.ump:user-messaging-platform:$UmpVersion`"`n" +
  "    implementation platform(`"com.google.firebase:firebase-bom:$FirebaseBom`")`n" +
  "    implementation `"com.google.firebase:firebase-analytics`"`n}`n"
Write-Text $gradle $g
"gradle: ads=$AdsVersion ump=$UmpVersion firebase-bom=$FirebaseBom"

# ------------------------------------------------------------------ 4. Firebase config
$gs = if ($Secrets) { "$Secrets\google-services.json" } else { '' }
if ($gs -and (Test-Path $gs)) {
  $j = Get-Content $gs -Raw | ConvertFrom-Json
  $client = $j.client | Where-Object { $_.client_info.android_client_info.package_name -eq $pkg } | Select-Object -First 1
  if (-not $client) { Stop-Build "google-services.json has no Android app for $pkg (register it in the game's Firebase project)" }
  $esc = { param($s) [Security.SecurityElement]::Escape([string]$s) }
  $vals = [ordered]@{
    google_app_id = $client.client_info.mobilesdk_app_id
    gcm_defaultSenderId = $j.project_info.project_number
    google_api_key = $client.api_key[0].current_key
    google_crash_reporting_api_key = $client.api_key[0].current_key
    project_id = $j.project_info.project_id
    google_storage_bucket = $j.project_info.storage_bucket
  }
  $xml = "<?xml version=`"1.0`" encoding=`"utf-8`"?>`n<resources>`n"
  foreach ($k in $vals.Keys) { if ($vals[$k]) { $xml += "    <string name=`"$k`" translatable=`"false`">" + (& $esc $vals[$k]) + "</string>`n" } }
  $xml += "</resources>`n"
  New-Item -ItemType Directory -Force "$resRoot\values" | Out-Null
  Write-Text "$resRoot\values\hordeburst_firebase.xml" $xml
  "firebase: config for $pkg (project " + $j.project_info.project_id + ")"
} elseif ($Kind -eq 'store') {
  Stop-Build "store build needs google-services.json in the secrets folder"
} else {
  "firebase: NO google-services.json - this QA build has no statistics (HordeFirebase.available() = false)"
}

# ------------------------------------------------------------------ 5. preset and export
$vn = if ($VersionName) { $VersionName } else { ([regex]::Match((Read-Text "$Repo\project.godot"), 'config/version="([^"]+)"')).Groups[1].Value }
if ($vn -notmatch '^\d+\.\d+\.\d$') { Stop-Build "config/version in project.godot must be x.y.z with z 0-9: $vn" }
if ($VersionCode -le 0) { $d = $vn.Split('.'); $VersionCode = [int]$d[0] * 10000 + [int]$d[1] * 100 + [int]$d[2] }
$ep = Read-Text "$P\export_presets.cfg"
$ep = [regex]::Replace($ep, 'version/code=\d+', "version/code=$VersionCode")
$ep = [regex]::Replace($ep, 'version/name="[^"]*"', "version/name=`"$vn" + $(if ($Kind -eq 'qa') { '-qa' } else { '' }) + '"')
$ep = [regex]::Replace($ep, 'custom_features="[^"]*"', $(if ($Kind -eq 'qa') { 'custom_features="qa"' } else { 'custom_features="store"' }))
$ep = [regex]::Replace($ep, 'gradle_build/export_format=\d', $(if ($Kind -eq 'qa') { 'gradle_build/export_format=0' } else { 'gradle_build/export_format=1' }))
$ep = [regex]::Replace($ep, 'package/unique_name="[^"]*"', "package/unique_name=`"$pkg`"")
$ep = [regex]::Replace($ep, 'package/name="[^"]*"', $(if ($Kind -eq 'qa') { 'package/name="HordeBurst QA"' } else { 'package/name="HordeBurst"' }))
Write-Text "$P\export_presets.cfg" $ep
"preset: version $vn ($VersionCode) kind=$Kind package=$pkg"

if ($Kind -eq 'qa') {
  $es = Read-Text "$env:APPDATA\Godot\editor_settings-4.7.tres"
  $env:GODOT_ANDROID_KEYSTORE_RELEASE_PATH = ([regex]::Match($es, 'export/android/debug_keystore = "([^"]*)"')).Groups[1].Value
  $u = ([regex]::Match($es, 'export/android/debug_keystore_user = "([^"]*)"')).Groups[1].Value; if (-not $u) { $u = 'androiddebugkey' }
  $env:GODOT_ANDROID_KEYSTORE_RELEASE_USER = $u
  $env:GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD = ([regex]::Match($es, 'export/android/debug_keystore_pass = "([^"]*)"')).Groups[1].Value
  if (-not $env:GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD) { $env:GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD = 'android' }
} else {
  if (-not (Test-Path "$Secrets\keystore.json")) { Stop-Build "store build needs keystore.json in the secrets folder" }
  $ks = Get-Content "$Secrets\keystore.json" -Raw | ConvertFrom-Json
  $env:GODOT_ANDROID_KEYSTORE_RELEASE_PATH = [string]$ks.path
  $env:GODOT_ANDROID_KEYSTORE_RELEASE_USER = [string]$ks.user
  $env:GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD = [string]$ks.password
  Remove-Variable ks
}
"keystore: " + (Test-Path $env:GODOT_ANDROID_KEYSTORE_RELEASE_PATH) + " (password set: " + [bool]$env:GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD + ")"

$ErrorActionPreference = 'Continue'
cmd /c "`"$Godot`" --headless --path `"$P`" --import > `"$Work\import.log`" 2>&1"
"import exit=$LASTEXITCODE"
$outFile = "$O\hordeburst-$vn-$Kind." + $(if ($Kind -eq 'qa') { 'apk' } else { 'aab' })
Remove-Item $outFile -ErrorAction SilentlyContinue
$proc = Start-Process -FilePath $Godot -ArgumentList "--headless --path `"$P`" --export-release `"Android`" `"$outFile`"" -PassThru -NoNewWindow -RedirectStandardOutput "$Work\export.log" -RedirectStandardError "$Work\export_err.log"
$null = $proc.Handle
try { $proc.PriorityClass = 'BelowNormal' } catch { }
# the console wrapper can outlive the export (Gradle's daemon keeps its handles): finish on the log
$t0 = Get-Date
while (-not $proc.HasExited -and ((Get-Date) - $t0).TotalMinutes -lt 25) {
  Start-Sleep 10
  $log = Get-Content "$Work\export.log" -Raw -ErrorAction SilentlyContinue
  if ($log -match '(?s)DONE \].{0,20}export' -or $log -match 'export for preset .* failed' -or (Test-Path $outFile)) { Start-Sleep 5; break }
}
if (-not $proc.HasExited) { Stop-Process -Id $proc.Id -Force -ErrorAction SilentlyContinue }
Remove-Item Env:GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD -ErrorAction SilentlyContinue
"--- export log errors"
Get-Content "$Work\export.log", "$Work\export_err.log" -ErrorAction SilentlyContinue | Where-Object { $_ -match 'SCRIPT ERROR|ERROR:|FAILED|error:' } | Select-Object -First 20
if (-not (Test-Path $outFile)) { Stop-Build "no output (see $Work\export.log)" }
$f = Get-Item $outFile
"OUTPUT $($f.FullName) $($f.Length) bytes sha256=" + (Get-FileHash $f.FullName).Hash
"BUILD DONE"
Release-Lock
