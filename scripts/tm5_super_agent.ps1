$ErrorActionPreference = 'Continue'
$tm5Dir = 'D:\OC_Lab\tm5_super'
$liveFile = 'D:\OC_Lab\logs\tm5_live_status.txt'
$stopFlag = 'D:\OC_Lab\tm5_super\stop.flag'
$logTxt = Join-Path $tm5Dir 'Log.txt'

Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
using System.Text;
public class WinScraper {
    public delegate bool EnumChildProc(IntPtr hwnd, IntPtr lParam);
    [DllImport("user32.dll")] public static extern bool EnumChildWindows(IntPtr hWndParent, EnumChildProc lpEnumFunc, IntPtr lParam);
    [DllImport("user32.dll")] public static extern bool EnumThreadWindows(uint dwThreadId, EnumChildProc lpEnumFunc, IntPtr lParam);
    [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern int GetWindowText(IntPtr hWnd, StringBuilder lpString, int nMaxCount);
    [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern IntPtr SendMessage(IntPtr hWnd, uint Msg, IntPtr wParam, StringBuilder lParam);
    const uint WM_GETTEXT = 0x000D;
    public static string DumpProcWindows(int pid) {
        var sb = new StringBuilder();
        var proc = System.Diagnostics.Process.GetProcessById(pid);
        foreach (System.Diagnostics.ProcessThread t in proc.Threads) {
            EnumThreadWindows((uint)t.Id, (hwnd, l) => {
                var tsb = new StringBuilder(256);
                GetWindowText(hwnd, tsb, 256);
                if (tsb.Length > 0) sb.AppendLine("WIN: " + tsb.ToString());
                EnumChildWindows(hwnd, (chw, l2) => {
                    var csb = new StringBuilder(2048);
                    SendMessage(chw, WM_GETTEXT, (IntPtr)2048, csb);
                    string s = csb.ToString().Trim();
                    if (s.Length > 0) sb.AppendLine("CTRL: " + s.Replace("\r"," ").Replace("\n"," | "));
                    return true;
                }, IntPtr.Zero);
                return true;
            }, IntPtr.Zero);
        }
        return sb.ToString();
    }
}
'@

$p = Start-Process -FilePath (Join-Path $tm5Dir 'TM5.exe') -WorkingDirectory $tm5Dir -PassThru
$p.Id | Set-Content (Join-Path $tm5Dir 'tm5.pid') -Encoding ASCII
$t0 = Get-Date

while (((Get-Date) - $t0).TotalSeconds -lt 2520) {
  Start-Sleep -Seconds 25
  if (Test-Path $stopFlag) { break }
  $alive = -not $p.HasExited
  $ui = ''
  if ($alive) {
    try { $ui = [WinScraper]::DumpProcWindows($p.Id) } catch { $ui = "SCRAPE_ERR: $($_.Exception.Message)" }
  }
  $rawLog = if (Test-Path $logTxt) { (Get-Content $logTxt -Raw -ErrorAction SilentlyContinue) } else { '' }
  $stamp = Get-Date -Format 'HH:mm:ss'
  $out = "STAMP=$stamp`r`nPID=$($p.Id)`r`nALIVE=$alive`r`n---UI---`r`n$ui`r`n---LOG---`r`n$rawLog"
  Set-Content -Path $liveFile -Value $out -Encoding UTF8
  if (-not $alive) { break }
}

if (-not $p.HasExited) {
  Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue
}
Start-Sleep -Seconds 1
Get-Process -Name 'TM5' -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
$rawFinal = if (Test-Path $logTxt) { (Get-Content $logTxt -Raw -ErrorAction SilentlyContinue) } else { '' }
Set-Content -Path $liveFile -Value ("FINISHED=True`r`nSTAMP=$(Get-Date -Format 'HH:mm:ss')`r`nALIVE=False`r`n---LOG---`r`n$rawFinal") -Encoding UTF8
