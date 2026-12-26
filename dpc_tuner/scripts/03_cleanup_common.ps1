<#
.SYNOPSIS
    fps-dpc-tuner — Profile-Driven Safe Cleanup Script (Fully Reversible)
.DESCRIPTION
    Disables USB "Allow the computer to turn off this device to save power" flags,
    and optionally disables residual services, virtual audio devices, or scheduled
    tasks specified in a JSON profile. Always generates rollback_cleanup.ps1.
.PARAMETER ProfilePath
    Optional JSON profile path (e.g. ..\profiles\my_pc_13600kf_z690.json).
    Without a profile, only disables USB selective power-saving flags.
#>

[CmdletBinding()]
param(
    [string]$ProfilePath
)

$ErrorActionPreference = 'Continue'
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) {
    Write-Error '请右键以“管理员身份”运行 PowerShell！'
    exit 1
}

$cfg = $null
if ($ProfilePath) {
    if (-not (Test-Path $ProfilePath)) { Write-Error "找不到配置文件: $ProfilePath"; exit 1 }
    $cfg = Get-Content -Path $ProfilePath -Raw -Encoding UTF8 | ConvertFrom-Json
    Write-Host "已加载配置方案: $($cfg.name)" -ForegroundColor Cyan
}

$stamp = Get-Date -Format 'yyyyMMdd_HHmmss'
$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$repoRoot = Split-Path -Parent $scriptDir
$bkDir = Join-Path $repoRoot "backups\cleanup_$stamp"
New-Item -ItemType Directory -Path $bkDir -Force | Out-Null

$rollback = New-Object System.Collections.Generic.List[string]
$rollback.Add('# 一键回滚 03_cleanup_common.ps1 的全部修改（须管理员身份运行）')
$rollback.Add('$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)')
$rollback.Add('if (-not $isAdmin) { Write-Error "请以管理员身份运行！"; exit 1 }')
$rollback.Add('$ans = Read-Host "输入 YES 确认回滚本次清理操作"')
$rollback.Add('if ($ans -ne "YES") { Write-Host "已取消。"; exit 0 }')

# 1. Disable USB device power saving
$doUsb = if ($cfg -and $null -ne $cfg.cleanup.disableUsbPowerSaving) { [bool]$cfg.cleanup.disableUsbPowerSaving } else { $true }
if ($doUsb) {
    Write-Host '[1/5] 关闭 USB 设备“允许关闭以节能”...' -ForegroundColor Yellow
    $usbDevs = Get-CimInstance -Namespace root\wmi -ClassName MSPower_DeviceEnable -ErrorAction SilentlyContinue |
        Where-Object { $_.Enable -eq $true -and $_.InstanceName -match '^USB\\' }
    $cnt = 0
    foreach ($d in $usbDevs) {
        try {
            $esc = $d.InstanceName -replace "'", "''"
            Set-CimInstance -InputObject $d -Property @{ Enable = $false } -ErrorAction Stop
            $rollback.Add("Get-CimInstance -Namespace root\wmi -ClassName MSPower_DeviceEnable | Where-Object { `$_.InstanceName -eq '$esc' } | Set-CimInstance -Property @{ Enable = `$true } -ErrorAction SilentlyContinue")
            Write-Host "  [已关闭] $($d.InstanceName)" -ForegroundColor Green
            $cnt++
        } catch {
            Write-Host "  [跳过] $($d.InstanceName)" -ForegroundColor DarkYellow
        }
    }
    if ($cnt -eq 0) { Write-Host '  [OK] 无开启省电的 USB 设备。' -ForegroundColor Green }
}

# 2. Disable residual services from profile
if ($cfg -and $cfg.cleanup.disableServices) {
    Write-Host "`n[2/5] 检查配置指定的残留服务..." -ForegroundColor Yellow
    foreach ($svcName in $cfg.cleanup.disableServices) {
        $s = Get-Service -Name $svcName -ErrorAction SilentlyContinue
        if ($s -and $s.StartType -ne 'Disabled') {
            $orig = $s.StartType
            Set-Service -Name $svcName -StartupType Disabled -ErrorAction SilentlyContinue
            Stop-Service -Name $svcName -Force -ErrorAction SilentlyContinue
            $rollback.Add("Set-Service -Name '$svcName' -StartupType $orig -ErrorAction SilentlyContinue")
            Write-Host "  [已禁用服务] $svcName (原: $orig)" -ForegroundColor Green
        }
    }
}

# 3. Disable PnP devices from profile (exact regex match + whitelist guard)
$whitelist = if ($cfg -and $cfg.whitelistKeywords) { ($cfg.whitelistKeywords | ForEach-Object { [regex]::Escape($_) }) -join '|' } else { '' }
if ($cfg -and $cfg.cleanup.disablePnpInstanceRegex) {
    Write-Host "`n[3/5] 检查配置指定的冗余 PnP/虚拟音频设备..." -ForegroundColor Yellow
    foreach ($rx in $cfg.cleanup.disablePnpInstanceRegex) {
        $devs = Get-PnpDevice -ErrorAction SilentlyContinue | Where-Object {
            $_.InstanceId -match $rx -and $_.Status -eq 'OK' -and (-not $whitelist -or $_.FriendlyName -notmatch $whitelist)
        }
        foreach ($d in $devs) {
            try {
                Disable-PnpDevice -InstanceId $d.InstanceId -Confirm:$false -ErrorAction Stop
                $idEsc = $d.InstanceId -replace "'", "''"
                $rollback.Add("Enable-PnpDevice -InstanceId '$idEsc' -Confirm:`$false -ErrorAction SilentlyContinue")
                Write-Host "  [已禁用设备] $($d.FriendlyName) ($($d.InstanceId))" -ForegroundColor Green
            } catch {
                Write-Host "  [跳过] $($d.FriendlyName): $($_.Exception.Message)" -ForegroundColor DarkYellow
            }
        }
    }
}

# 4. Disable scheduled tasks from profile
if ($cfg -and $cfg.cleanup.disableTaskLike) {
    Write-Host "`n[4/5] 检查配置指定的自更新/遥测计划任务..." -ForegroundColor Yellow
    foreach ($pat in $cfg.cleanup.disableTaskLike) {
        $tasks = Get-ScheduledTask -ErrorAction SilentlyContinue | Where-Object { $_.TaskName -like $pat -and $_.State -ne 'Disabled' }
        foreach ($t in $tasks) {
            try {
                Disable-ScheduledTask -TaskName $t.TaskName -TaskPath $t.TaskPath -ErrorAction Stop | Out-Null
                $tn = $t.TaskName -replace "'", "''"
                $tp = $t.TaskPath -replace "'", "''"
                $rollback.Add("Enable-ScheduledTask -TaskName '$tn' -TaskPath '$tp' -ErrorAction SilentlyContinue | Out-Null")
                Write-Host "  [已禁用任务] $($t.TaskPath)$($t.TaskName)" -ForegroundColor Green
            } catch {
                Write-Host "  [跳过] $($t.TaskName)" -ForegroundColor DarkYellow
            }
        }
    }
}

# 5. Disable low-level HID registry power management (EnhancedPowerManagementEnabled / AllowIdleIrpInD3)
if ($cfg -and $cfg.cleanup.disableHidEpmAndD3Regex) {
    Write-Host "`n[5/5] 关闭配置指定外设的底层 EPM / D3 休眠..." -ForegroundColor Yellow
    $rxJoin = ($cfg.cleanup.disableHidEpmAndD3Regex) -join '|'
    $usbEnum = Get-ChildItem 'HKLM:\SYSTEM\CurrentControlSet\Enum\USB' -Recurse -ErrorAction SilentlyContinue |
        Where-Object { $_.PSChildName -eq 'Device Parameters' }
    $fixed = 0
    foreach ($dp in $usbEnum) {
        $id = $dp.PSPath -replace '.*\\Enum\\USB\\','' -replace '\\Device Parameters$',''
        if ($id -match $rxJoin) {
            $p = Get-ItemProperty $dp.PSPath -ErrorAction SilentlyContinue
            $psLit = ($dp.PSPath -replace '^Microsoft\.PowerShell\.Core\\Registry::','') -replace '^HKEY_LOCAL_MACHINE\\','HKLM:\'
            $esc = $psLit -replace "'", "''"
            $changed = $false
            if ($null -ne $p.EnhancedPowerManagementEnabled -and $p.EnhancedPowerManagementEnabled -ne 0) {
                $rollback.Add("Set-ItemProperty -Path '$esc' -Name 'EnhancedPowerManagementEnabled' -Type DWord -Value $($p.EnhancedPowerManagementEnabled) -ErrorAction SilentlyContinue")
                Set-ItemProperty -Path $dp.PSPath -Name 'EnhancedPowerManagementEnabled' -Type DWord -Value 0
                $changed = $true
            }
            if ($null -ne $p.AllowIdleIrpInD3 -and $p.AllowIdleIrpInD3 -ne 0) {
                $rollback.Add("Set-ItemProperty -Path '$esc' -Name 'AllowIdleIrpInD3' -Type DWord -Value $($p.AllowIdleIrpInD3) -ErrorAction SilentlyContinue")
                Set-ItemProperty -Path $dp.PSPath -Name 'AllowIdleIrpInD3' -Type DWord -Value 0
                $changed = $true
            }
            if ($changed) { Write-Host "  [已关闭 EPM/D3] $id" -ForegroundColor Green; $fixed++ }
        }
    }
    Write-Host "  [OK] 共处理 $fixed 个外设接口。" -ForegroundColor Green
}

$rollback.Add('Write-Host "回滚完成，请重启电脑！" -ForegroundColor Green')
$rbPath = Join-Path $bkDir 'rollback_cleanup.ps1'
[System.IO.File]::WriteAllText($rbPath, ($rollback -join "`r`n"), (New-Object System.Text.UTF8Encoding $true))
Write-Host "`n清理完成！回滚脚本: $rbPath" -ForegroundColor Green
