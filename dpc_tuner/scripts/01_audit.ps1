<#
.SYNOPSIS
    fps-dpc-tuner — Generic Read-Only System & Latency Audit Script
.DESCRIPTION
    Collects Windows OS/build, CPU/GPU/RAM/BIOS baseline, Secure Boot/TPM/VBS/HVCI,
    bcdedit clock flags, kernel/graphics/mouse settings, live USB physical topology
    (flagging devices nested under Generic USB Hubs), PCI MSI & IRQ affinity policies,
    Ethernet adapter advanced properties, USB power-saving flags, audio endpoints,
    and common background/overlay/RGB processes, services, and scheduled tasks.
    Outputs a timestamped report into .\reports\ (never modifies system settings).
.PARAMETER OutputDir
    Directory for generated reports. Defaults to "<repo>\reports".
#>

[CmdletBinding()]
param(
    [string]$OutputDir
)

$ErrorActionPreference = 'SilentlyContinue'
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
$stamp = Get-Date -Format 'yyyyMMdd_HHmmss'
$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$repoRoot = Split-Path -Parent $scriptDir
if (-not $OutputDir) { $OutputDir = Join-Path $repoRoot 'reports' }
if (-not (Test-Path $OutputDir)) { New-Item -ItemType Directory -Path $OutputDir -Force | Out-Null }

$reportPath = Join-Path $OutputDir "audit_$stamp.txt"
$jsonPath   = Join-Path $OutputDir "audit_$stamp.json"

$lines = New-Object System.Collections.Generic.List[string]
function Add-Line([string]$text = '') {
    $lines.Add($text) | Out-Null
    Write-Host $text
}
function Add-Section([string]$title) {
    Add-Line ''
    Add-Line ('=' * 72)
    Add-Line "  $title"
    Add-Line ('=' * 72)
}

Add-Line "fps-dpc-tuner 只读体检报告 | 时间: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') | 管理员权限: $isAdmin"
if (-not $isAdmin) {
    Add-Line '[警告] 当前非管理员权限，bcdedit / Secure Boot / TPM / 部分电源属性可能无法读取。'
}

# 1. Hardware & OS baseline
Add-Section '1. 系统与硬件基线'
$winVer  = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion'
$biosReg = Get-ItemProperty 'HKLM:\HARDWARE\DESCRIPTION\System\BIOS'
$cpuReg  = Get-ItemProperty 'HKLM:\HARDWARE\DESCRIPTION\System\CentralProcessor\0'
$cpuCim  = Get-CimInstance Win32_Processor | Select-Object -First 1
Add-Line ("OS        : {0} | DisplayVersion={1} | Build={2}.{3}" -f $winVer.ProductName, $winVer.DisplayVersion, $winVer.CurrentBuildNumber, $winVer.UBR)
Add-Line ("主板      : {0} {1}" -f $biosReg.BaseBoardManufacturer, $biosReg.BaseBoardProduct)
Add-Line ("BIOS      : {0} ({1})" -f $biosReg.BIOSVersion, $biosReg.BIOSReleaseDate)
Add-Line ("CPU       : {0} | Cores={1} Logical={2}" -f $cpuReg.ProcessorNameString, $cpuCim.NumberOfCores, $cpuCim.NumberOfLogicalProcessors)

foreach ($g in (Get-CimInstance Win32_VideoController)) {
    Add-Line ("GPU       : {0} | 驱动={1} | 当前={2}x{3}@{4}Hz" -f $g.Name, $g.DriverVersion, $g.CurrentHorizontalResolution, $g.CurrentVerticalResolution, $g.CurrentRefreshRate)
}
foreach ($r in (Get-CimInstance Win32_PhysicalMemory)) {
    $gb = [math]::Round($r.Capacity / 1GB, 0)
    Add-Line ("内存条    : {0} | {1}GB | 标称={2} | 当前={3} MT/s | {4} {5}" -f $r.DeviceLocator, $gb, $r.Speed, $r.ConfiguredClockSpeed, $r.Manufacturer, ($r.PartNumber -replace '\s+$',''))
}

# 2. Secure Boot / TPM / VBS / HVCI
Add-Section '2. 安全启动 / TPM / VBS / HVCI'
$sb = try { Confirm-SecureBootUEFI } catch { "无法读取: $($_.Exception.Message)" }
Add-Line "Secure Boot : $sb"
$tpm = Get-Tpm
if ($tpm) {
    Add-Line ("TPM         : Present={0} | Ready={1} | Enabled={2} | Activated={3}" -f $tpm.TpmPresent, $tpm.TpmReady, $tpm.TpmEnabled, $tpm.TpmActivated)
}
$dg = Get-CimInstance -Namespace root\Microsoft\Windows\DeviceGuard -ClassName Win32_DeviceGuard
if ($dg) {
    $vbsMap = @{ 0 = '未开启'; 1 = '已启用但未运行'; 2 = '运行中' }
    $secMap = @{ 0 = 'None'; 1 = 'Credential Guard'; 2 = 'HVCI(内存完整性)'; 3 = 'System Guard'; 4 = 'SMM Firmware'; 5 = 'Kernel Shadow Stacks' }
    $running = ($dg.SecurityServicesRunning | ForEach-Object { if ($secMap.ContainsKey([int]$_)) { $secMap[[int]$_] } else { $_ } }) -join ', '
    Add-Line ("VBS 状态    : {0}" -f $vbsMap[[int]$dg.VirtualizationBasedSecurityStatus])
    Add-Line ("运行服务    : {0}" -f $running)
}
$hvciReg = Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\DeviceGuard\Scenarios\HypervisorEnforcedCodeIntegrity'
Add-Line ("HVCI 注册表 : Enabled=$($hvciReg.Enabled)")

# 3. bcdedit clock checks
Add-Section '3. bcdedit 引导与时钟检查（警惕 useplatformclock / disabledynamictick）'
if ($isAdmin) {
    $bcd = bcdedit /enum '{current}' 2>&1
    $hit = $false
    foreach ($line in $bcd) {
        if ($line -match 'useplatformclock|useplatformtick|disabledynamictick|tscsyncpolicy|hypervisorlaunchtype|nx\s|isolatedcontext|testsigning') {
            Add-Line "  [!] $line"
            $hit = $true
        }
    }
    if (-not $hit) { Add-Line '  [OK] 未发现强制时钟修改项。' }
} else {
    Add-Line '  [跳过] 需要管理员权限。'
}

# 4. Kernel / Graphics / Mouse / Power
Add-Section '4. 内核调度 / 图形管线 / 鼠标 / 电源计划'
$prio     = Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\PriorityControl'
$kernel   = Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\kernel'
$mouse    = Get-ItemProperty 'HKCU:\Control Panel\Mouse'
$mouclass = Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Services\mouclass\Parameters'
$gfx      = Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers'
$dwm      = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\Dwm'
$userGfx  = Get-ItemProperty 'HKCU:\Software\Microsoft\DirectX\UserGpuPreferences'
$gcfg     = Get-ItemProperty 'HKCU:\System\GameConfigStore'
$gdvr     = Get-ItemProperty 'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\GameDVR'
$gameBar  = Get-ItemProperty 'HKCU:\SOFTWARE\Microsoft\GameBar'

Add-Line ("Win32PrioritySeparation       : {0}" -f $prio.Win32PrioritySeparation)
Add-Line ("GlobalTimerResolutionRequests : {0} (空=未设置)" -f $kernel.GlobalTimerResolutionRequests)
Add-Line ("Mouse 1:1                     : Sensitivity={0} | Speed={1} | Thr1={2} | Thr2={3}" -f $mouse.MouseSensitivity, $mouse.MouseSpeed, $mouse.MouseThreshold1, $mouse.MouseThreshold2)
Add-Line ("MouseDataQueueSize            : {0} (空=默认 100)" -f $mouclass.MouseDataQueueSize)
Add-Line ("HAGS (HwSchMode)              : {0} (2=开启)" -f $gfx.HwSchMode)
Add-Line ("MPO (OverlayTestMode)         : {0} (空=MPO 开启, 5=禁用)" -f $dwm.OverlayTestMode)
Add-Line ("Windowed Game Optimizations   : {0}" -f $userGfx.DirectXUserGlobalSettings)
Add-Line ("GameDVR / GameBar             : GameDVR_Enabled={0} | AppCaptureEnabled={1} | UseNexusForGameBarEnabled={2}" -f $gcfg.GameDVR_Enabled, $gdvr.AppCaptureEnabled, $gameBar.UseNexusForGameBarEnabled)
Add-Line ("当前电源计划                  : $((powercfg /getactivescheme) -join ' ')")
$usbSusp  = powercfg /query SCHEME_CURRENT 2a737441-1930-4402-8d77-b2bebba308a3 48e6b7a6-50f5-4782-a5d4-53bb8f07e226 2>&1 | Select-String '当前交流电源设置索引|Current AC Power Setting Index'
$pcieAspm = powercfg /query SCHEME_CURRENT 501a4d13-42af-4429-9fd1-a8218c268e20 ee12f906-d277-404b-b6da-e5fa1a576df5 2>&1 | Select-String '当前交流电源设置索引|Current AC Power Setting Index'
if ($usbSusp)  { Add-Line ("USB 选择性暂停 (AC, 0=禁用)   : $($usbSusp.Line.Trim())") }
if ($pcieAspm) { Add-Line ("PCIe ASPM 链接节能 (AC, 0=关) : $($pcieAspm.Line.Trim())") }

# 5. Live USB physical topology
Add-Section '5. 实时 USB 物理拓扑（自动标出经过外部/板载 Hub 的设备）'
$usbPresent = Get-PnpDevice -PresentOnly | Where-Object { $_.InstanceId -match '^USB\\VID_' -and $_.Class -in @('USB','HIDClass','Mouse','Keyboard','MEDIA','AudioEndpoint') } | Sort-Object InstanceId
$usbResults = @()
foreach ($dev in $usbPresent) {
    if ($dev.InstanceId -match '&MI_') { continue }
    $locInfo = (Get-PnpDeviceProperty -InstanceId $dev.InstanceId -KeyName 'DEVPKEY_Device_LocationInfo').Data
    $parent  = (Get-PnpDeviceProperty -InstanceId $dev.InstanceId -KeyName 'DEVPKEY_Device_Parent').Data
    $isHub   = ($dev.FriendlyName -match 'Hub|集线器' -and $dev.InstanceId -notmatch 'ROOT_HUB')
    $underHub = ($parent -match '^USB\\VID_')
    $badge = if ($isHub) { '[HUB 本体]' } elseif ($underHub) { '[!! 经由 Hub]' } else { '[OK Root直连]' }
    Add-Line ("  {0,-14} {1} | {2} | Loc={3}" -f $badge, $dev.FriendlyName, $dev.InstanceId, $locInfo)
    $usbResults += [PSCustomObject]@{ Name = $dev.FriendlyName; InstanceId = $dev.InstanceId; Location = $locInfo; Parent = $parent; Status = $badge }
}

# 6. PCI MSI & Interrupt Affinity
Add-Section '6. PCI 硬件中断（MSI 与绑核策略）'
$pciKeys = Get-ChildItem 'HKLM:\SYSTEM\CurrentControlSet\Enum\PCI' -Recurse | Where-Object { $_.PSChildName -eq 'MessageSignaledInterruptProperties' }
$pciResults = @()
foreach ($k in $pciKeys) {
    $msi = Get-ItemProperty $k.PSPath
    $base = $k.PSPath -replace '\\MessageSignaledInterruptProperties$', ''
    $affPath = Join-Path $base 'Affinity Policy'
    $aff = if (Test-Path $affPath) { Get-ItemProperty $affPath } else { $null }
    $devPath = $base -replace '\\Device Parameters\\Interrupt Management$', ''
    $desc = ((Get-ItemProperty $devPath).DeviceDesc -replace '^.*;', '')
    if ($desc -match 'USB|NVIDIA|Radeon|AMD|Intel\(R\) Graphics|Ethernet|Realtek.*GbE|I225|I226|xHCI|High Definition Audio|NVM Express') {
        $assign = if ($aff -and $aff.AssignmentSetOverride) { ($aff.AssignmentSetOverride | ForEach-Object { '{0:X2}' -f $_ }) -join ' ' } else { '默认(未绑核)' }
        Add-Line ("  {0,-46} | MSI={1} Limit={2,-4} | Policy={3,-2} | Assign={4}" -f $desc, $msi.MSISupported, $msi.MessageNumberLimit, $aff.DevicePolicy, $assign)
        $pciResults += [PSCustomObject]@{ Device = $desc; MSI = $msi.MSISupported; Limit = $msi.MessageNumberLimit; Policy = $aff.DevicePolicy; Assign = $assign }
    }
}

# 7. Network Adapter Advanced Properties
Add-Section '7. 物理网卡高级属性'
foreach ($n in (Get-NetAdapter | Where-Object { $_.Status -eq 'Up' -or $_.InterfaceDescription -match 'Ethernet|I225|I226|Realtek.*Family' })) {
    Add-Line ("网卡: {0} | {1} | 状态={2} | 速率={3} | 驱动={4}" -f $n.Name, $n.InterfaceDescription, $n.Status, $n.LinkSpeed, $n.DriverVersion)
    foreach ($p in (Get-NetAdapterAdvancedProperty -Name $n.Name | Where-Object { $_.DisplayName -match 'Energy|EEE|节能|Green|Gigabit|Flow|流|Interrupt|中断|Power|节电|Speed|速度|Offload|卸载|RSS|Receive Side' })) {
        Add-Line ("    {0,-38} : {1}" -f $p.DisplayName, $p.DisplayValue)
    }
}

# 8. USB Power Saving flags
Add-Section '8. USB 设备“允许关闭以节能”检查'
$pwrSave = Get-CimInstance -Namespace root\wmi -ClassName MSPower_DeviceEnable | Where-Object { $_.Enable -eq $true -and $_.InstanceName -match '^USB\\' }
if ($pwrSave) {
    Add-Line ("  [!] 发现 $($pwrSave.Count) 个 USB 设备仍允许省电休眠：")
    $pwrSave | ForEach-Object { Add-Line ("      " + $_.InstanceName) }
} else {
    Add-Line '  [OK] 未发现开启省电休眠的 USB 设备（或无权读取）。'
}

# 9. Active Audio Endpoints & Drivers
Add-Section '9. 活跃音频端点与驱动'
foreach ($a in (Get-PnpDevice -PresentOnly -Class AudioEndpoint, MEDIA | Where-Object { $_.Status -eq 'OK' })) {
    Add-Line ("  [{0}] {1} | {2}" -f $a.Class, $a.FriendlyName, $a.InstanceId)
}

# 10. Notable Background Processes / Services / Tasks
Add-Section '10. 后台常见外设 / RGB / 覆盖层 / 监控进程与服务'
$pattern = 'Razer|Synapse|Chroma|THX|GameManager|Armoury|ASUS|Aura|Lightning|iCUE|L-Connect|G HUB|lghub|SteelSeries|Kingston|Patriot|Viper|NVIDIA|nvcontainer|NVDisplay|ShadowPlay|FrameView|Afterburner|RTSS|PresentMon|CapFrameX|Discord|Wallpaper|Overwolf|WeGame|RtkAudUService|Steam|Riot|vgtray|vgc|ACE'
Add-Line '--- 进程 ---'
foreach ($proc in (Get-Process | Where-Object { $_.ProcessName -match $pattern } | Sort-Object ProcessName)) {
    Add-Line ("  PID={0,-6} CPU={1,8:N1}s MEM={2,7:N1}MB  {3}" -f $proc.Id, $proc.CPU, ($proc.WorkingSet64 / 1MB), $proc.ProcessName)
}
Add-Line '--- 运行中服务 ---'
foreach ($svc in (Get-Service | Where-Object { $_.Status -eq 'Running' -and ($_.Name -match $pattern -or $_.DisplayName -match $pattern) } | Sort-Object Name)) {
    Add-Line ("  [{0}] {1} ({2})" -f $svc.StartType, $svc.Name, $svc.DisplayName)
}
Add-Line '--- 相关启用计划任务 ---'
foreach ($t in (Get-ScheduledTask | Where-Object { $_.State -ne 'Disabled' -and ($_.TaskName -match $pattern -or $_.TaskPath -match 'ASUS|Armoury|Razer|NVIDIA') })) {
    Add-Line ("  [{0}] {1}{2}" -f $t.State, $t.TaskPath, $t.TaskName)
}

# 11. Pagefile & Disk Health
Add-Section '11. 磁盘健康与页面文件'
foreach ($pf in (Get-CimInstance Win32_PageFileUsage)) {
    Add-Line ("  PageFile : {0} | Allocated={1}MB | Current={2}MB | Peak={3}MB" -f $pf.Name, $pf.AllocatedBaseSize, $pf.CurrentUsage, $pf.PeakUsage)
}
foreach ($d in (Get-PhysicalDisk)) {
    Add-Line ("  Disk     : {0} | {1} | {2} | Health={3} | {4}GB" -f $d.FriendlyName, $d.MediaType, $d.BusType, $d.HealthStatus, [math]::Round($d.Size / 1GB))
}

$lines | Set-Content -Path $reportPath -Encoding UTF8
[PSCustomObject]@{
    GeneratedAt = (Get-Date -Format 'o')
    IsAdmin     = $isAdmin
    OS          = "$($winVer.ProductName) $($winVer.DisplayVersion) ($($winVer.CurrentBuildNumber).$($winVer.UBR))"
    Motherboard = "$($biosReg.BaseBoardManufacturer) $($biosReg.BaseBoardProduct)"
    BIOS        = $biosReg.BIOSVersion
    CPU         = $cpuReg.ProcessorNameString
    USB         = $usbResults
    PCI         = $pciResults
} | ConvertTo-Json -Depth 5 | Set-Content -Path $jsonPath -Encoding UTF8

Write-Host "`n体检完成: $reportPath" -ForegroundColor Green
