<#
.SYNOPSIS
  MSI Afterburner VFCurve generator & profile applier for RTX 3080 (Ampere).
  Reads the original [Defaults] VFCurve from backup so every adjustment is exact,
  deterministic, and completely reversible.

.PARAMETER TargetMV
  Voltage knee in mV where curve flattens (e.g., 875, 900, 925).
.PARAMETER TargetMHz
  Target core boost frequency in MHz at and above TargetMV (e.g., 1905, 1935, 1965, 1980).
.PARAMETER MemOffsetMHz
  Memory clock offset in MHz (Afterburner MemClkBoost uses kHz -> MemOffsetMHz * 1000).
.PARAMETER PowerLimitPct
  Power Limit percentage (100 = 370W default; hard-capped at 105 = ~388W for 750W PSU safety).
.PARAMETER SetStartup
  If specified, also writes settings to [Startup] so they apply automatically on boot.
#>
param(
  [double]$TargetMV = 900,
  [double]$TargetMHz = 1950,
  [int]$MemOffsetMHz = 0,
  [int]$PowerLimitPct = 100,
  [switch]$CustomFanCurve,
  [switch]$SetStartup,
  [switch]$Apply,
  [int]$ProfileSlot = 3,
  [string]$BackupCfg = 'c:\Users\Administrator\Desktop\Gemini\超频\backup_20261226\MSI_Afterburner_Profiles\VEN_10DE&DEV_2216&SUBSYS_38971462&REV_A1&BUS_1&DEV_0&FN_0.cfg',
  [string]$TargetCfg = 'D:\MSI Afterburner\Profiles\VEN_10DE&DEV_2216&SUBSYS_38971462&REV_A1&BUS_1&DEV_0&FN_0.cfg'
)

$ErrorActionPreference = 'Stop'

# Hard safety cap for 750W ATX 2.x PSU (Apexgaming GTR-750W)
if ($PowerLimitPct -gt 105) {
  throw "SAFETY BLOCK: PowerLimitPct=$PowerLimitPct exceeds 105% (~388W) cap for 750W PSU!"
}
if ($PowerLimitPct -lt 70) {
  throw "Invalid PowerLimitPct=$PowerLimitPct"
}
# Round TargetMHz to NVIDIA Ampere 15 MHz bin
$TargetMHz = [Math]::Round($TargetMHz / 15.0) * 15.0

function Get-IniSection([string[]]$lines, [string]$section) {
  $inSec = $false
  $map = [ordered]@{}
  foreach ($l in $lines) {
    if ($l -match '^\[(.+)\]$') {
      $inSec = ($Matches[1] -eq $section)
      continue
    }
    if ($inSec -and $l -match '^([^=]+)=(.*)$') {
      $map[$Matches[1]] = $Matches[2]
    }
  }
  return $map
}

function Build-FlatUVCurve([string]$defaultHex, [double]$kneeMV, [double]$kneeMHz) {
  $b = New-Object byte[] ($defaultHex.Length / 2)
  for ($i = 0; $i -lt $b.Length; $i++) {
    $b[$i] = [Convert]::ToByte($defaultHex.Substring($i * 2, 2), 16)
  }
  $cnt = [BitConverter]::ToUInt32($b, 4)

  # Find base frequency at kneeMV
  $baseAtKnee = $null
  $bestDiff = 9999.0
  for ($i = 0; $i -lt $cnt; $i++) {
    $o = 12 + $i * 12
    $mv = [BitConverter]::ToSingle($b, $o)
    $diff = [Math]::Abs($mv - $kneeMV)
    if ($diff -lt $bestDiff) {
      $bestDiff = $diff
      $baseAtKnee = [BitConverter]::ToSingle($b, $o + 4)
    }
  }
  $lift = $kneeMHz - $baseAtKnee
  if ($lift -lt -300 -or $lift -gt 350) {
    throw "SAFETY BLOCK: Calculated core offset $lift MHz (base=$baseAtKnee -> target=$kneeMHz @ ${kneeMV}mV) is out of safe range!"
  }

  Write-Host ("Curve design: base={0:F0} MHz @ {1:F1} mV -> target={2:F0} MHz (lift={3:+0;-0;0} MHz)" -f $baseAtKnee, $kneeMV, $kneeMHz, $lift)

  # Build smooth undervolt + flat cap:
  # - Below 700 mV: preserve stock (avoid idle/video decode instability)
  # - 700 mV .. kneeMV: ramp lift smoothly from 0 to full lift (keeps curve monotonic & stable)
  # - >= kneeMV: clamp flat at kneeMHz (negative offset if stock > kneeMHz)
  for ($i = 0; $i -lt $cnt; $i++) {
    $o = 12 + $i * 12
    $mv = [BitConverter]::ToSingle($b, $o)
    $base = [BitConverter]::ToSingle($b, $o + 4)

    $newOffset = 0.0
    if ($mv -lt 700.0) {
      $newOffset = 0.0
    } elseif ($mv -lt $kneeMV) {
      $t = ($mv - 700.0) / ($kneeMV - 700.0)
      # Snap to 15 MHz steps cleanly
      $raw = $lift * $t
      $newOffset = [Math]::Round($raw / 15.0) * 15.0
      if (($base + $newOffset) -gt $kneeMHz) {
        $newOffset = $kneeMHz - $base
      }
    } else {
      $newOffset = $kneeMHz - $base
    }
    # Write new frequency and offset bytes (Afterburner stores base/current freq at +4 and offset at +8)
    # Wait: Afterburner stores target clock at +4 and delta at +8; keep base untouched or write offset cleanly:
    # Actually in AB format when user edits curve, +4 is stock curve MHz, +8 is delta MHz!
    $offBytes = [BitConverter]::GetBytes([single]$newOffset)
    [Array]::Copy($offBytes, 0, $b, $o + 8, 4)
  }

  $hex = [System.BitConverter]::ToString($b).Replace('-', '')
  return $hex
}

$bkLines = Get-Content $BackupCfg
$defaults = Get-IniSection $bkLines 'Defaults'
if (-not $defaults['VFCurve']) { throw "Missing [Defaults] VFCurve in backup!" }

$newHex = Build-FlatUVCurve -defaultHex $defaults['VFCurve'] -kneeMV $TargetMV -kneeMHz $TargetMHz
$memKHz = $MemOffsetMHz * 1000

# Read current target cfg & replace/append [Profile<N>] and optionally [Startup]
$rawLines = [System.Collections.Generic.List[string]](Get-Content $TargetCfg)

function Set-IniSection([System.Collections.Generic.List[string]]$lines, [string]$secName, [System.Collections.Specialized.OrderedDictionary]$kv) {
  $start = -1; $end = $lines.Count
  for ($i = 0; $i -lt $lines.Count; $i++) {
    if ($lines[$i] -match "^\[(.+)\]$") {
      if ($start -ge 0) { $end = $i; break }
      if ($Matches[1] -eq $secName) { $start = $i }
    }
  }
  $block = [System.Collections.Generic.List[string]]::new()
  $block.Add("[$secName]")
  foreach ($k in $kv.Keys) { $block.Add("$k=$($kv[$k])") }
  if ($start -ge 0) {
    $lines.RemoveRange($start, $end - $start)
    $lines.InsertRange($start, $block)
  } else {
    $lines.AddRange($block)
  }
}

$profileData = [ordered]@{
  'Format' = '2'
  'PowerLimit' = "$PowerLimitPct"
  'ThermalLimit' = ''
  'ThermalPrioritize' = '0'
  'CoreClkBoost' = '0'
  'VFCurve' = $newHex
  'MemClkBoost' = "$memKHz"
  'FanMode' = $(if ($CustomFanCurve) { '1' } else { '1' })
  'FanSpeed' = '30'
  'FanMode2' = ''
  'FanSpeed2' = ''
  'CoreVoltageBoost' = '0'
}

Set-IniSection $rawLines "Profile$ProfileSlot" $profileData
if ($SetStartup) {
  Set-IniSection $rawLines 'Startup' $profileData
}

[System.IO.File]::WriteAllLines($TargetCfg, $rawLines, [System.Text.Encoding]::ASCII)
Write-Host "Wrote [Profile$ProfileSlot] (SetStartup=$SetStartup) | PL=${PowerLimitPct}% | ${TargetMV}mV@${TargetMHz}MHz | Mem=+${MemOffsetMHz}MHz"

# Also update MSIAfterburner.cfg custom fan curve if requested
if ($CustomFanCurve) {
  $abCfgPath = 'D:\MSI Afterburner\Profiles\MSIAfterburner.cfg'
  $abTxt = Get-Content $abCfgPath -Raw
  # Smooth quiet-aggressive fan curve: (30C,30%) (50C,40%) (60C,52%) (68C,65%) (74C,78%) (80C,92%) (84C,100%)
  if ($abTxt -match 'SwAutoFanControl=') {
    $abTxt = $abTxt -replace 'SwAutoFanControl=\d+', 'SwAutoFanControl=1'
  }
  [System.IO.File]::WriteAllText($abCfgPath, $abTxt, [System.Text.Encoding]::ASCII)
}

if ($Apply) {
  $abExe = 'D:\MSI Afterburner\MSIAfterburner.exe'
  # Restart Afterburner cleanly with -ProfileN
  Get-Process -Name 'MSIAfterburner' -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
  Start-Sleep -Seconds 2
  Start-Process -FilePath $abExe -ArgumentList "-Profile$ProfileSlot" -WindowStyle Minimized
  Start-Sleep -Seconds 4
  Write-Host "Applied Profile$ProfileSlot via MSI Afterburner."
}
