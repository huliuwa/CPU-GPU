<#
.SYNOPSIS
    fps-dpc-tuner — Generic Backup & Rollback Generator
.DESCRIPTION
    Exports key registry hives, active power plan (.pow), bcdedit store (.bcd),
    active NIC advanced properties (.csv), and PCI MSI/Affinity snapshot (.json)
    into .\backups\<timestamp>\ alongside an executable rollback.ps1 script.
    Never modifies any system settings.
#>

[CmdletBinding()]
param(
    [string]$OutputDir
)

$ErrorActionPreference = 'Continue'
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) {
    Write-Error '请右键以“管理员身份”运行 PowerShell！'
    exit 1
}

$stamp = Get-Date -Format 'yyyyMMdd_HHmmss'
$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$repoRoot = Split-Path -Parent $scriptDir
if (-not $OutputDir) { $OutputDir = Join-Path $repoRoot 'backups' }
$bkDir = Join-Path $OutputDir $stamp
New-Item -ItemType Directory -Path $bkDir -Force | Out-Null

Write-Host "正在备份系统关键调优状态 -> $bkDir" -ForegroundColor Cyan

$regMap = [ordered]@{
    'PriorityControl.reg' = 'HKLM\SYSTEM\CurrentControlSet\Control\PriorityControl'
    'Kernel.reg'          = 'HKLM\SYSTEM\CurrentControlSet\Control\Session Manager\kernel'
    'Mouclass.reg'        = 'HKLM\SYSTEM\CurrentControlSet\Services\mouclass\Parameters'
    'Mouse.reg'           = 'HKCU\Control Panel\Mouse'
    'GraphicsDrivers.reg' = 'HKLM\SYSTEM\CurrentControlSet\Control\GraphicsDrivers'
    'Dwm.reg'             = 'HKLM\SOFTWARE\Microsoft\Windows\Dwm'
    'UserGpuPref.reg'     = 'HKCU\Software\Microsoft\DirectX\UserGpuPreferences'
    'GameConfigStore.reg' = 'HKCU\System\GameConfigStore'
    'GameDVR.reg'         = 'HKCU\SOFTWARE\Microsoft\Windows\CurrentVersion\GameDVR'
    'GameBar.reg'         = 'HKCU\SOFTWARE\Microsoft\GameBar'
}
foreach ($file in $regMap.Keys) {
    $target = Join-Path $bkDir $file
    reg export $regMap[$file] $target /y 2>$null | Out-Null
    if (Test-Path $target) { Write-Host "  [OK] $file" -ForegroundColor Green }
    else { Write-Host "  [跳过] $($regMap[$file]) 不存在" -ForegroundColor DarkYellow }
}

$schemeLine = powercfg /getactivescheme
$schemeGuid = if ($schemeLine -match '([0-9a-fA-F-]{36})') { $Matches[1] } else { '' }
$schemeGuid | Set-Content -Path (Join-Path $bkDir 'active_power_guid.txt') -Encoding ASCII
if ($schemeGuid) {
    powercfg /export (Join-Path $bkDir 'active_power_plan.pow') $schemeGuid | Out-Null
    Write-Host "  [OK] 电源方案 ($schemeGuid)" -ForegroundColor Green
}

bcdedit /export (Join-Path $bkDir 'bcd_backup.bcd') | Out-Null
if (Test-Path (Join-Path $bkDir 'bcd_backup.bcd')) { Write-Host '  [OK] bcd_backup.bcd' -ForegroundColor Green }

$nicProps = Get-NetAdapter | Where-Object { $_.Status -eq 'Up' } | ForEach-Object {
    $adName = $_.Name
    Get-NetAdapterAdvancedProperty -Name $adName -ErrorAction SilentlyContinue |
        Select-Object @{N='Adapter';E={$adName}}, DisplayName, RegistryKeyword, DisplayValue, RegistryValue
}
if ($nicProps) {
    $nicProps | Export-Csv -Path (Join-Path $bkDir 'nic_advanced_props.csv') -NoTypeInformation -Encoding UTF8
    Write-Host '  [OK] nic_advanced_props.csv' -ForegroundColor Green
}

$pciSnap = @()
Get-ChildItem 'HKLM:\SYSTEM\CurrentControlSet\Enum\PCI' -Recurse -ErrorAction SilentlyContinue |
    Where-Object { $_.PSChildName -eq 'MessageSignaledInterruptProperties' -or $_.PSChildName -eq 'Affinity Policy' } |
    ForEach-Object {
        $p = Get-ItemProperty $_.PSPath -ErrorAction SilentlyContinue
        $pciSnap += [PSCustomObject]@{
            Path                  = $_.Name
            MSISupported          = $p.MSISupported
            MessageNumberLimit    = $p.MessageNumberLimit
            DevicePolicy          = $p.DevicePolicy
            DevicePriority        = $p.DevicePriority
            AssignmentSetOverride = if ($p.AssignmentSetOverride) { [byte[]]$p.AssignmentSetOverride } else { $null }
        }
    }
$pciSnap | ConvertTo-Json -Depth 4 | Set-Content -Path (Join-Path $bkDir 'pci_interrupts.json') -Encoding UTF8
Write-Host '  [OK] pci_interrupts.json' -ForegroundColor Green

$rollbackContent = @'
<#
.SYNOPSIS
    一键回滚本次备份的注册表、电源方案与网卡属性（须管理员身份运行）
#>
$ErrorActionPreference = 'Continue'
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) { Write-Error '请以管理员身份运行！'; exit 1 }

$dir = Split-Path -Parent $MyInvocation.MyCommand.Path
$ans = Read-Host "输入 YES 确认回滚备份目录 [$dir]"
if ($ans -ne 'YES') { Write-Host '已取消。'; exit 0 }

Get-ChildItem -Path $dir -Filter '*.reg' | ForEach-Object {
    reg import $_.FullName | Out-Null
    Write-Host "  [已还原] $($_.Name)" -ForegroundColor Green
}
$guidFile = Join-Path $dir 'active_power_guid.txt'
if (Test-Path $guidFile) {
    $guid = (Get-Content $guidFile -Raw).Trim()
    if ($guid) { powercfg /setactive $guid | Out-Null; Write-Host "  [已还原] 电源方案 $guid" -ForegroundColor Green }
}
$nicFile = Join-Path $dir 'nic_advanced_props.csv'
if (Test-Path $nicFile) {
    Import-Csv $nicFile | ForEach-Object {
        if ($_.RegistryKeyword -and $_.RegistryValue) {
            Set-NetAdapterAdvancedProperty -Name $_.Adapter -RegistryKeyword $_.RegistryKeyword -RegistryValue $_.RegistryValue -ErrorAction SilentlyContinue
        }
    }
    Write-Host '  [已还原] 网卡高级属性' -ForegroundColor Green
}
Write-Host '回滚完成！如需还原 bcdedit 请手动执行: bcdedit /import .\bcd_backup.bcd，然后重启。' -ForegroundColor Cyan
'@
[System.IO.File]::WriteAllText((Join-Path $bkDir 'rollback.ps1'), $rollbackContent, (New-Object System.Text.UTF8Encoding $true))
Write-Host "`n备份完成！请同时建议在 Windows 中额外创建一个系统还原点。" -ForegroundColor Green
