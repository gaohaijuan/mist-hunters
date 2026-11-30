# art_batch.ps1 — 并行(最多 2 条)跑 art_gen.ps1 画一批图。
# 用法(项目根目录): powershell -ExecutionPolicy Bypass -File tools\art_batch.ps1 -Names a,b,c -Ref E:\x\anchor.jpg,E:\y\ref.png
param(
  [Parameter(Mandatory = $true)][string[]]$Names,
  [string[]]$Ref = @(),
  [int]$Parallel = 2
)
$root = (Get-Location).Path
$refArg = ($Ref -join ',')
$queue = New-Object System.Collections.Queue
foreach ($n in $Names) { foreach ($one in ($n -split ',')) { if ($one.Trim()) { $queue.Enqueue($one.Trim()) } } }
$jobs = @()
while ($queue.Count -gt 0 -or $jobs.Count -gt 0) {
  while ($queue.Count -gt 0 -and $jobs.Count -lt $Parallel) {
    $n = $queue.Dequeue()
    $jobs += Start-Job -ArgumentList $root, $n, $refArg -ScriptBlock {
      param($r, $name, $refs)
      Set-Location $r
      & powershell -ExecutionPolicy Bypass -File tools\art_gen.ps1 -Name $name -Ref ($refs -split ',')
    }
  }
  Start-Sleep -Seconds 5
  $done = @($jobs | Where-Object { $_.State -ne 'Running' })
  foreach ($j in $done) { Receive-Job $j; Remove-Job $j }
  $jobs = @($jobs | Where-Object { $_.State -eq 'Running' })
}
Write-Output "ART_BATCH DONE"
