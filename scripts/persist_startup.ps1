$ErrorActionPreference = 'Stop'
$log = 'D:\OC_Lab\logs\phase6_persist.log'
Start-Transcript -Path $log -Force | Out-Null

# 1. Update Afterburner cfg StartMinimized=1
$abCfgPath = 'D:\MSI Afterburner\Profiles\MSIAfterburner.cfg'
$abTxt = Get-Content $abCfgPath -Raw
$abTxt = $abTxt -replace 'StartMinimized=\d+', 'StartMinimized=1'
[System.IO.File]::WriteAllText($abCfgPath, $abTxt, [System.Text.Encoding]::ASCII)

# 2. Register clean scheduled tasks (AtLogOn, Highest privileges, 5s delay)
$trigger = New-ScheduledTaskTrigger -AtLogOn
$trigger.Delay = 'PT5S'
$principal = New-ScheduledTaskPrincipal -UserId $env:USERNAME -RunLevel Highest -LogonType Interactive
$settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit (New-TimeSpan -Hours 0)

$actAB = New-ScheduledTaskAction -Execute 'D:\MSI Afterburner\MSIAfterburner.exe' -Argument '-Profile3' -WorkingDirectory 'D:\MSI Afterburner'
Register-ScheduledTask -TaskName 'OC_Lab_Afterburner_Apply' -Action $actAB -Trigger $trigger -Principal $principal -Settings $settings -Force | Out-Null
Write-Host "Registered OC_Lab_Afterburner_Apply"

$pgExe = 'D:\Process Lasso\ProcessGovernor.exe'
if (Test-Path $pgExe) {
  $actPG = New-ScheduledTaskAction -Execute $pgExe -Argument '/silent' -WorkingDirectory 'D:\Process Lasso'
  Register-ScheduledTask -TaskName 'OC_Lab_ProcessLasso_Gov' -Action $actPG -Trigger $trigger -Principal $principal -Settings $settings -Force | Out-Null
  Write-Host "Registered OC_Lab_ProcessLasso_Gov"
}

# 3. Start Afterburner with Profile3 and ProcessGovernor live now
Get-Process -Name 'MSIAfterburner' -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
Start-Sleep -Seconds 2
$psi = New-Object System.Diagnostics.ProcessStartInfo
$psi.FileName = 'D:\MSI Afterburner\MSIAfterburner.exe'
$psi.Arguments = '-Profile3'
$psi.WindowStyle = [System.Diagnostics.ProcessWindowStyle]::Minimized
[System.Diagnostics.Process]::Start($psi) | Out-Null

if ((Test-Path $pgExe) -and -not (Get-Process -Name 'ProcessGovernor' -ErrorAction SilentlyContinue)) {
  $psi2 = New-Object System.Diagnostics.ProcessStartInfo
  $psi2.FileName = $pgExe
  $psi2.Arguments = '/silent'
  $psi2.WindowStyle = [System.Diagnostics.ProcessWindowStyle]::Hidden
  [System.Diagnostics.Process]::Start($psi2) | Out-Null
}
Start-Sleep -Seconds 3

Stop-Transcript | Out-Null
