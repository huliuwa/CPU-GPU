$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing

$outDir = 'c:\Users\Administrator\Desktop\Gemini\超频\docs\charts'
New-Item -ItemType Directory -Force -Path $outDir | Out-Null

# Palette (modern dark engineering theme)
$cBg      = [System.Drawing.Color]::FromArgb(255, 13, 17, 23)
$cCard    = [System.Drawing.Color]::FromArgb(255, 22, 27, 34)
$cBorder  = [System.Drawing.Color]::FromArgb(255, 48, 54, 61)
$cText    = [System.Drawing.Color]::FromArgb(255, 230, 237, 243)
$cMuted   = [System.Drawing.Color]::FromArgb(255, 139, 148, 158)
$cBlue    = [System.Drawing.Color]::FromArgb(255, 88, 166, 255)
$cGreen   = [System.Drawing.Color]::FromArgb(255, 63, 185, 80)
$cAmber   = [System.Drawing.Color]::FromArgb(255, 210, 153, 34)
$cRed     = [System.Drawing.Color]::FromArgb(255, 248, 81, 73)
$cPurple  = [System.Drawing.Color]::FromArgb(255, 163, 113, 247)
$cCyan    = [System.Drawing.Color]::FromArgb(255, 57, 197, 207)

function New-Canvas([int]$w, [int]$h) {
  $bmp = New-Object System.Drawing.Bitmap($w, $h)
  $g = [System.Drawing.Graphics]::FromImage($bmp)
  $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
  $g.TextRenderingHint = [System.Drawing.Text.TextRenderingHint]::ClearTypeGridFit
  $g.Clear($cBg)
  return @{ Bmp = $bmp; G = $g }
}

function Draw-RoundRect($g, $x, $y, $w, $h, $r, $fillColor, $borderColor) {
  $path = New-Object System.Drawing.Drawing2D.GraphicsPath
  $d = $r * 2
  $path.AddArc($x, $y, $d, $d, 180, 90)
  $path.AddArc($x + $w - $d, $y, $d, $d, 270, 90)
  $path.AddArc($x + $w - $d, $y + $h - $d, $d, $d, 0, 90)
  $path.AddArc($x, $y + $h - $d, $d, $d, 90, 90)
  $path.CloseFigure()
  if ($fillColor) {
    $br = New-Object System.Drawing.SolidBrush($fillColor)
    $g.FillPath($br, $path); $br.Dispose()
  }
  if ($borderColor) {
    $pen = New-Object System.Drawing.Pen($borderColor, 1.5)
    $g.DrawPath($pen, $path); $pen.Dispose()
  }
  $path.Dispose()
}

function Font([string]$name, [float]$size, [bool]$bold=$false) {
  $style = if ($bold) { [System.Drawing.FontStyle]::Bold } else { [System.Drawing.FontStyle]::Regular }
  return New-Object System.Drawing.Font($name, $size, $style)
}

function Draw-Text($g, [string]$text, $font, $color, [float]$x, [float]$y, [string]$align='left') {
  $br = New-Object System.Drawing.SolidBrush($color)
  $sf = New-Object System.Drawing.StringFormat
  if ($align -eq 'center') { $sf.Alignment = [System.Drawing.StringAlignment]::Center }
  elseif ($align -eq 'right') { $sf.Alignment = [System.Drawing.StringAlignment]::Far }
  $g.DrawString($text, $font, $br, [float]$x, [float]$y, $sf)
  $br.Dispose(); $sf.Dispose()
}

$fTitle  = Font 'Microsoft YaHei UI' 22 $true
$fSub    = Font 'Microsoft YaHei UI' 11 $false
$fCardT  = Font 'Microsoft YaHei UI' 14 $true
$fLabel  = Font 'Microsoft YaHei UI' 10.5 $false
$fSmall  = Font 'Microsoft YaHei UI' 9.5 $false
$fVal    = Font 'Segoe UI' 10.5 $true
$fBig    = Font 'Segoe UI' 24 $true
$fBigLbl = Font 'Microsoft YaHei UI' 10 $false

# ==============================================================================
# CHART 1: RTX 3080 Tuning Comparison & GDDR6X ECC Error Cliff
# ==============================================================================
$cv = New-Canvas 1600 860
$g = $cv.G
Draw-Text $g 'RTX 3080 10G 调优对比与 GDDR6X 显存纠错悬崖实测' $fTitle $cText 48 30
Draw-Text $g '微星 RTX 3080 10G (0x38971462) | 艾湃电竞 GTR-750W 封顶 370W | 零小飞机/RTSS 后台原生温控' $fSub $cMuted 48 72

# Left Card: Power & Core Temp & Core Clock comparison across Stock vs final_a vs Plan A
Draw-RoundRect $g 48 116 740 696 14 $cCard $cBorder
Draw-Text $g '三种配置实测对比（FurMark 2 VK 1080p）' $fCardT $cText 76 140

$groups = @(
  @{ Name='满载功耗 (W)'; Max=420; Vals=@(368, 336, 359); Unit='W' },
  @{ Name='GPU 核心温度 (°C)'; Max=80; Vals=@(64, 59, 62); Unit='°C' },
  @{ Name='均帧 (FPS)'; Max=170; Vals=@(145, 146, 148); Unit='' },
  @{ Name='核心稳态 (MHz)'; Max=2100; Vals=@(1906, 1950, 1928); Unit='' }
)
$seriesColors = @($cMuted, $cAmber, $cGreen)
$seriesNames  = @('出厂默频 (1906MHz / +0)', '旧 final_a (900mV +800 · 闪退)', '方案 A (950mV +400 · 稳跑)')

# Legend
$lx = 76
for ($s=0; $s -lt 3; $s++) {
  $br = New-Object System.Drawing.SolidBrush($seriesColors[$s])
  $g.FillRectangle($br, $lx, 182, 14, 14); $br.Dispose()
  Draw-Text $g $seriesNames[$s] $fSmall $cText ($lx + 20) 179
  $lx += $(if ($s -eq 0) { 205 } elseif ($s -eq 1) { 245 } else { 200 })
}

$gy = 230
foreach ($grp in $groups) {
  Draw-Text $g $grp.Name $fLabel $cText 76 $gy
  $by = $gy + 28
  for ($s=0; $s -lt 3; $s++) {
    $v = $grp.Vals[$s]
    $bw = [int](($v / $grp.Max) * 530)
    $br = New-Object System.Drawing.SolidBrush($seriesColors[$s])
    $g.FillRectangle($br, 76, $by + $s*24, $bw, 17); $br.Dispose()
    Draw-Text $g ("{0}{1}" -f $v, $grp.Unit) $fVal $cText (76 + $bw + 10) ($by + $s*24 - 2)
  }
  $gy += 132
}

# Bottom note inside left card
Draw-RoundRect $g 74 756 688 38 8 ([System.Drawing.Color]::FromArgb(40, 63, 185, 80)) $cGreen
Draw-Text $g '√ 方案 A 在 950mV 处仅温和拉升 +60MHz（默认 1890→1950MHz），消除 DX12 烟雾瞬态掉驱动！' $fSmall $cGreen 92 766

# Right Card: GDDR6X VRAM Sweep & ECC Cliff
Draw-RoundRect $g 812 116 740 696 14 $cCard $cBorder
Draw-Text $g 'GDDR6X 显存超频扫频（45s FurMark 2 分数）' $fCardT $cText 840 140
Draw-Text $g '锁定 +400MHz（方案 A），距 +1200MHz 纠错悬崖留足 800MHz 安全余量' $fSmall $cMuted 840 168

$memPts = @(
  @{ L='+0`n(19.0G)'; S=6627; C=$cBlue; Note='默认' },
  @{ L='+400`n(19.8G)'; S=6571; C=$cGreen; Note='方案A √' },
  @{ L='+700`n(20.4G)'; S=6624; C=$cCyan; Note='稳定' },
  @{ L='+1000`n(21.0G)'; S=6646; C=$cAmber; Note='峰值' },
  @{ L='+1200`n(21.4G)'; S=3613; C=$cRed; Note='ECC 暴跌!' }
)
$baseY = 670
$chartH = 420
$maxS = 7500
# Grid lines
$gridPen = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(60, 139, 148, 158), 1)
foreach ($gv in @(0, 2000, 4000, 6000, 7500)) {
  $py = $baseY - [int](($gv / $maxS) * $chartH)
  $g.DrawLine($gridPen, 900, $py, 1510, $py)
  Draw-Text $g "$gv" $fSmall $cMuted 892 ($py - 8) 'right'
}
$gridPen.Dispose()

for ($i=0; $i -lt $memPts.Count; $i++) {
  $pt = $memPts[$i]
  $px = 935 + $i * 116
  $bh = [int](($pt.S / $maxS) * $chartH)
  $br = New-Object System.Drawing.SolidBrush($pt.C)
  $g.FillRectangle($br, $px, ($baseY - $bh), 72, $bh); $br.Dispose()
  Draw-Text $g "$($pt.S)" $fVal $cText ($px + 36) ($baseY - $bh - 24) 'center'
  Draw-Text $g $pt.Note $fSmall $pt.C ($px + 36) ($baseY - $bh - 46) 'center'
  $lbl = $pt.L -replace '`n', "`n"
  Draw-Text $g $lbl $fSmall $cMuted ($px + 36) ($baseY + 12) 'center'
}

Draw-RoundRect $g 840 756 684 38 8 ([System.Drawing.Color]::FromArgb(40, 248, 81, 73)) $cRed
Draw-Text $g '[注意] +1200MHz 虽无蓝屏/无 TDR，但触发 GDDR6X 重传纠错导致性能暴跌 46%（6646→3613）！' $fSmall $cRed 856 766

Draw-Text $g 'github.com/huliuwa/CPU-GPU  |  实测数据来源: results/gpu_sweep_summary.txt & gpu_planA_950mv_1950_m400_fm2.csv' $fSmall $cMuted 48 824
$cv.Bmp.Save("$outDir\01_gpu_tuning_and_ecc_cliff.png", [System.Drawing.Imaging.ImageFormat]::Png)
$cv.G.Dispose(); $cv.Bmp.Dispose()

# ==============================================================================
# CHART 2: LatencyMon Diagnosis & 2h46m Distribution + Huorong Pagefaults
# ==============================================================================
$cv = New-Canvas 1600 860
$g = $cv.G
Draw-Text $g 'LatencyMon 五轮排查对比与 2h46m 真实延迟分布' $fTitle $cText 48 30
Draw-Text $g '核心发现：解绑 CPU 10 后负载↓97% | 2h46m 平均中断延迟仅 8.06 µs | 火绒占全机硬缺页 77.4%' $fSub $cMuted 48 72

# Left Card: CPU 10 fix + 2h46m DPC distribution
Draw-RoundRect $g 48 116 740 696 14 $cCard $cBorder
Draw-Text $g 'RTX 3080 IRQ 解绑前后 & 2h46m DPC 统计' $fCardT $cText 76 140

# KPI boxes
$kpis = @(
  @{ X=76;  W=215; V='8.06 µs';  L='平均中断→进程延迟'; C=$cGreen },
  @{ X=309; W=215; V='4.10 µs';  L='平均中断→DPC 延迟'; C=$cGreen },
  @{ X=542; W=215; V='99.997%';  L='DPC < 250 µs 占比'; C=$cBlue }
)
foreach ($k in $kpis) {
  Draw-RoundRect $g $k.X 186 $k.W 106 10 $cBg $cBorder
  Draw-Text $g $k.V $fBig $k.C ($k.X + $k.W/2) 204 'center'
  Draw-Text $g $k.L $fBigLbl $cMuted ($k.X + $k.W/2) 256 'center'
}

# CPU 10 before vs after bar
Draw-Text $g 'CPU 10 中断负载（解除死绑 GPU IRQ 前后）' $fLabel $cText 76 322
$g.FillRectangle((New-Object System.Drawing.SolidBrush($cRed)), 76, 354, 520, 26)
Draw-Text $g '82.90 cycletime（死绑 CPU 10 · 4.2ms dxgkrnl）' $fSmall $cText 86 358
$g.FillRectangle((New-Object System.Drawing.SolidBrush($cGreen)), 76, 390, 22, 26)
Draw-Text $g '2.15 cycletime（恢复默认分发 · ↓97.4%）' $fSmall $cGreen 108 394

# DPC distribution table (from actual 02:46:22 report)
Draw-Text $g '2 小时 46 分（26,365,552 次 DPC）真实耗时分布：' $fLabel $cText 76 452
$dpcRows = @(
  @{ R='< 250 µs';        N='26,364,716 次'; P='99.9968%'; C=$cGreen; W=540 },
  @{ R='250 ~ 500 µs';    N='724 次';        P='0.0027%';  C=$cBlue;  W=44 },
  @{ R='500 ~ 1000 µs';   N='78 次';         P='0.0003%';  C=$cCyan;  W=16 },
  @{ R='1 ~ 2 ms';        N='17 次';         P='0.00006%'; C=$cAmber; W=8 },
  @{ R='2 ~ 4 ms';        N='11 次';         P='0.00004%'; C=$cAmber; W=6 },
  @{ R='≥ 4 ms（历史峰值）'; N='6 次';       P='0.00002%'; C=$cRed;   W=4 }
)
$ry = 486
foreach ($r in $dpcRows) {
  Draw-Text $g $r.R $fSmall $cMuted 76 $ry
  $br = New-Object System.Drawing.SolidBrush($r.C)
  $g.FillRectangle($br, 215, ($ry+2), $r.W, 14); $br.Dispose()
  Draw-Text $g ("{0}  ({1})" -f $r.N, $r.P) $fSmall $cText 225 ($ry+22)
  $ry += 45
}

Draw-RoundRect $g 74 756 688 38 8 ([System.Drawing.Color]::FromArgb(40, 88, 166, 255)) $cBlue
Draw-Text $g '注：23:48 截图的 8681µs/5.73ms 红条与 21:32 完全一致（未清零），后 2.5 小时零新高！' $fSmall $cBlue 90 766

# Right Card: 5 Rounds Peak + Hard Pagefaults Pie/Bar (Huorong)
Draw-RoundRect $g 812 116 740 696 14 $cCard $cBorder
Draw-Text $g '各轮 LatencyMon 峰值演变（dxgkrnl / nvlddmkm ms）' $fCardT $cText 840 140

$rounds = @(
  @{ L='R1:死绑+OC'; D=4.22; N=3.46 },
  @{ L='R2:解绑+OC'; D=3.02; N=1.44 },
  @{ L='R3:解绑+OC'; D=4.54; N=4.76 },
  @{ L='R4:纯默频';  D=0.39; N=0.65 },
  @{ L='R5:方案A*';  D=5.73; N=5.08 }
)
$baseY2 = 430; $ch2 = 210; $maxMs = 6.5
$gPen = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(60, 139, 148, 158), 1)
foreach ($gv in @(0, 2, 4, 6)) {
  $py = $baseY2 - [int](($gv / $maxMs) * $ch2)
  $g.DrawLine($gPen, 885, $py, 1510, $py)
  Draw-Text $g "${gv}ms" $fSmall $cMuted 878 ($py - 8) 'right'
}
$gPen.Dispose()
for ($i=0; $i -lt $rounds.Count; $i++) {
  $rd = $rounds[$i]
  $px = 910 + $i * 120
  $hd = [int](($rd.D / $maxMs) * $ch2)
  $hn = [int](($rd.N / $maxMs) * $ch2)
  $g.FillRectangle((New-Object System.Drawing.SolidBrush($cPurple)), $px, ($baseY2 - $hd), 36, $hd)
  $g.FillRectangle((New-Object System.Drawing.SolidBrush($cCyan)), ($px+40), ($baseY2 - $hn), 36, $hn)
  Draw-Text $g ("{0:F2}" -f $rd.D) $fSmall $cPurple ($px+18) ($baseY2 - $hd - 18) 'center'
  Draw-Text $g ("{0:F2}" -f $rd.N) $fSmall $cCyan ($px+58) ($baseY2 - $hn - 18) 'center'
  Draw-Text $g $rd.L $fSmall $cMuted ($px+38) ($baseY2 + 10) 'center'
}
# Legend for R1-R5
$g.FillRectangle((New-Object System.Drawing.SolidBrush($cPurple)), 840, 466, 14, 14)
Draw-Text $g 'dxgkrnl.sys' $fSmall $cText 860 464
$g.FillRectangle((New-Object System.Drawing.SolidBrush($cCyan)), 965, 466, 14, 14)
Draw-Text $g 'nvlddmkm.sys' $fSmall $cText 985 464
Draw-Text $g '*R5 为 15m~2h46m 累计历史单次峰值' $fSmall $cMuted 1120 464

# Hard pagefaults breakdown (2h46m)
Draw-Text $g '硬缺页（Hard Pagefaults）来源分布（2h46m 共 278,598 次）' $fCardT $cText 840 520
$hfBarX = 840; $hfBarW = 670
$huoW = [int]($hfBarW * (215721 / 278598.0))
$othW = $hfBarW - $huoW
$g.FillRectangle((New-Object System.Drawing.SolidBrush($cAmber)), $hfBarX, 566, $huoW, 44)
$g.FillRectangle((New-Object System.Drawing.SolidBrush($cBorder)), ($hfBarX + $huoW), 566, $othW, 44)
Draw-Text $g 'hipsdaemon.exe（火绒）: 215,721 次 (77.4%)' $fVal $cBg ($hfBarX + $huoW/2) 578 'center'
Draw-Text $g '其余 204 进程: 22.6%' $fSmall $cText ($hfBarX + $huoW + $othW/2) 579 'center'

Draw-Text $g '已整理全部 13 个本地游戏根目录供加入火绒信任区（如 D:\Steam、D:\WeGameApps 等）：' $fSmall $cMuted 840 634
Draw-Text $g '• 降低火绒实时扫描对大地图/素材加载时的硬缺页与短卡顿干扰' $fSmall $cText 850 662
Draw-Text $g '• 仅需在火绒 UI → 防护中心 → 信任区添加文件夹（安全软件自带保护，无 CLI 接口）' $fSmall $cText 850 690
Draw-Text $g '• 同时过去 3 小时系统日志：nvlddmkm=0 / Display=0 / WHEA=0 / BugCheck=0' $fSmall $cGreen 850 718

Draw-RoundRect $g 840 756 684 38 8 ([System.Drawing.Color]::FromArgb(40, 210, 153, 34)) $cAmber
Draw-Text $g '结论：两小时三角洲全程丝滑，方案 A + 零小飞机/RTSS + 原生 IRQ 调度为当前最优定稿。' $fSmall $cAmber 856 766

Draw-Text $g 'github.com/huliuwa/CPU-GPU  |  数据来源: results/latencymon_2h46m_report.txt' $fSmall $cMuted 48 824
$cv.Bmp.Save("$outDir\02_latencymon_diagnosis.png", [System.Drawing.Imaging.ImageFormat]::Png)
$cv.G.Dispose(); $cv.Bmp.Dispose()

# ==============================================================================
# CHART 3: Final System State One-Glance Dashboard
# ==============================================================================
$cv = New-Canvas 1600 900
$g = $cv.G
Draw-Text $g 'i5-13600KF + RTX 3080 + DDR4-4000 B-Die 最终定稿总览' $fTitle $cText 48 30
Draw-Text $g '1080p 400Hz 竞技 FPS（无畏契约 / 三角洲行动 / Apex 英雄） | 2026-12-26 定稿存档' $fSub $cMuted 48 72

# 4 Top KPI cards
$topCards = @(
  @{ X=48;  V='52.1 ns';  L='AIDA64 内存延迟 (60.8/59.7/62.9 GB/s)'; C=$cGreen },
  @{ X=432; V='24,267';   L='Cinebench R23 多核 (单核 2,037)';       C=$cBlue },
  @{ X=816; V='8.06 µs';  L='2h46m 平均中断延迟 (99.997% <250µs)';   C=$cCyan },
  @{ X=1200;V='0 报错';   L='30m TM5 Absolut + 3h 实战游戏';         C=$cGreen }
)
foreach ($tc in $topCards) {
  Draw-RoundRect $g $tc.X 118 352 126 12 $cCard $cBorder
  Draw-Text $g $tc.V (Font 'Segoe UI' 30 $true) $tc.C ($tc.X + 176) 138 'center'
  Draw-Text $g $tc.L $fSmall $cMuted ($tc.X + 176) 204 'center'
}

# 3 Middle Detail Cards
Draw-RoundRect $g 48 268 484 360 12 $cCard $cBorder
Draw-Text $g '[GPU] 显卡：微星 RTX 3080 10G' $fCardT $cText 74 292
$gpuLines = @(
  '当前方案：方案 A（已实测稳跑 3h+ 零报错）',
  '核心曲线：950 mV @ 1950 MHz 平曲线 (+60 MHz)',
  '显存频率：+400 MHz（19805 MT/s）',
  '功耗上限：100%（370W 封顶，护航 750W 电源）',
  '实测功耗：356–360W（FurMark2）/ ~255W（三角洲）',
  '实测温度：62°C / 80°C热点 / 72°C显存（原生风扇）',
  'Resizable BAR：已开启（BAR1: 256→16384 MiB）',
  '自启方式：apply_gpu_once.ps1 写完即退（零后台）'
)
$ly = 336
foreach ($ln in $gpuLines) { Draw-Text $g "▸ $ln" $fSmall $cText 74 $ly; $ly += 33 }

Draw-RoundRect $g 558 268 484 360 12 $cCard $cBorder
Draw-Text $g '[CPU/RAM] ROG Z690-A D4 · BIOS 4301' $fCardT $cText 584 292
$cpuLines = @(
  'CPU：i5-13600KF（SP=66，微码 0x12F，C360 水冷）',
  '倍频：全 P 核 53x / E 核 41x / Ring 45x',
  'SA 电压：Override 1.382V | 功耗墙：4095W',
  '内存：2×16GB 宏碁三星 B-Die（2Rx8 双面）',
  '主时序：DDR4-4000 Gear 1 · 15-16-16-28-44 2T',
  '核心小参：tRFC=340 | tREFI=65535 | tFAW=16',
  '副时序：tRRDS/L=4/4 · tWR=16 · tRTP=8 · tCWL=14',
  'WTR：tWTR_L=12 · tWTR_S=4 | MC 电压 ~1.510V'
)
$ly = 336
foreach ($ln in $cpuLines) { Draw-Text $g "▸ $ln" $fSmall $cText 584 $ly; $ly += 33 }

Draw-RoundRect $g 1068 268 484 360 12 $cCard $cBorder
Draw-Text $g '[SYS] 系统状态 & 反作弊洁净度' $fCardT $cText 1094 292
$sysLines = @(
  'GPU IRQ 亲和性：已解绑 CPU 10（恢复默认）',
  '电源方案：卓越性能（恢复 Thread Director 默认）',
  'ProcessGovernor：已移除开机任务（零后台）',
  'MSIAfterburner/RTSS：仅开机写参数，用完即退',
  '风险驱动：WinRing0 / ThrottleStop = 无（洁净）',
  'VBS=0 | HAGS=On | GameMode=On | UEFI 安全启动',
  '火绒：建议把 13 个游戏根目录加入信任区',
  '一键回滚：scripts/rollback_defaults.ps1'
)
$ly = 336
foreach ($ln in $sysLines) { Draw-Text $g "▸ $ln" $fSmall $cText 1094 $ly; $ly += 33 }

# Bottom Banner: Stability gates & Reminders
Draw-RoundRect $g 48 654 1504 196 12 $cCard $cBorder
Draw-Text $g '[PASS] 已通过的全部验收门槛 & 长期维护提醒' $fCardT $cText 74 676
$gates = @(
  @{ X=74;  W=350; T='32.9 分钟四阶段联合压测'; D='CB23 8m + P95 8m + TM5 6m + 双烤 10m = PASS' },
  @{ X=442; W=350; T='10 分钟 TM5 Absolut + GPU 热浸'; D='叠加 358W 显卡烘烤机箱，0 Error / 0 WHEA' },
  @{ X=810; W=350; T='30 分钟 TM5 Absolut 专测'; D='20 线程满载 1.4GB 可用，0 Error / 0 WHEA' },
  @{ X=1178;W=348; T='3 小时三角洲 / 无畏契约实战'; D='全程丝滑零闪退，系统错误事件 = 0' }
)
foreach ($gt in $gates) {
  Draw-RoundRect $g $gt.X 716 $gt.W 66 8 ([System.Drawing.Color]::FromArgb(30, 63, 185, 80)) $cGreen
  Draw-Text $g $gt.T $fVal $cGreen ($gt.X + 14) 728
  Draw-Text $g $gt.D $fSmall $cMuted ($gt.X + 14) 754
}
Draw-Text $g '[提醒] ① 日常打游戏勿再常驻小飞机/RTSS；② 历史上曾记录 0x0A/0x1A/0x139 蓝屏，若夏天高温或偶发蓝屏，进 BIOS 将 tREFI 65535→32768、tRFC 340→360；③ 可选 Ring 45x→47x。' $fSmall $cAmber 74 804

Draw-Text $g 'github.com/huliuwa/CPU-GPU  |  All verified scripts, logs, BIOS photos & LatencyMon snapshots archived.' $fSmall $cMuted 48 866
$cv.Bmp.Save("$outDir\03_final_overview_dashboard.png", [System.Drawing.Imaging.ImageFormat]::Png)
$cv.G.Dispose(); $cv.Bmp.Dispose()

Write-Host "Generated 3 PNG charts cleanly in $outDir"
Get-ChildItem $outDir -Filter '*.png' | Select-Object Name,Length | Format-Table -AutoSize
