$ErrorActionPreference = 'Continue'
$log = 'D:\OC_Lab\logs\phase1_install.log'
Start-Transcript -Path $log -Force | Out-Null

$bk = 'c:\Users\Administrator\Desktop\Gemini\超频\backup_20261226'

Write-Host "=== [1/4] Complete Power Scheme Export (Admin) ==="
$guid = 'e9a42b02-d5df-448d-aa00-03f14749eb61'
powercfg /export "$bk\power_scheme_backup.pow" $guid
Write-Host "powercfg export exit: $LASTEXITCODE"

Write-Host "=== [2/4] Check Core Parking Hidden Setting ==="
powercfg /q $guid 54533251-82be-4824-96c1-47b60b740d00 0cc5b647-c1df-4637-891a-dec35c318583 | Out-Host

Write-Host "=== [3/4] Install Intel XTU & Cinebench R23 via winget ==="
winget install --id Intel.IntelExtremeTuningUtility --exact --silent --accept-package-agreements --accept-source-agreements
Write-Host "XTU install exit: $LASTEXITCODE"
winget install --id Maxon.CinebenchR23 --exact --silent --accept-package-agreements --accept-source-agreements
Write-Host "Cinebench R23 install exit: $LASTEXITCODE"

Write-Host "=== [4/4] Locate XtuCLI.exe & Dump Baseline ==="
$xtuCli = Get-ChildItem 'C:\Program Files (x86)\Intel','C:\Program Files\Intel' -Recurse -Filter 'XtuCLI.exe' -ErrorAction SilentlyContinue | Select-Object -First 1 -ExpandProperty FullName
if ($xtuCli) {
  Write-Host "Found XtuCLI: $xtuCli"
  & $xtuCli -h 2>&1 | Out-File 'D:\OC_Lab\logs\xtu_help.txt' -Encoding UTF8
  & $xtuCli -i all 2>&1 | Out-File "$bk\xtu_baseline.txt" -Encoding UTF8
  Copy-Item "$bk\xtu_baseline.txt" 'D:\OC_Lab\logs\xtu_baseline.txt' -Force
} else {
  Write-Host "XtuCLI.exe NOT FOUND after install!"
}

$cb = Get-ChildItem 'C:\Program Files','C:\Program Files (x86)',"$env:LOCALAPPDATA\Microsoft\WinGet" -Recurse -Filter 'Cinebench.exe' -ErrorAction SilentlyContinue | Select-Object -First 1 -ExpandProperty FullName
Write-Host "Cinebench exe: $cb"

Stop-Transcript | Out-Null
Write-Host "PHASE1_DONE" | Out-File 'D:\OC_Lab\logs\phase1_done.flag' -Encoding UTF8
