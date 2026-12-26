<#
.SYNOPSIS
    fps-dpc-tuner — Generic Interrupt Affinity Policy (IntPolicy) Core Splitter
.DESCRIPTION
    Applies Windows official PCI Interrupt Affinity Policy registry entries:
      DevicePolicy = 4 (IrqPolicySpecifiedProcessors)
      AssignmentSetOverride = 8-byte little-endian KAFFINITY bitmask
    Zero background software, zero driver hooks, anti-cheat friendly.
    Dynamically computes the 64-bit bitmask for any logical CPU index (0..63).
    Requires Administrator privileges and a reboot to take effect.
.PARAMETER ProfilePath
    JSON profile defining "irqAffinity" entries: [{ "deviceMatch": "...", "cpu": 8, "label": "..." }].
.PARAMETER DeviceMatch
    Ad-hoc mode: exact PCI DeviceDesc substring/name (used with -Cpu).
.PARAMETER Cpu
    Ad-hoc mode: logical CPU index (0..63) to pin the device's interrupts to.
.PARAMETER WhatIfOnly
    Preview matched PCI devices and computed bitmasks without modifying the registry.
#>

[CmdletBinding()]
param(
    [string]$ProfilePath,
    [string]$DeviceMatch,
    [ValidateRange(0, 63)]
    [int]$Cpu = -1,
    [switch]$WhatIfOnly
)

$ErrorActionPreference = 'Stop'

function Get-AffinityMaskBytes([int]$cpuIndex) {
    if ($cpuIndex -lt 0 -or $cpuIndex -gt 63) { throw "CPU index $cpuIndex out of range (0..63)." }
    $mask = [uint64]1 -shl $cpuIndex
    return [BitConverter]::GetBytes($mask) # little-endian 8-byte array on x64
}

# Build target list
$targets = @()
if ($ProfilePath) {
    if (-not (Test-Path $ProfilePath)) { Write-Error "找不到配置文件: $ProfilePath"; exit 1 }
    $cfg = Get-Content -Path $ProfilePath -Raw -Encoding UTF8 | ConvertFrom-Json
    foreach ($entry in $cfg.irqAffinity) {
        $targets += [PSCustomObject]@{
            Label = if ($entry.label) { $entry.label } else { $entry.deviceMatch }
            Match = [string]$entry.deviceMatch
            Cpu   = [int]$entry.cpu
        }
    }
} elseif ($DeviceMatch -and $Cpu -ge 0) {
    $targets += [PSCustomObject]@{ Label = $DeviceMatch; Match = $DeviceMatch; Cpu = $Cpu }
} else {
    Write-Error '请提供 -ProfilePath <json> 或同时指定 -DeviceMatch <名称> -Cpu <逻辑核编号>！'
    exit 1
}

# Resolve unique PCI devices
$allPci = Get-ChildItem 'HKLM:\SYSTEM\CurrentControlSet\Enum\PCI' -Recurse -ErrorAction SilentlyContinue |
    Where-Object { $_.PSChildName -eq 'Interrupt Management' }

$resolved = @()
Write-Host '=== 正在解析目标 PCI 设备 ===' -ForegroundColor Cyan
foreach ($t in $targets) {
    $hits = @()
    foreach ($im in $allPci) {
        $devPath = $im.PSPath -replace '\\Device Parameters\\Interrupt Management$', ''
        $desc = ((Get-ItemProperty $devPath -ErrorAction SilentlyContinue).DeviceDesc -replace '^.*;', '')
        if ($desc -eq $t.Match) {
            $hits += [PSCustomObject]@{
                Target  = $t
                Desc    = $desc
                AffPath = Join-Path $im.PSPath 'Affinity Policy'
                MsiPath = Join-Path $im.PSPath 'MessageSignaledInterruptProperties'
            }
        }
    }
    if ($hits.Count -ne 1) {
        Write-Error ("定位 [{0}] 期望 1 个设备，实际命中 {1} 个，已安全中止（未做任何修改）！" -f $t.Label, $hits.Count)
        exit 1
    }
    $h = $hits[0]
    $maskBytes = Get-AffinityMaskBytes -cpuIndex $t.Cpu
    $maskHex = ($maskBytes | ForEach-Object { '{0:X2}' -f $_ }) -join ' '
    $msiVal = (Get-ItemProperty $h.MsiPath -ErrorAction SilentlyContinue).MSISupported
    Write-Host ("  [OK] {0} | MSI={1} | 目标=CPU {2} | Mask={3}" -f $h.Desc, $msiVal, $t.Cpu, $maskHex) -ForegroundColor Green
    $resolved += [PSCustomObject]@{ Hit = $h; Mask = $maskBytes; Hex = $maskHex }
}

if ($WhatIfOnly) {
    Write-Host "`n[WhatIfOnly] 仅预览模式，未修改任何注册表项。" -ForegroundColor Yellow
    exit 0
}

$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) {
    Write-Error '实际写入 HKLM 注册表需要右键以“管理员身份”运行 PowerShell！'
    exit 1
}

$confirm = Read-Host "`n确认写入以上 Interrupt Affinity Policy（会自动生成一键回滚脚本）？输入 YES 继续"
if ($confirm -ne 'YES') { Write-Host '已取消，未做任何修改。' -ForegroundColor Yellow; exit 0 }

$stamp = Get-Date -Format 'yyyyMMdd_HHmmss'
$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$repoRoot = Split-Path -Parent $scriptDir
$bkDir = Join-Path $repoRoot "backups\intpolicy_$stamp"
New-Item -ItemType Directory -Path $bkDir -Force | Out-Null

$rollback = New-Object System.Collections.Generic.List[string]
$rollback.Add('# 一键回滚 04_irq_split.ps1（须管理员身份运行，重启生效）')
$rollback.Add('$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)')
$rollback.Add('if (-not $isAdmin) { Write-Error "请以管理员身份运行！"; exit 1 }')
$rollback.Add('$ans = Read-Host "输入 YES 确认恢复原中断分配"')
$rollback.Add('if ($ans -ne "YES") { Write-Host "已取消。"; exit 0 }')

foreach ($item in $resolved) {
    $affPath = $item.Hit.AffPath
    if (-not (Test-Path $affPath)) { New-Item -Path $affPath -Force | Out-Null }
    $old = Get-ItemProperty $affPath -ErrorAction SilentlyContinue

    $psLiteral = ($affPath -replace '^Microsoft\.PowerShell\.Core\\Registry::', '') -replace '^HKEY_LOCAL_MACHINE\\', 'HKLM:\'
    $pathEsc = $psLiteral -replace "'", "''"
    if ($null -ne $old.DevicePolicy) {
        $rollback.Add("Set-ItemProperty -Path '$pathEsc' -Name 'DevicePolicy' -Type DWord -Value $($old.DevicePolicy) -ErrorAction SilentlyContinue")
    } else {
        $rollback.Add("Remove-ItemProperty -Path '$pathEsc' -Name 'DevicePolicy' -ErrorAction SilentlyContinue")
    }
    if ($null -ne $old.AssignmentSetOverride) {
        $bStr = ($old.AssignmentSetOverride | ForEach-Object { "0x{0:X2}" -f $_ }) -join ', '
        $rollback.Add("Set-ItemProperty -Path '$pathEsc' -Name 'AssignmentSetOverride' -Type Binary -Value ([byte[]]($bStr)) -ErrorAction SilentlyContinue")
    } else {
        $rollback.Add("Remove-ItemProperty -Path '$pathEsc' -Name 'AssignmentSetOverride' -ErrorAction SilentlyContinue")
    }

    Set-ItemProperty -Path $affPath -Name 'DevicePolicy' -Type DWord -Value 4
    Set-ItemProperty -Path $affPath -Name 'AssignmentSetOverride' -Type Binary -Value $item.Mask
    $chk = Get-ItemProperty $affPath
    $chkHex = ($chk.AssignmentSetOverride | ForEach-Object { '{0:X2}' -f $_ }) -join ' '
    Write-Host ("  [已写入校验] {0} -> Policy={1} | Assign={2}" -f $item.Hit.Target.Label, $chk.DevicePolicy, $chkHex) -ForegroundColor Green
}

$rollback.Add('Write-Host "已恢复原中断策略，请重启电脑生效！" -ForegroundColor Green')
$rbPath = Join-Path $bkDir 'rollback_intpolicy.ps1'
[System.IO.File]::WriteAllText($rbPath, ($rollback -join "`r`n"), (New-Object System.Text.UTF8Encoding $true))
Write-Host "`n完成！请【重启电脑】使中断路由生效。回滚脚本: $rbPath" -ForegroundColor Cyan
