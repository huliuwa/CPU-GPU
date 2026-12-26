<#
.SYNOPSIS
  One-click rollback script to restore pre-OC settings (MSI Afterburner, GPU power limit,
  Intel XTU, Process Lasso, Power Scheme, NVIDIA profile).
  Run as Administrator.
#>
param(
  [string]$BackupDir = 'c:\Users\Administrator\Desktop\Gemini\超频\backup_20261226'
)

$ErrorActionPreference = 'Continue'
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) {
  Write-Warning "Not running as Administrator. Re-launching elevated..."
  Start-Process powershell.exe -Verb RunAs -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`" -BackupDir `"$BackupDir`""
  exit
}

Write-Host "=== [1/6] Reset GPU Power Limit to 370W (Default) ===" -ForegroundColor Cyan
if (Get-Command nvidia-smi -ErrorAction SilentlyContinue) {
  nvidia-smi -pl 370
}

Write-Host "=== [2/6] Restore MSI Afterburner Profiles ===" -ForegroundColor Cyan
Get-Process -Name 'MSIAfterburner' -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
Start-Sleep -Seconds 2
if (Test-Path "$BackupDir\MSI_Afterburner_Profiles") {
  Copy-Item "$BackupDir\MSI_Afterburner_Profiles\*" 'D:\MSI Afterburner\Profiles\' -Recurse -Force
  Write-Host "Restored MSI Afterburner profiles."
}
# Remove startup tasks if created
schtasks /delete /tn "OC_Lab_Afterburner_Apply" /f 2>$null | Out-Null
schtasks /delete /tn "OC_Lab_ProcessLasso_Gov" /f 2>$null | Out-Null

Write-Host "=== [3/6] Reset Intel XTU to Defaults & Remove Startup Task ===" -ForegroundColor Cyan
schtasks /delete /tn "OC_Lab_XTU_Apply" /f 2>$null | Out-Null
$xtuCli = Get-ChildItem 'C:\Program Files (x86)\Intel\Intel(R) Extreme Tuning Utility','C:\Program Files\Intel\Intel(R) Extreme Tuning Utility' -Recurse -Filter 'XtuCLI.exe' -ErrorAction SilentlyContinue | Select-Object -First 1 -ExpandProperty FullName
if ($xtuCli) {
  & $xtuCli -t -default 2>&1 | Out-Host
  Write-Host "XTU reset command executed."
} else {
  Write-Host "XtuCLI.exe not found; skipping."
}

Write-Host "=== [4/6] Restore Process Lasso Configuration ===" -ForegroundColor Cyan
if (Test-Path "$BackupDir\ProcessLasso\prolasso.ini") {
  Get-Process -Name 'ProcessLasso','ProcessGovernor' -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
  Start-Sleep -Seconds 1
  Copy-Item "$BackupDir\ProcessLasso\prolasso.ini" 'C:\ProgramData\ProcessLasso\config\prolasso.ini' -Force
  Write-Host "Restored prolasso.ini."
}

Write-Host "=== [5/6] Restore Power Scheme ===" -ForegroundColor Cyan
if (Test-Path "$BackupDir\power_scheme_backup.pow") {
  powercfg /import "$BackupDir\power_scheme_backup.pow" 2>$null | Out-Host
}
if (Test-Path "$BackupDir\active_power_scheme.txt") {
  $line = Get-Content "$BackupDir\active_power_scheme.txt" -Raw
  if ($line -match '([0-9a-fA-F-]{36})') {
    powercfg /setactive $Matches[1]
    Write-Host "Activated original power scheme $($Matches[1])."
  }
}

Write-Host "=== [6/6] Restore NVIDIA Profile (if backup .nip exists) ===" -ForegroundColor Cyan
$nip = "$BackupDir\nvidia_driver_backup.nip"
$npi = 'D:\图吧工具箱\图吧工具箱202601\tools\显卡工具\nvidiaProfileInspector\nvidiaProfileInspector.exe'
if ((Test-Path $nip) -and (Test-Path $npi)) {
  Start-Process -FilePath $npi -ArgumentList "`"$nip`" -silent" -Wait
  Write-Host "Restored NVIDIA profile backup."
}

Write-Host "`nRollback complete! Please verify GPU/CPU clocks and reboot if needed." -ForegroundColor Green
Pause
