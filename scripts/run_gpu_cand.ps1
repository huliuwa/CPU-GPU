param(
  [Parameter(Mandatory=$true)][double]$TargetMV,
  [Parameter(Mandatory=$true)][double]$TargetMHz,
  [int]$MemOffsetMHz = 0,
  [int]$PowerLimitPct = 100,
  [string]$Label = 'cand',
  [int]$DurationMs = 45000,
  [switch]$CustomFanCurve,
  [switch]$SetStartup,
  [int]$ProfileSlot = 3
)

$ErrorActionPreference = 'Continue'
$abTool = 'c:\Users\Administrator\Desktop\Gemini\超频\scripts\ab_curve_tool.ps1'
$fm = 'D:\图吧工具箱\图吧工具箱202601\tools\烤鸡工具\FurMark_win64\furmark.exe'
$csv = "D:\OC_Lab\logs\gpu_${Label}_fm2.csv"
$out = "D:\OC_Lab\logs\gpu_${Label}_stdout.txt"

Write-Host "`n============================================================" -ForegroundColor Cyan
Write-Host "TEST [$Label]: ${TargetMV}mV @ ${TargetMHz}MHz | Mem=+${MemOffsetMHz}MHz | PL=${PowerLimitPct}%" -ForegroundColor Cyan
Write-Host "============================================================" -ForegroundColor Cyan

# Build curve file
& $abTool -TargetMV $TargetMV -TargetMHz $TargetMHz -MemOffsetMHz $MemOffsetMHz -PowerLimitPct $PowerLimitPct -ProfileSlot $ProfileSlot -CustomFanCurve:$CustomFanCurve -SetStartup:$SetStartup

# Write tiny elevated apply script so Start-Process -Wait does NOT hang on Afterburner's handle
$tmpApply = 'D:\OC_Lab\tmp_ab_apply.ps1'
@"
Get-Process -Name 'MSIAfterburner' -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
Start-Sleep -Seconds 2
`$psi = New-Object System.Diagnostics.ProcessStartInfo
`$psi.FileName = 'D:\MSI Afterburner\MSIAfterburner.exe'
`$psi.Arguments = '-Profile$ProfileSlot'
`$psi.WindowStyle = [System.Diagnostics.ProcessWindowStyle]::Minimized
[System.Diagnostics.Process]::Start(`$psi) | Out-Null
Start-Sleep -Seconds 4
"@ | Set-Content -Path $tmpApply -Encoding ASCII

$p = Start-Process powershell.exe -Verb RunAs -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$tmpApply`"" -PassThru
$p.WaitForExit(15000) | Out-Null
Start-Sleep -Seconds 2

# Record display TDR count before test
$t0 = Get-Date

# Run FurMark 2 Vulkan 1080p benchmark with artifact scanner
& $fm --demo furmark-vk --width 1920 --height 1080 --benchmark --duration-ms $DurationMs --no-score-box --log-gpu-data --log-gpu-data-filename $csv --artifact-scanner 2>&1 | Out-File -FilePath $out -Encoding UTF8
$fmExit = $LASTEXITCODE

# Check TDR after test
$tdr = @(Get-WinEvent -FilterHashtable @{LogName='System'; Id=4101; StartTime=$t0} -ErrorAction SilentlyContinue).Count

$stdout = Get-Content $out -Raw -ErrorAction SilentlyContinue
$score = if ($stdout -match 'SCORE\s*:\s*(\d+)') { $Matches[1] } else { 'N/A' }
$fps = if ($stdout -match 'FPS \(min/avg/max\)\s*:\s*([^\r\n]+)') { $Matches[1].Trim() } else { 'N/A' }

# Parse last 10 rows of CSV for steady-state stats
$steadyClock = 'N/A'; $steadyMem = 'N/A'; $steadyPower = 'N/A'; $maxCore = 0; $maxHot = 0; $maxVram = 0; $steadyFan = 'N/A'
if (Test-Path $csv) {
  $rows = Get-Content $csv | Select-Object -Skip 1 | Select-Object -Last 10
  $clks = @(); $mems = @(); $pwrs = @(); $fans = @()
  foreach ($r in $rows) {
    $c = $r -split ','
    if ($c.Count -ge 13) {
      $temp = [int]$c[5].Trim(); if ($temp -gt $maxCore) { $maxCore = $temp }
      $hot  = [int]$c[6].Trim(); if ($hot -gt $maxHot) { $maxHot = $hot }
      $vt   = [int]$c[7].Trim(); if ($vt -gt $maxVram) { $maxVram = $vt }
      $fans += [int]$c[9].Trim()
      $clks += [int]$c[10].Trim()
      $mems += [int]$c[11].Trim()
      $pwrs += [int]$c[12].Trim()
    }
  }
  if ($clks.Count -gt 0) {
    $steadyClock = [Math]::Round(($clks | Measure-Object -Average).Average, 0)
    $steadyMem   = [Math]::Round(($mems | Measure-Object -Average).Average, 0)
    $steadyPower = [Math]::Round(($pwrs | Measure-Object -Average).Average, 0)
    $steadyFan   = [Math]::Round(($fans | Measure-Object -Average).Average, 0)
  }
}

$summary = "[RESULT] $Label | exit=$fmExit | TDR=$tdr | SCORE=$score | FPS=$fps | Clk=${steadyClock}MHz | Mem=${steadyMem}MT/s | Pwr=${steadyPower}W | Tcore=${maxCore}C Thot=${maxHot}C Tvram=${maxVram}C | Fan=${steadyFan}%"
Write-Host $summary -ForegroundColor Green
$summary | Add-Content -Path 'D:\OC_Lab\logs\gpu_sweep_summary.txt' -Encoding UTF8

# Check for artifact keyword in stdout
if ($stdout -match 'artifact.*([1-9]\d*)') {
  Write-Warning "POSSIBLE ARTIFACT DETECTED in $Label!"
}
if ($tdr -gt 0 -or $fmExit -ne 0) {
  Write-Warning "INSTABILITY DETECTED in $Label! (exit=$fmExit, TDR=$tdr)"
  exit 2
}
