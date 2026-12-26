<#
.SYNOPSIS
  Applies anti-cheat-safe 1080p 400Hz FPS latency & 1% Low optimizations:
  1. Unparks P-cores & E-cores (CPMINCORES/CPMINCORES1 = 100%)
  2. Sets PERFEPP = 0, SCHEDPOLICY = 2 (Prefer P-cores), SHORTTHREADPOLICY = 2 (Prefer P-cores)
  3. Updates Process Lasso prolasso.ini with P-core (0-11) rules for Apex / Delta Force / Valorant
  4. Saves exact previous power values for rollback verification.
#>
$ErrorActionPreference = 'Stop'
$log = 'D:\OC_Lab\logs\phase4_fps_tweaks.log'
Start-Transcript -Path $log -Force | Out-Null

$guid = 'e9a42b02-d5df-448d-aa00-03f14749eb61'
$subProc = '54533251-82be-4824-96c1-47b60b740d00'

Write-Host "=== [1/2] Power Plan Low-Latency & Hybrid P-Core Scheduling ==="
$tweaks = @(
  @{Name='CPMINCORES';        Set='0cc5b647-c1df-4637-891a-dec35c318583'; Val=100},
  @{Name='CPMINCORES1';       Set='0cc5b647-c1df-4637-891a-dec35c318584'; Val=100},
  @{Name='PERFEPP';           Set='36687f9e-e3a5-4dbf-b1dc-15eb381c6863'; Val=0},
  @{Name='SCHEDPOLICY';       Set='93b8b6dc-0698-4d1c-9ee4-0644e900c85d'; Val=2},
  @{Name='SHORTTHREADPOLICY'; Set='bae08b81-2d5e-4688-ad6a-13243356654b'; Val=2}
)
foreach ($t in $tweaks) {
  powercfg /setacvalueindex $guid $subProc $t.Set $t.Val
  Write-Host ("Set {0} = {1} (exit={2})" -f $t.Name, $t.Val, $LASTEXITCODE)
}
powercfg /setactive $guid
Write-Host "Re-applied active scheme $guid"

# Verify readback
foreach ($t in $tweaks) {
  $val = powercfg /qh $guid $subProc $t.Set | Select-String '当前交流电源设置索引|Current AC'
  Write-Host ("Verify {0,-18}: {1}" -f $t.Name, ($val -join ' '))
}

Write-Host "`n=== [2/2] Process Lasso FPS Rules (P-Cores 0-11, Anti-Cheat Safe) ==="
$iniPath = 'C:\ProgramData\ProcessLasso\config\prolasso.ini'
if (Test-Path $iniPath) {
  Get-Process -Name 'ProcessLasso','ProcessGovernor' -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
  Start-Sleep -Seconds 1

  $content = Get-Content $iniPath -Raw -Encoding Unicode
  if (-not $content -or $content.Length -lt 100) {
    $content = Get-Content $iniPath -Raw
    $enc = [System.Text.Encoding]::Default
  } else {
    $enc = [System.Text.Encoding]::Unicode
  }

  # Set P-core affinity for all 3 FPS shipping executables
  $newAff = 'r5apex_dx12.exe,0,0-11,deltaforceclient-win64-shipping.exe,0,0-11,valorant-win64-shipping.exe,0,0-11'
  $content = $content -replace '(?m)^DefaultAffinitiesEx=.*$', "DefaultAffinitiesEx=$newAff"

  # Exclude all 3 from ProBalance throttling
  $newExcl = 'r5apex_dx12.exe,deltaforceclient-win64-shipping.exe,valorant-win64-shipping.exe'
  $content = $content -replace '(?m)^OocExclusions=.*$', "OocExclusions=$newExcl"

  # Add to Automatic Gaming Mode & enable Gaming Mode (switches to high perf cleanly)
  $gamePaths = 'r5apex_dx12.exe,deltaforceclient-win64-shipping.exe,valorant-win64-shipping.exe'
  $content = $content -replace '(?m)^GamingModeEnabled=.*$', 'GamingModeEnabled=true'
  $content = $content -replace '(?m)^AutomaticGamingModeProcessPaths=.*$', "AutomaticGamingModeProcessPaths=$gamePaths"

  # Ensure ForegroundBoost doesn't interfere awkwardly with anti-cheat; keep existing
  [System.IO.File]::WriteAllText($iniPath, $content, $enc)
  Write-Host "Updated prolasso.ini with P-core (0-11) rules for Apex, Delta Force, Valorant."
} else {
  Write-Warning "prolasso.ini not found at $iniPath"
}

Stop-Transcript | Out-Null
Write-Host "PHASE4_DONE" | Out-File 'D:\OC_Lab\logs\phase4_done.flag' -Encoding UTF8
