<#
.SYNOPSIS
    fps-dpc-tuner — Win32PrioritySeparation Instant Switcher (No Reboot Required)
.DESCRIPTION
    Switches between the main effective scheduling profiles:
      24 (eq. 26) : 36:36 Long + Fixed   — lowest context-switch overhead, rock-solid 1% Low
      22          : 36:12 Long + Var 3:1 — balanced throughput and background headroom
      40          : 18:18 Short + Fixed  — crisp feel, 1:1 symmetric slices
      20          : 12:12 Long + Var 1:1 — light symmetric baseline
      2           : Windows client default
.EXAMPLE
    .\scripts\05_win32_priority.ps1 -Value 40
#>

[CmdletBinding()]
param(
    [ValidateSet(2, 20, 22, 24, 40)]
    [int]$Value = 0
)

$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) {
    Write-Error '请右键以“管理员身份”运行 PowerShell！'
    exit 1
}

$path = 'HKLM:\SYSTEM\CurrentControlSet\Control\PriorityControl'
$cur = (Get-ItemProperty -Path $path -Name 'Win32PrioritySeparation').Win32PrioritySeparation

$desc = @{
    24 = '36:36 长+固定（与 26 完全等效）| 切换最少、1% Low 稳、多后台防卡顿'
    22 = '36:12 长+可变 3:1              | 均衡拉枪实感与顺滑'
    40 = '18:18 短+固定                  | 起手略脆、1:1 丝滑（作者当前实测档）'
    20 = '12:12 长+可变 1:1              | 轻快对照档'
    2  = 'Windows 默认                   | 回退基准'
}

Write-Host "当前 Win32PrioritySeparation = $cur" -ForegroundColor Cyan
if ($Value -eq 0) {
    Write-Host "`n可选档位：" -ForegroundColor Yellow
    foreach ($k in @(24, 22, 40, 20, 2)) {
        $mark = if ($cur -eq $k) { ' [当前]' } else { '' }
        Write-Host ("  {0,2} : {1}{2}" -f $k, $desc[$k], $mark)
    }
    $in = Read-Host "`n输入十进制数值（24 / 22 / 40 / 20 / 2，直接回车退出）"
    if (-not $in) { exit 0 }
    if ($in -notin @('2','20','22','24','40')) {
        Write-Error "无效输入: $in（注: 26 与 24 完全等效，请直接选 24）"
        exit 1
    }
    $Value = [int]$in
}

Set-ItemProperty -Path $path -Name 'Win32PrioritySeparation' -Type DWord -Value $Value
$after = (Get-ItemProperty -Path $path -Name 'Win32PrioritySeparation').Win32PrioritySeparation
Write-Host "`n[OK] 已切换为 $after — $($desc[$after])（立即生效，无需重启）" -ForegroundColor Green
