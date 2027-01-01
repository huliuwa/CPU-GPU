$ErrorActionPreference = 'Continue'
$suiteStart = Get-Date
$logFile = 'D:\OC_Lab\logs\super_mem_stress_20270102.txt'
$liveFile = 'D:\OC_Lab\logs\tm5_live_status.txt'
$stopFlag = 'D:\OC_Lab\tm5_super\stop.flag'
$tm5Src = 'D:\图吧工具箱\图吧工具箱202601\tools\内存工具\tm5'
$tm5Dir = 'D:\OC_Lab\tm5_super'
$p95Src = 'D:\图吧工具箱\图吧工具箱202601\tools\处理器工具\Prime95'
$p95Dir = 'D:\OC_Lab\prime95_imc'
$fm = 'D:\图吧工具箱\图吧工具箱202601\tools\烤鸡工具\FurMark_win64\furmark.exe'
$fmCsv = 'D:\OC_Lab\logs\super_mem_fm2_heatsoak.csv'
$fmOut = 'D:\OC_Lab\logs\super_mem_fm2_stdout.txt'

New-Item -ItemType Directory -Force -Path 'D:\OC_Lab\logs' | Out-Null
"=== SUPER MEMORY STRESS SUITE STARTED: $($suiteStart.ToString('yyyy-MM-dd HH:mm:ss')) ===" | Out-File -FilePath $logFile -Encoding UTF8

function Log-Line([string]$msg) {
  $ts = (Get-Date).ToString('HH:mm:ss')
  $line = "[$ts] $msg"
  Write-Host $line
  Add-Content -Path $logFile -Value $line -Encoding UTF8
}

function Get-EventCounts([datetime]$since) {
  $whea = @(Get-WinEvent -FilterHashtable @{LogName='System'; ProviderName='Microsoft-Windows-WHEA-Logger'; StartTime=$since} -ErrorAction SilentlyContinue)
  $tdr  = @(Get-WinEvent -FilterHashtable @{LogName='System'; Id=4101; StartTime=$since} -ErrorAction SilentlyContinue)
  $nv153 = @(Get-WinEvent -FilterHashtable @{LogName='System'; ProviderName='nvlddmkm'; Id=153; StartTime=$since} -ErrorAction SilentlyContinue)
  return [pscustomobject]@{
    WHEA = $whea.Count
    TDR = $tdr.Count
    NV153 = $nv153.Count
    WheaIds = ($whea | ForEach-Object { $_.Id }) -join ','
  }
}

function Get-GpuSnapshot {
  try {
    $q = nvidia-smi --query-gpu=temperature.gpu,power.draw,clocks.gr,clocks.mem,fan.speed --format=csv,noheader,nounits 2>$null
    if ($q) {
      $p = $q.Trim() -split ',\s*'
      if ($p.Count -ge 5) {
        return [pscustomobject]@{ Temp=[int]$p[0]; Power=[double]$p[1]; Gr=[int]$p[2]; Mem=[int]$p[3]; Fan=[int]$p[4]; Raw=$q.Trim() }
      }
    }
  } catch {}
  return $null
}

# ==============================================================================
# STAGE 1: TestMem5 0.13.1 (Absolut @ anta777) 40-min
#   00-20 min: Pure RAM/IMC torture
#   20-38 min: + FurMark 2 Vulkan 1080p (6GB VRAM + Artifact Scan, ~356W heat-soak!)
#   38-40 min: Tail check + clean stop
# ==============================================================================
Log-Line "=== STAGE 1: TM5 Absolut @ anta777 (40 min: 20m cold + 18m GPU 356W heat-soak + 2m tail) ==="
if (Test-Path $tm5Dir) { Remove-Item $tm5Dir -Recurse -Force -ErrorAction SilentlyContinue }
New-Item -ItemType Directory -Force -Path $tm5Dir | Out-Null
Copy-Item "$tm5Src\*" $tm5Dir -Recurse -Force
Remove-Item "$tm5Dir\Log.txt", $liveFile, $stopFlag -ErrorAction SilentlyContinue

@"
[Settings]
WindowPosX=100
WindowPosY=100
Config File=Absolut @ anta777.cfg
Show Log=1
"@ | Set-Content -Path "$tm5Dir\TM5.ini" -Encoding ASCII

# Elevated single-UAC agent (written separately to avoid nested here-string issues)
$agentPath = Join-Path $PSScriptRoot 'tm5_super_agent.ps1'

$s1Start = Get-Date
$agentProc = Start-Process powershell.exe -Verb RunAs -ArgumentList "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$agentPath`"" -PassThru
Log-Line "TM5 elevated agent launched (UAC accepted if running). Waiting up to 35s for TM5 PID..."

$tm5PidOk = $false
for ($w = 0; $w -lt 12; $w++) {
  Start-Sleep -Seconds 3
  if (Test-Path "$tm5Dir\tm5.pid") {
    $tpid = (Get-Content "$tm5Dir\tm5.pid" -ErrorAction SilentlyContinue).Trim()
    Log-Line "TM5 started (PID=$tpid)"
    $tm5PidOk = $true
    break
  }
}
if (-not $tm5PidOk) {
  Log-Line "ERROR: TM5 did not emit tm5.pid (UAC declined or blocked?)."
  exit 2
}

$tm5Errors = 0
$tm5Completed = $false
$heatStarted = $false
$heatStopped = $false
$fmProc = $null
$abortReason = ''
$lastUiSnap = ''
$lastLogMin = -1

while ($true) {
  Start-Sleep -Seconds 30
  $elSec = [int]((Get-Date) - $s1Start).TotalSeconds
  $elMin = [math]::Floor($elSec / 60)

  # Trigger FurMark 2 GPU Heat-Soak at min 20 (1200s) for 18 min (1080s)
  if (-not $heatStarted -and $elSec -ge 1200 -and $elSec -lt 2280) {
    $heatStarted = $true
    Log-Line ">>> STARTING GPU HEAT-SOAK: FurMark 2 Vulkan 1080p (18 min, 6GB VRAM + Artifact Scan)"
    Remove-Item $fmCsv, $fmOut, "$fmOut.err" -ErrorAction SilentlyContinue
    $fmProc = Start-Process -FilePath $fm -ArgumentList "--demo furmark-vk --width 1920 --height 1080 --max-time 1080 --furmark-vram-test-gb 6 --artifact-scanner --log-gpu-data --log-gpu-data-filename `"$fmCsv`" --no-score-box" -RedirectStandardOutput $fmOut -RedirectStandardError "$fmOut.err" -PassThru
  }
  if ($heatStarted -and -not $heatStopped -and $elSec -ge 2295) {
    $heatStopped = $true
    if ($fmProc -and -not $fmProc.HasExited) {
      Stop-Process -Id $fmProc.Id -Force -ErrorAction SilentlyContinue
    }
    Log-Line ">>> GPU HEAT-SOAK ENDED"
  }

  # Read live TM5 status
  $live = if (Test-Path $liveFile) { Get-Content $liveFile -Raw -ErrorAction SilentlyContinue } else { '' }
  if ($live) {
    if ($live -match '---UI---\r?\n([\s\S]*?)---LOG---') { $lastUiSnap = $Matches[1].Trim() }
    # Detect explicit error lines in TM5 UI or Log (avoid matching "Errors: 0" or "Error(s) : 0" or "0 error")
    if ($live -match 'Error detected|detected an error|Errors\s*:\s*[1-9]|Error\(s\)\s*:\s*[1-9]|TestMem5.*\b[1-9]\d*\s+error') {
      $tm5Errors++
      $abortReason = "TM5 error detected at ${elSec}s!"
      Log-Line "!!! $abortReason"
      Log-Line "TM5 LIVE SNAPSHOT:`n$live"
      break
    }
    if ($live -match 'completed\s+successfully|Testing completed|no errors' -and $live -notmatch '0:00:00') {
      $tm5Completed = $true
      Log-Line "TM5 reported completion early at ${elSec}s!"
      break
    }
    if ($live -match 'ALIVE=False' -and $elSec -ge 60) {
      Log-Line "TM5 exited at ${elSec}s."
      break
    }
  }

  # Check OS events & GPU safety
  $ev = Get-EventCounts $s1Start
  if ($ev.WHEA -gt 0 -or $ev.TDR -gt 0 -or $ev.NV153 -gt 0) {
    $abortReason = "Hardware/Driver event at ${elSec}s: WHEA=$($ev.WHEA) ($($ev.WheaIds)) TDR=$($ev.TDR) NV153=$($ev.NV153)"
    Log-Line "!!! $abortReason"
    break
  }

  $gpu = Get-GpuSnapshot
  if ($gpu -and $gpu.Temp -ge 85) {
    $abortReason = "GPU temp safety stop ($($gpu.Temp)C) at ${elSec}s!"
    Log-Line "!!! $abortReason"
    if ($fmProc -and -not $fmProc.HasExited) { Stop-Process -Id $fmProc.Id -Force -ErrorAction SilentlyContinue }
    break
  }

  # Log heartbeat every 5 minutes (and right when heat-soak begins/runs)
  if (($elMin % 5 -eq 0 -and $elMin -ne $lastLogMin) -or ($elSec -ge 1230 -and $elSec -lt 1265)) {
    $lastLogMin = $elMin
    $os = Get-CimInstance Win32_OperatingSystem
    $freeGB = [math]::Round($os.FreePhysicalMemory / 1MB, 2)
    $gpuStr = if ($gpu) { "GPU=$($gpu.Temp)C/$($gpu.Power)W/$($gpu.Gr)MHz/$($gpu.Mem)MHz/Fan$($gpu.Fan)%" } else { 'GPU=N/A' }
    $uiOne = ($lastUiSnap -replace '\r?\n', ' || ')
    if ($uiOne.Length -gt 240) { $uiOne = $uiOne.Substring(0, 240) + '...' }
    Log-Line ("Progress {0}/40 min | FreeRAM={1}GB | {2} | WHEA={3} TDR={4} NV153={5} | UI=[{6}]" -f $elMin, $freeGB, $gpuStr, $ev.WHEA, $ev.TDR, $ev.NV153, $uiOne)
  }

  if ($elSec -ge 2400) {
    Log-Line "Stage 1 reached 40 min target."
    break
  }
}

# Stop FurMark if still running, and tell TM5 agent to stop
if ($fmProc -and -not $fmProc.HasExited) {
  Stop-Process -Id $fmProc.Id -Force -ErrorAction SilentlyContinue
}
"stop" | Set-Content -Path $stopFlag -Encoding ASCII
$agentProc.WaitForExit(15000) | Out-Null
Start-Sleep -Seconds 2

$tm5FinalLog = if (Test-Path "$tm5Dir\Log.txt") { (Get-Content "$tm5Dir\Log.txt" -Raw -ErrorAction SilentlyContinue).Trim() } else { '' }
$tm5FinalLive = if (Test-Path $liveFile) { (Get-Content $liveFile -Raw -ErrorAction SilentlyContinue).Trim() } else { '' }
Log-Line "--- STAGE 1 RAW TM5 LOG ---`n$tm5FinalLog"
Log-Line "--- STAGE 1 FINAL UI SNAPSHOT ---`n$lastUiSnap"

# Summarize FurMark heat-soak CSV if created
$maxCore = 0; $maxHot = 0; $maxVram = 0; $maxPwr = 0; $avgPwr = 0; $artHit = $false
if (Test-Path $fmCsv) {
  $rows = Get-Content $fmCsv | Select-Object -Skip 10
  $pwrs = @()
  foreach ($r in $rows) {
    $c = $r -split ','
    if ($c.Count -ge 13) {
      $t = [int]$c[5].Trim(); if ($t -gt $maxCore) { $maxCore = $t }
      $h = [int]$c[6].Trim(); if ($h -gt $maxHot)  { $maxHot = $h }
      $v = [int]$c[7].Trim(); if ($v -gt $maxVram) { $maxVram = $v }
      $pw = [int]$c[12].Trim(); if ($pw -gt $maxPwr) { $maxPwr = $pw }; $pwrs += $pw
    }
  }
  if ($pwrs.Count -gt 0) { $avgPwr = [math]::Round(($pwrs | Measure-Object -Average).Average, 0) }
  $artTxt = Get-Content $fmOut -Raw -ErrorAction SilentlyContinue
  $artHit = ($artTxt -match 'artifact.*([1-9]\d*)')
  Log-Line ("HEAT-SOAK SUMMARY: CoreMax={0}C | HotspotMax={1}C | VRAMMax={2}C | PwrAvg={3}W PwrMax={4}W | ArtifactHit={5}" -f $maxCore, $maxHot, $maxVram, $avgPwr, $maxPwr, $artHit)
}

$evS1 = Get-EventCounts $s1Start
$s1Pass = ($tm5Errors -eq 0) -and (-not $artHit) -and ($evS1.WHEA -eq 0) -and ($evS1.TDR -eq 0) -and ($evS1.NV153 -eq 0)
Log-Line ("STAGE 1 DONE: pass={0} | tm5Errors={1} | completedEarly={2} | WHEA={3} TDR={4} NV153={5}" -f $s1Pass, $tm5Errors, $tm5Completed, $evS1.WHEA, $evS1.TDR, $evS1.NV153)

# ==============================================================================
# STAGE 2: Prime95 Large FFTs (10 min) — IMC / VCCSA / Gear 1 2000MHz torture
# Only run if Stage 1 had no hardware crash/abort
# ==============================================================================
$p95Errors = 0
$s2Pass = $true
if ($s1Pass) {
  Log-Line "=== STAGE 2: Prime95 Large FFTs (128K-8192K, 16GB RAM, 10 min IMC/SA test) ==="
  $s2Start = Get-Date
  if (Test-Path $p95Dir) { Remove-Item $p95Dir -Recurse -Force -ErrorAction SilentlyContinue }
  New-Item -ItemType Directory -Force -Path $p95Dir | Out-Null
  Copy-Item "$p95Src\prime95.exe","$p95Src\lib*.dll" $p95Dir -Force

  @"
UsePrimenet=0
TortureThreads=20
TortureWeak=0
MinTortureFFT=128
MaxTortureFFT=8192
TortureMem=16384
TortureTime=2
StressTester=1
"@ | Set-Content -Path "$p95Dir\prime.txt" -Encoding ASCII
  "Test=Large" | Set-Content -Path "$p95Dir\local.txt" -Encoding ASCII

  $p95Proc = Start-Process -FilePath "$p95Dir\prime95.exe" -ArgumentList '-t' -WorkingDirectory $p95Dir -PassThru -WindowStyle Minimized
  $el = 0
  while ($el -lt 600) {
    Start-Sleep -Seconds 20
    $el += 20
    if ($p95Proc.HasExited) {
      Log-Line "Prime95 exited early at ${el}s (code=$($p95Proc.ExitCode))"
      break
    }
    if (Test-Path "$p95Dir\results.txt") {
      $res = Get-Content "$p95Dir\results.txt" -Raw -ErrorAction SilentlyContinue
      if ($res -match 'FATAL ERROR|Hardware failure|ILLEGAL SUMOUT|ROUNDING was') {
        $p95Errors++
        Log-Line "!!! PRIME95 ERROR at ${el}s:`n$res"
        break
      }
    }
    $ev2 = Get-EventCounts $s2Start
    if ($ev2.WHEA -gt 0) {
      Log-Line "!!! WHEA during Prime95 at ${el}s: WHEA=$($ev2.WHEA) ($($ev2.WheaIds))"
      $p95Errors++
      break
    }
    if ($el % 120 -eq 0) {
      $perf = (Get-CimInstance Win32_PerfFormattedData_Counters_ProcessorInformation | Where-Object { $_.Name -eq '_Total' }).PercentProcessorPerformance
      $estClk = [math]::Round(3500 * $perf / 100, 0)
      Log-Line "  Prime95 Large FFT @ ${el}/600s | EstAvgClock=${estClk}MHz | WHEA=$($ev2.WHEA)"
    }
  }
  if (-not $p95Proc.HasExited) { Stop-Process -Id $p95Proc.Id -Force -ErrorAction SilentlyContinue }
  Start-Sleep -Seconds 2
  $p95Res = if (Test-Path "$p95Dir\results.txt") { (Get-Content "$p95Dir\results.txt" -Raw).Trim() } else { 'No errors logged' }
  $evS2 = Get-EventCounts $s2Start
  $s2Pass = ($p95Errors -eq 0) -and ($evS2.WHEA -eq 0)
  Log-Line "STAGE 2 DONE: pass=$s2Pass | p95Errors=$p95Errors | elapsed=${el}s | WHEA=$($evS2.WHEA) | results=[$p95Res]"
} else {
  Log-Line "STAGE 2 SKIPPED because Stage 1 failed/aborted: $abortReason"
  $s2Pass = $false
}

# Cleanup temporary helper files
Remove-Item $agentPath, $stopFlag -ErrorAction SilentlyContinue

$evAll = Get-EventCounts $suiteStart
$totMin = [math]::Round(((Get-Date) - $suiteStart).TotalMinutes, 1)
$overall = $s1Pass -and $s2Pass -and ($evAll.WHEA -eq 0) -and ($evAll.TDR -eq 0) -and ($evAll.NV153 -eq 0)
Log-Line "=== SUPER MEMORY STRESS FINISHED in ${totMin} min | OVERALL_PASS=$overall | WHEA=$($evAll.WHEA) TDR=$($evAll.TDR) NV153=$($evAll.NV153) ==="
if (-not $overall) { exit 1 }

