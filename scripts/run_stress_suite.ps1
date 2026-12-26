<#
.SYNOPSIS
  Balanced ~34-minute multi-stage stress test suite for:
  - CPU (i5-13600KF @ BIOS 53P/41E/45R)
  - RAM/IMC (Samsung B-Die DDR4-4000 CL15-16-16-28 Gear 1)
  - GPU (RTX 3080 10G @ 900mV 1965MHz flat curve, Mem +800MHz, PL 100%)
  - PSU transient co-load (Apexgaming GTR-750W Gold)
#>
$ErrorActionPreference = 'Continue'
$suiteStart = Get-Date
$logFile = 'D:\OC_Lab\logs\stress_suite_report.txt'
"=== STRESS SUITE STARTED: $($suiteStart.ToString('o')) ===" | Out-File -FilePath $logFile -Encoding UTF8

function Log-Line([string]$msg, [string]$color='White') {
  $ts = (Get-Date).ToString('HH:mm:ss')
  $line = "[$ts] $msg"
  Write-Host $line -ForegroundColor $color
  $line | Add-Content -Path $logFile -Encoding UTF8
}

function Check-Events([datetime]$since, [string]$stage) {
  $whea = @(Get-WinEvent -FilterHashtable @{LogName='System'; ProviderName='Microsoft-Windows-WHEA-Logger'; StartTime=$since} -ErrorAction SilentlyContinue)
  $tdr  = @(Get-WinEvent -FilterHashtable @{LogName='System'; Id=4101; StartTime=$since} -ErrorAction SilentlyContinue)
  Log-Line "$stage Event Check -> WHEA=$($whea.Count) | TDR(4101)=$($tdr.Count)" $(if ($whea.Count -eq 0 -and $tdr.Count -eq 0) {'Green'} else {'Red'})
  return ($whea.Count -eq 0 -and $tdr.Count -eq 0)
}

# ==============================================================================
# STAGE 1: Cinebench R23 Multi-Core 8-min Thermal & Clock-Stretching Soak
# ==============================================================================
Log-Line "=== STAGE 1: Cinebench R23 Multi-Core 8-min Soak ===" 'Cyan'
$s1Start = Get-Date
$cb = 'D:\搞机工具\CinebenchR23\Cinebench.exe'
$cbLog = 'D:\OC_Lab\logs\stress_s1_cb23_8m.txt'
& $cb g_acceptDisclaimer=true g_CinebenchCpuXTest=true g_CinebenchMinimumTestDuration=480 2>&1 | Out-File -FilePath $cbLog -Encoding UTF8
$cbExit = $LASTEXITCODE
$cbScore = (Get-Content $cbLog | Select-String 'CB \d' | Select-Object -Last 1).Line
Log-Line "STAGE 1 DONE: exit=$cbExit | $cbScore" $(if ($cbExit -eq 0) {'Green'} else {'Red'})
$s1Ok = Check-Events $s1Start 'STAGE 1'

# ==============================================================================
# STAGE 2: Prime95 Blend (CPU + IMC/RAM) 8-min Torture Test (sandboxed copy)
# ==============================================================================
Log-Line "=== STAGE 2: Prime95 Blend (CPU + DDR4-4000 Gear 1 IMC/RAM) 8-min ===" 'Cyan'
$s2Start = Get-Date
$p95Src = 'D:\图吧工具箱\图吧工具箱202601\tools\处理器工具\Prime95'
$p95Dir = 'D:\OC_Lab\prime95_run'
if (Test-Path $p95Dir) { Remove-Item $p95Dir -Recurse -Force -ErrorAction SilentlyContinue }
New-Item -ItemType Directory -Force -Path $p95Dir | Out-Null
Copy-Item "$p95Src\prime95.exe","$p95Src\lib*.dll" $p95Dir -Force

# Write prime.txt for clean Blend torture test (20 threads, auto FFT, no network/prompts)
@"
UsePrimenet=0
TortureThreads=20
TortureWeak=0
MinTortureFFT=4
MaxTortureFFT=4096
TortureMem=16384
TortureTime=3
StressTester=1
"@ | Set-Content -Path "$p95Dir\prime.txt" -Encoding ASCII
"Test=Blend" | Set-Content -Path "$p95Dir\local.txt" -Encoding ASCII

$p95Proc = Start-Process -FilePath "$p95Dir\prime95.exe" -ArgumentList '-t' -WorkingDirectory $p95Dir -PassThru -WindowStyle Minimized
$p95Errors = 0
$elapsed = 0
while ($elapsed -lt 480) {
  Start-Sleep -Seconds 20
  $elapsed += 20
  if ($p95Proc.HasExited) {
    Log-Line "Prime95 exited early at ${elapsed}s (code=$($p95Proc.ExitCode))!" 'Yellow'
    break
  }
  $perf = (Get-CimInstance Win32_PerfFormattedData_Counters_ProcessorInformation | Where-Object { $_.Name -eq '_Total' }).PercentProcessorPerformance
  $estClk = [Math]::Round(3500 * $perf / 100, 0)
  if ($elapsed % 60 -eq 0) {
    Log-Line "  Prime95 @ ${elapsed}s/480s | EstAvgClock=${estClk}MHz"
  }
  if (Test-Path "$p95Dir\results.txt") {
    $res = Get-Content "$p95Dir\results.txt" -Raw
    if ($res -match 'FATAL ERROR|Hardware failure|ILLEGAL SUMOUT|ROUNDING was') {
      Log-Line "PRIME95 ERROR DETECTED at ${elapsed}s: $res" 'Red'
      $p95Errors++
      break
    }
  }
}
if (-not $p95Proc.HasExited) { Stop-Process -Id $p95Proc.Id -Force -ErrorAction SilentlyContinue }
Start-Sleep -Seconds 2
$p95Res = if (Test-Path "$p95Dir\results.txt") { (Get-Content "$p95Dir\results.txt" -Raw).Trim() } else { 'No errors logged' }
Log-Line "STAGE 2 DONE: errors=$p95Errors | elapsed=${elapsed}s | results=[$p95Res]" $(if ($p95Errors -eq 0) {'Green'} else {'Red'})
$s2Ok = Check-Events $s2Start 'STAGE 2'

# ==============================================================================
# STAGE 3: TestMem5 (TM5 1usmus v3) 6-min Quick RAM/IMC Validation (sandboxed)
# ==============================================================================
Log-Line "=== STAGE 3: TestMem5 (TM5 1usmus v3) 6-min RAM/IMC Validation ===" 'Cyan'
$s3Start = Get-Date
$tm5Src = 'D:\图吧工具箱\图吧工具箱202601\tools\内存工具\tm5'
$tm5Dir = 'D:\OC_Lab\tm5_run'
if (Test-Path $tm5Dir) { Remove-Item $tm5Dir -Recurse -Force -ErrorAction SilentlyContinue }
New-Item -ItemType Directory -Force -Path $tm5Dir | Out-Null
Copy-Item "$tm5Src\*" $tm5Dir -Recurse -Force
Remove-Item "$tm5Dir\Log.txt" -ErrorAction SilentlyContinue
@"
[Settings]
WindowPosX=100
WindowPosY=100
Config File=1usmus v3 @ 1usmus.cfg
Show Log=1
"@ | Set-Content -Path "$tm5Dir\TM5.ini" -Encoding ASCII

# TM5 requires elevation for locking pages cleanly; launch elevated via wrapper
$tm5Wrapper = 'D:\OC_Lab\tmp_tm5_run.ps1'
@"
`$p = Start-Process -FilePath '$tm5Dir\TM5.exe' -WorkingDirectory '$tm5Dir' -PassThru
`$p.Id | Set-Content '$tm5Dir\tm5.pid'
"@ | Set-Content -Path $tm5Wrapper -Encoding ASCII
$wp = Start-Process powershell.exe -Verb RunAs -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$tm5Wrapper`"" -PassThru
$wp.WaitForExit(15000) | Out-Null
Start-Sleep -Seconds 3

$tm5Errors = 0
$elapsed = 0
while ($elapsed -lt 360) {
  Start-Sleep -Seconds 20
  $elapsed += 20
  if (Test-Path "$tm5Dir\Log.txt") {
    $tlog = Get-Content "$tm5Dir\Log.txt" -Raw
    if ($tlog -match 'Error') {
      Log-Line "TM5 ERROR DETECTED at ${elapsed}s:`n$tlog" 'Red'
      $tm5Errors++
      break
    }
    if ($tlog -match 'completed') {
      Log-Line "TM5 completed early at ${elapsed}s!" 'Green'
      break
    }
  }
  if ($elapsed % 60 -eq 0) { Log-Line "  TM5 @ ${elapsed}s/360s running..." }
}
# Stop TM5 cleanly (elevated)
$tm5Kill = 'D:\OC_Lab\tmp_tm5_kill.ps1'
"Get-Process -Name 'TM5' -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue" | Set-Content -Path $tm5Kill -Encoding ASCII
$kp = Start-Process powershell.exe -Verb RunAs -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$tm5Kill`"" -PassThru
$kp.WaitForExit(10000) | Out-Null
$tm5Final = if (Test-Path "$tm5Dir\Log.txt") { (Get-Content "$tm5Dir\Log.txt" -Raw).Trim() } else { 'No Log.txt emitted (GUI required or stopped)' }
Log-Line "STAGE 3 DONE: errors=$tm5Errors | elapsed=${elapsed}s`n$tm5Final" $(if ($tm5Errors -eq 0) {'Green'} else {'Red'})
$s3Ok = Check-Events $s3Start 'STAGE 3'

# ==============================================================================
# STAGE 4: Dual Stress — RTX 3080 (6GB VRAM + Artifact Scan) + Pulsed CPU Load (10 min)
# ==============================================================================
Log-Line "=== STAGE 4: Dual Stress 10-min (GPU+6GB VRAM+Artifact Scan + Pulsed CPU Transients) ===" 'Cyan'
$s4Start = Get-Date
$fm = 'D:\图吧工具箱\图吧工具箱202601\tools\烤鸡工具\FurMark_win64\furmark.exe'
$fmCsv = 'D:\OC_Lab\logs\stress_s4_dual_fm2.csv'
$fmOut = 'D:\OC_Lab\logs\stress_s4_dual_stdout.txt'

$fmProc = Start-Process -FilePath $fm -ArgumentList "--demo furmark-vk --width 1920 --height 1080 --max-time 600 --furmark-vram-test-gb 6 --artifact-scanner --log-gpu-data --log-gpu-data-filename `"$fmCsv`" --no-score-box" -RedirectStandardOutput $fmOut -RedirectStandardError "$fmOut.err" -PassThru

# Pulse 10 background PowerShell math workers (simulates FPS game CPU transient spikes & PSU load swings)
$jobs = @()
$cycle = 0
while (-not $fmProc.HasExited -and ((Get-Date) - $s4Start).TotalSeconds -lt 615) {
  $cycle++
  # 15s CPU burst (6 threads = simulates P-core FPS burst + PSU transient!)
  $jobs = 1..6 | ForEach-Object {
    Start-Job -ScriptBlock {
      $end = (Get-Date).AddSeconds(15)
      $x = 1.0001
      while ((Get-Date) -lt $end) { $x = [Math]::Sqrt($x * 1.000001 + 1.0) }
    }
  }
  $jobs | Wait-Job -Timeout 20 | Out-Null
  $jobs | Remove-Job -Force -ErrorAction SilentlyContinue
  # 10s rest while GPU stays pinned at 100%
  Start-Sleep -Seconds 10
  if ($cycle % 4 -eq 0) {
    $q = nvidia-smi --query-gpu=clocks.gr,clocks.mem,power.draw,temperature.gpu,fan.speed --format=csv,noheader
    Log-Line "  Dual Stress cycle $cycle -> GPU: $q"
  }
}
if (-not $fmProc.HasExited) { Stop-Process -Id $fmProc.Id -Force -ErrorAction SilentlyContinue }

# Summarize FurMark 10-min CSV
$maxCore = 0; $maxHot = 0; $maxVram = 0; $maxPwr = 0; $minClk = 9999; $avgClk = 0; $clks = @(); $pwrs = @()
if (Test-Path $fmCsv) {
  $rows = Get-Content $fmCsv | Select-Object -Skip 10
  foreach ($r in $rows) {
    $c = $r -split ','
    if ($c.Count -ge 13) {
      $t = [int]$c[5].Trim(); if ($t -gt $maxCore) { $maxCore = $t }
      $h = [int]$c[6].Trim(); if ($h -gt $maxHot)  { $maxHot = $h }
      $v = [int]$c[7].Trim(); if ($v -gt $maxVram) { $maxVram = $v }
      $k = [int]$c[10].Trim(); if ($k -lt $minClk) { $minClk = $k }; $clks += $k
      $pw = [int]$c[12].Trim(); if ($pw -gt $maxPwr) { $maxPwr = $pw }; $pwrs += $pw
    }
  }
  if ($clks.Count -gt 0) {
    $avgClk = [Math]::Round(($clks | Measure-Object -Average).Average, 0)
    $avgPwr = [Math]::Round(($pwrs | Measure-Object -Average).Average, 0)
  }
}
$artTxt = Get-Content $fmOut -Raw -ErrorAction SilentlyContinue
$artHit = ($artTxt -match 'artifact.*([1-9]\d*)')
Log-Line "STAGE 4 DONE: CoreMax=${maxCore}C | HotspotMax=${maxHot}C | VRAMMax=${maxVram}C | PwrAvg=${avgPwr}W PwrMax=${maxPwr}W | ClkMin=${minClk}MHz ClkAvg=${avgClk}MHz | ArtifactHit=$artHit" $(if (-not $artHit -and $maxCore -le 78 -and $maxHot -le 95 -and $maxPwr -le 375) {'Green'} else {'Red'})
$s4Ok = Check-Events $s4Start 'STAGE 4'

# ==============================================================================
# FINAL VERDICT
# ==============================================================================
Log-Line "=== FINAL SUITE EVENT CHECK (FULL RUN) ===" 'Cyan'
$allEventsOk = Check-Events $suiteStart 'FULL SUITE'
$totalMin = [Math]::Round(((Get-Date) - $suiteStart).TotalMinutes, 1)
$passed = ($cbExit -eq 0) -and ($p95Errors -eq 0) -and ($tm5Errors -eq 0) -and (-not $artHit) -and $allEventsOk
Log-Line "=== STRESS SUITE FINISHED in ${totalMin} min | OVERALL PASS=$passed ===" $(if ($passed) {'Green'} else {'Red'})
if (-not $passed) { exit 1 }
