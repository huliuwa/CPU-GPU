<#
.SYNOPSIS
  Applies MSI Afterburner Profile3 (RTX 3080 900mV @ 1965MHz flat curve + Mem +800MHz, PL=100%)
  then exits MSIAfterburner & RTSS cleanly so zero background OC app stays resident.
  Hardware VBIOS handles fan control automatically.
#>
$ErrorActionPreference = 'Continue'
$abExe = 'D:\MSI Afterburner\MSIAfterburner.exe'
$log = 'D:\OC_Lab\logs\apply_gpu_once.log'

# Stop any stale instance first
Get-Process -Name 'MSIAfterburner','RTSS','RTSSHooksLoader64' -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
Start-Sleep -Seconds 1

# Launch Afterburner minimized to write Profile3 (VF curve + Mem offset + Power Limit) into driver
$psi = New-Object System.Diagnostics.ProcessStartInfo
$psi.FileName = $abExe
$psi.Arguments = '-Profile3'
$psi.WorkingDirectory = 'D:\MSI Afterburner'
$psi.WindowStyle = [System.Diagnostics.ProcessWindowStyle]::Minimized
$proc = [System.Diagnostics.Process]::Start($psi)

# Wait for NVAPI apply (8s is plenty after logon)
Start-Sleep -Seconds 8

# Close Afterburner and RTSS cleanly — VF curve & Mem offset remain active in the driver until reboot!
Get-Process -Name 'MSIAfterburner','RTSS','RTSSHooksLoader64','EncoderServer','EncoderServer64' -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
"[$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')] Applied Profile3 and exited MSIAfterburner/RTSS." | Add-Content -Path $log -Encoding UTF8
