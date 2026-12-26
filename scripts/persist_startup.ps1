$ErrorActionPreference = 'Stop'
$log = 'D:\OC_Lab\logs\phase6_persist_once.log'
Start-Transcript -Path $log -Force | Out-Null

# Switch Profile3 & Startup to native VBIOS auto-fan control (FanMode=/FanSpeed= empty)
# so closing Afterburner never leaves fans locked at fixed 30%!
$cfg = 'D:\MSI Afterburner\Profiles\VEN_10DE&DEV_2216&SUBSYS_38971462&REV_A1&BUS_1&DEV_0&FN_0.cfg'
$lines = Get-Content $cfg
$out = New-Object System.Collections.Generic.List[string]
$curSec = ''
foreach ($l in $lines) {
  if ($l -match '^\[(.+)\]$') { $curSec = $Matches[1] }
  if (($curSec -eq 'Startup' -or $curSec -eq 'Profile3') -and $l -match '^(FanMode|FanSpeed)=') {
    $out.Add("$($Matches[1])=")
  } else {
    $out.Add($l)
  }
}
[System.IO.File]::WriteAllLines($cfg, $out, [System.Text.Encoding]::ASCII)

# Ensure MSIAfterburner.cfg does not leave SwAutoFanControl overriding VBIOS after exit
$abCfgPath = 'D:\MSI Afterburner\Profiles\MSIAfterburner.cfg'
$abTxt = Get-Content $abCfgPath -Raw
$abTxt = $abTxt -replace 'StartMinimized=\d+', 'StartMinimized=1'
$abTxt = $abTxt -replace 'SwAutoFanControl=\d+', 'SwAutoFanControl=0'
[System.IO.File]::WriteAllText($abCfgPath, $abTxt, [System.Text.Encoding]::ASCII)

# Update scheduled task OC_Lab_Afterburner_Apply to run apply_gpu_once.ps1 (apply & exit!)
$trigger = New-ScheduledTaskTrigger -AtLogOn
$trigger.Delay = 'PT5S'
$principal = New-ScheduledTaskPrincipal -UserId $env:USERNAME -RunLevel Highest -LogonType Interactive
$settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit (New-TimeSpan -Minutes 2)
$action = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument '-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File "c:\Users\Administrator\Desktop\Gemini\超频\scripts\apply_gpu_once.ps1"'
Register-ScheduledTask -TaskName 'OC_Lab_Afterburner_Apply' -Action $action -Trigger $trigger -Principal $principal -Settings $settings -Force | Out-Null

# Execute right now to apply & exit cleanly!
& 'c:\Users\Administrator\Desktop\Gemini\超频\scripts\apply_gpu_once.ps1'

Stop-Transcript | Out-Null
