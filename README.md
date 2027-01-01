# CPU-GPU — 超频压测 × DPC 低延迟调优一体化档案

> **本仓库已合并原 [`huliuwa/fps-dpc-tuner`](https://github.com/huliuwa/fps-dpc-tuner) 工具箱，并以 2026-12-26 最新实测状态作为唯一主基线。**

完整记录一台 **i5-13600KF + ROG STRIX Z690-A D4 + 双面三星 B-Die DDR4-4000 + 微星 RTX 3080 10G（1080p 400Hz）** 主机从底层体检、DPC/IRQ 诊断、USB/HID 省电清理、显卡降压超频、BIOS 内存小参收紧、32.9 分钟四阶段联合烤机、30 分钟 TM5 Absolut 专测，到三角洲烟雾闪退与 LatencyMon 排查的 **完整可复现闭环**。

![Final Overview Dashboard](docs/charts/03_final_overview_dashboard.png)

> **最终结论**：**方案 A 显卡（`950mV @ 1950 MHz + 显存 +400 MHz`，零小飞机/RTSS 后台）+ 原生 GPU IRQ 与 Thread Director 调度 + ReBAR ON（`16384 MiB`）+ DDR4-4000 Gear 1 `52.1 ns`（已过 30m TM5 Absolut + 50.6m TM5/GPU热烤/Prime95 Large FFTs 零报错）+ 零 USB 省电漏网 + 已清理 `ArmouryCrate` 右键及禁用隐藏 `GameOptimizer_AutoTrigger`** — WPR 30s 抓包（`LatencyMon` 关闭态）`≥250 µs` DPC/ISR 为 **`0`**，双游戏实战全程丝滑、零丢帧、零闪退。

---

## 一、核心可视化图表

### 1. RTX 3080 调优对比与 GDDR6X `+1200 MHz` 纠错悬崖
![GPU Tuning and ECC Cliff](docs/charts/01_gpu_tuning_and_ecc_cliff.png)

### 2. LatencyMon 五轮排查对比与 2h46m 真实延迟分布
![LatencyMon Diagnosis](docs/charts/02_latencymon_diagnosis.png)

---

## 二、最终定稿参数总表（对比调整前）

### A. 显卡（微星 RTX 3080 10G，VBIOS `94.02.71.40.69`）

| 指标 | 出厂默频 | 旧 `final_a`（烟雾闪退已弃用） | **最终方案 A（当前生效）** |
|---|---:|---:|---:|
| 核心曲线 | 默认（撞 370W 掉至 `1906 MHz`） | `900mV @ 1965`（拉 `+165 MHz`） | **`950mV @ 1950`（仅拉 `+60 MHz`）** |
| 显存频率 | `19005 MT/s`（+0） | `20605 MT/s`（+800） | **`19805 MT/s`（`+400 MHz`）** |
| FurMark 2 VK 均帧 | `145 FPS` | `146 FPS` | **`148 FPS`**（`138/148/152`） |
| 满载功耗 / 估算电流 | `368 W`（≈30.7A） | `336 W`（≈28.0A） | **`356–360 W`（≈29.8A）** |
| 温度（核心/热点/显存） | `64 / 80 / 72 °C` | `59 / 76 / 74 °C` | **`62 / 80 / 72 °C`（原生风扇 `47–48%`）** |
| Resizable BAR（`BAR1`） | `256 MiB` | `16384 MiB` | **`16384 MiB`（已开启）** |
| 后台方式 | 无 | 开机写完即退 | **`apply_gpu_once.ps1` 写完即退（零常驻）** |
| 三角洲烽火丢烟实战 | — | ❌ `nvlddmkm 153 ×3` + `141` | **✅ 连续 3h 零报错、丝滑稳跑** |

> 完整出厂默认 `[Defaults]` 电压–频率曲线见 [docs/JOURNEY.md](docs/JOURNEY.md)。

### B. CPU 与内存（ROG STRIX Z690-A D4，BIOS `4301`，微码 `0x12F`）

| 项目 | 调整前 | **当前已验稳定稿** |
|---|---|---|
| CPU 倍频与功耗 | `53P / 41E / 45R` · PL=`4095W` · SA `1.382V` | 维持（CB R23 多核 **`24,267`** / 单核 **`2,037`**） |
| 内存规格与主时序 | 2×16GB 宏碁三星 B-Die（2Rx8）· DDR4-4000 G1 `15-16-16-28-44 2T` | 维持（`MC ~1.510V`） |
| 核心与副时序 | `tRFC=700`, `tREFI=15600`, `tRRDS/L=8/11`, `tFAW=42`, `tRTP=12` | **`tRFC=340`, `tREFI=65535`, `tRRDS/L=4/4`, `tFAW=16`, `tWR=16`, `tRTP=8`, `tWTR_L/S=12/4`, `tCWL=14`** |
| AIDA64 实测 | — | **`60,763 / 59,694 / 62,867 MB/s` · `52.1 ns`**（L1/L2/L3: `0.9/3.9/14.2 ns`） |
| 内存稳定性验收 | — | **`10m TM5 + GPU 358W` + `30m TM5` + `50.6m (40m TM5 Absolut 含 18m GPU 热烤 + 10m P95 Large FFTs)` 全程 0 Error / 0 WHEA** |

![AIDA64 Post-BIOS](docs/aida64_post_bios.jpg)

### C. 系统中断、电源调度与反作弊洁净度

| 项目 | 排查前 | **最终定稿** |
|---|---|---|
| RTX 3080 IRQ 亲和性 | `DevicePolicy=4` 死绑 **`CPU 10`**（`82.90 cycletime`） | **已恢复 Windows 默认动态分发**（`CPU 10 → 2.15`，↓97.4%） |
| 电源方案（`卓越性能`） | 曾改 `CPMINCORES=100%` / `SCHEDPOLICY=2` | **已全部恢复原始默认值**（交由 Thread Director 默认调度） |
| Process Lasso | 曾加 `OC_Lab_ProcessLasso_Gov` | **已移除开机任务（零多余常驻）** |
| 小飞机 / RTSS | 排查时常驻监控 | **仅开机静默写入参数，8 秒后自动退出** |
| 风险内核驱动 | — | **无 `WinRing0` / `ThrottleStop` / `RWEverything`（反作弊洁净）** |
| 2h46m LatencyMon | 峰值 `8681 µs`（旧未清零） | 平均中断→进程 **`8.06 µs`**，平均→DPC **`4.10 µs`**，**`99.9968% < 250 µs`** |
| WPR 30s（关 `LatencyMon`） | 开监测时 `nvlddmkm 5.62ms` / `rspLLL64 2.38ms` | `2,727 万` 事件 0 丢弃：**`≥250 µs` DPC/ISR 为 `0`**，游戏调度均值 **`7.5 µs`** |
| 残留与隐藏任务清理 | `ArmouryCrate` 右键 / 隐藏 `GameOptimizer_AutoTrigger` / `RZVIRTUAL` 省电 | **已全部清理/禁用**（`Win32PrioritySeparation=40` 保留，`AutomaticManagedPagefile=True`） |
| 火绒（`hipsdaemon.exe`） | 占全机硬缺页 **`215,721 / 278,598`（77.4%）** | 建议将 [docs/HUORONG_WHITELIST.txt](docs/HUORONG_WHITELIST.txt) 中 **13 个游戏根目录** 加入火绒信任区 |

---

## 三、已跑通的完整闭环流程图

```mermaid
flowchart TD
    P0["Phase 0: 体检与全量备份<br/>(本地保留 backup_20261226)"] --> P1["Phase 1: 基线测试<br/>(CPU-Z + FurMark2 + CB R23)"]
    P1 --> P2["Phase 2: GPU 自动化扫频<br/>(ab_curve_tool + 防 +1200 ECC 悬崖)"]
    P2 --> P3["Phase 3: 32.9m 四阶段联合压测<br/>(CB23 8m + P95 8m + TM5 6m + 双烤 10m)"]
    P3 --> P4["Phase 4: BIOS 进阶调优 & 验收<br/>(ReBAR ON + B-Die tRFC=340/tREFI=65535<br/>AIDA64 52.1ns + 30m TM5 Absolut 0 错)"]
    P4 --> P5["Phase 5: 实战排查 & 定稿<br/>(解绑 CPU10 IRQ + 恢复电源默认<br/>+ 零后台方案 A 950mV@1950 +400)"]
    P5 --> P6["Phase 6: 3h 实战验证 + 2027-01 复盘<br/>(WPR 30s 零≥250µs尖峰 + 50.6m热烤0错<br/>+ ArmouryCrate/隐藏BAT清理)"]
```

---

## 四、关键证据截图存档

### BIOS 已生效实拍（详见 [docs/BIOS_GUIDE.md](docs/BIOS_GUIDE.md)）
| ReBAR 开启 | 副时序 1（`tRFC=340 / tREFI=65535`） | 副时序 2（`tFAW=16 / tRTP=8`） |
|---|---|---|
| ![ReBAR](docs/bios_photos/02_rebar_enabled.jpg) | ![Timings1](docs/bios_photos/05_secondary_timings_1.jpg) | ![Timings2](docs/bios_photos/06_secondary_timings_2.jpg) |

### LatencyMon 排查对比（更多截图见 `docs/latencymon/`）
| 解绑前：`CPU 10 = 82.90` | 解绑后：`CPU 10 = 2.15` | 2h46m 最终 Main |
|---|---|---|
| ![R1](docs/latencymon/01_round1_cpu10_pinned_82.png) | ![R2](docs/latencymon/02_round2_cpu10_fixed_2.png) | ![FinalMain](docs/latencymon/04_final_2h46m_main.png) |

---

## 五、仓库目录与快速使用

```text
CPU-GPU/
├── README.md                          # 一体化定稿总览、对比表、图表与实拍截图
├── LICENSE                            # MIT 许可证（继承自 fps-dpc-tuner）
├── .gitignore                         # 忽略本地敏感备份（backup_*/、reports/、backups/ 等）
├── dpc_tuner/                         # 已合并的原 huliuwa/fps-dpc-tuner 通用低延迟工具箱
│   ├── scripts/                       # 01_audit / 02_backup / 03_cleanup / 04_irq_split / 05_win32_priority
│   ├── profiles/                      # 当前默认 IRQ 主配置 + 旧 CPU 10 归档 + 通用模板
│   └── docs/                          # METHODOLOGY / BIOS_AND_USB_CHECKLIST / 历史 README 归档
├── docs/
│   ├── charts/                        # 3 张高清深色可视化汇总图表（由 generate_charts.ps1 生成）
│   ├── latencymon/                    # 7 张关键 LatencyMon 排查对照截图
│   ├── bios_photos/                   # 6 张已生效 BIOS 实拍截图
│   ├── aida64_post_bios.jpg           # AIDA64 52.1 ns 实测截图
│   ├── HUORONG_WHITELIST.txt          # 扫描出的全部 13 个本地游戏/反作弊根目录清单
│   ├── JOURNEY.md                     # Phase 0 → Phase 13 完整时间线与根因复盘
│   ├── BIOS_GUIDE.md                  # ROG Z690-A D4（4301）抄作业单
│   ├── IMPLEMENTATION_PLAN.md         # 初始方案归档
│   └── WALKTHROUGH.md                 # 阶段验收报告归档
├── scripts/
│   ├── ab_curve_tool.ps1              # MSI Afterburner VFCurve 二进制曲线生成工具
│   ├── apply_gpu_once.ps1             # 零后台应用脚本：写完 Profile3 后自动退出小飞机/RTSS
│   ├── persist_startup.ps1            # 切换原生 VBIOS 风扇并注册零常驻开机延迟任务
│   ├── run_gpu_cand.ps1               # 自动 GPU 扫频 + FurMark 2 + 花屏/TDR 监控
│   ├── apply_fps_tweaks.ps1           # （已回退归档）隐藏电源计划调优脚本
│   ├── run_stress_suite.ps1           # 32.9 分钟四阶段联合压测脚本
│   ├── run_super_mem_stress.ps1       # 50 分钟 TM5 Absolut + GPU 热烤 + Prime95 Large FFTs 脚本
│   ├── tm5_super_agent.ps1            # TM5 实时 Win32 界面采集代理（由上脚本提权调用）
│   ├── phase1_install_and_backup.ps1  # 提权导出电源方案脚本
│   ├── generate_charts.ps1            # 生成 docs/charts/*.png 的 PowerShell 绘图脚本
│   └── rollback_defaults.ps1          # 一键恢复默认参数与删除开机任务
└── results/
    ├── rebar_and_timings_summary.txt  # 脱敏后的最终状态总汇总
    ├── gpu_sweep_summary.txt          # GPU 扫频全档对比摘要（含 +1200 ECC 悬崖）
    ├── stress_suite_report.txt        # 32.9 分钟四阶段联合压测完整日志
    ├── tm5_post_bios_log.txt          # BIOS 调优后 10m TM5 Absolut + GPU 热浸日志
    ├── tm5_30min_report.txt           # 30 分钟 TM5 Absolut 专测报告（0 Error）
    ├── super_mem_stress_20270102.txt  # 50.6 分钟 TM5 Absolut + GPU 热烤 + P95 Large FFTs 报告
    ├── wpr_df_trace_30s_report.txt    # 2027-01-01 WPR 30s 内核抓包全量分析报告
    ├── wpr_df_trace_30s_zoom.txt      # WPR 游戏活跃窗口 (5.5..30s) 栈与调度精析
    ├── cleanup_and_audit_20270102.txt # 2027-01-02 体检、BAT 审计与残留清理脱敏摘要
    ├── latencymon_2h46m_report.txt    # 2h46m LatencyMon 汇总报告
    ├── cb23_*.txt / stress_s1_*.txt   # Cinebench R23 原始输出
    └── gpu_csv/                       # 全部 FurMark 2 逐帧 CSV（含最终方案 A 与 18m 热烤）
```

> **长期维护与合并演进提醒**
> 1. **与原 `fps-dpc-tuner` 的关键演进（务必注意！）**：原 `fps-dpc-tuner` 在《无畏契约》55m54s DX11 测试中采用「释放 USB xHCI + 仅隔离 `RTX 3080 → CPU 10`」并取得了全绿成绩；但在 **2026-12-26《三角洲行动》DX12 实测** 中，`CPU 10` 出现 `82.90 cycletime` / `4.22 ms dxgkrnl` 拥堵。**解除 `CPU 10` 死绑恢复 Windows 默认动态分发后**，`CPU 10` 负载暴降 **97.4%**，2h46m 平均中断延迟 **`8.06 µs`**（`99.9968% < 250 µs`），双游戏 3 小时零报错！因此主配置 `dpc_tuner/profiles/my_pc_13600kf_z690.json` 已更新为 **`"irqAffinity": []`**，旧版归档在 `my_pc_13600kf_z690_archived_cpu10.json`。
> 2. **保留的通用避坑红线（继承自 `fps-dpc-tuner`）**：
>    - 玩《三角洲行动》(ACE) **慎用 `Raw Accel`**（社区有误伤封禁风险）；
>    - **严禁强制开启 HPET**（`bcdedit` 中勿加 `useplatformclock`）；
>    - **勿改小 `MouseDataQueueSize`**，以免 4K/8KHz 高回报率丢包断触；
>    - Win11 最新版默认 **保留 MPO 与 `Hardware: Independent Flip`**；
>    - 关闭外设省电别漏底层 HID 注册表 **`EnhancedPowerManagementEnabled=0`** 与 **`AllowIdleIrpInD3=0`**（已集成在 `dpc_tuner/scripts/03_cleanup_common.ps1`）。
> 3. 平时打游戏**无需常驻小飞机 / RTSS / `LatencyMon`**；实测 `LatencyMon` 自身的 `rspLLL64.sys` 在游戏高频负载下最高可产生 `2.38 ms` DPC 尖峰，仅排查时临时打开，且先点 `Stop → Clear` 重新计时。
> 4. 历史转储曾记录 `12/10 0x0A`、`12/26 14:12 0x0A`、`15:22 0x1A`、`15:27 0x139` 共 4 次蓝屏；虽然 **50.6 分钟超级压测已 0 报错通过**，若夏天室温升高或偶发蓝屏，进 BIOS 按顺序放宽：`tREFI 65535 → 32768` → `tRFC 340 → 360/380` → `tRRDS/L/tFAW 4/6/20`（不建议继续加 `SA/MC` 电压）。
> 5. **2027-01-02 排查提醒**：已禁用隐藏计划任务 `\GameOptimizer_AutoTrigger`（曾以 `Highest` 权限锁游戏 P 核 `4095` + `High` 并压制反作弊 `ACE-Tray`/`SGuard64`）；`Win32PrioritySeparation=40` 与系统自动管理分页文件（`AutomaticManagedPagefile=True`）均按现状保留。
> 6. **隐私声明**：`backup_20261226/`、`reports/`、`backups/` 均已通过 `.gitignore` 严格排除，仅留存于本机。

---

## 六、原 `fps-dpc-tuner` 整合工具箱（`dpc_tuner/`）

除上述超频/压测脚本外，原 `fps-dpc-tuner` 通用诊断与清理工具箱已完整保留在 [`dpc_tuner/`](dpc_tuner/) 目录，适合任意 Windows 11 FPS 主机复用：

```powershell
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass

# 1. 备份系统状态 + 只读全面体检
.\dpc_tuner\scripts\02_backup.ps1
.\dpc_tuner\scripts\01_audit.ps1

# 2. 精准清理（USB 省电 / 底层 HID EPM+D3 / 孤儿服务 / 虚拟音频 / 自更新）
.\dpc_tuner\scripts\03_cleanup_common.ps1 -ProfilePath .\dpc_tuner\profiles\my_pc_13600kf_z690.json

# 3.（可选）中断拆核预览（当前主配置 irqAffinity=[] 默认不死绑）
.\dpc_tuner\scripts\04_irq_split.ps1 -ProfilePath .\dpc_tuner\profiles\my_pc_13600kf_z690.json -WhatIfOnly

# 4.（可选）即时切换 Win32PrioritySeparation（无需重启）
.\dpc_tuner\scripts\05_win32_priority.ps1 -Value 40
```

- 完整诊断 SOP：[dpc_tuner/docs/METHODOLOGY.md](dpc_tuner/docs/METHODOLOGY.md)
- 物理 USB / BIOS / 反作弊红线清单：[dpc_tuner/docs/BIOS_AND_USB_CHECKLIST.md](dpc_tuner/docs/BIOS_AND_USB_CHECKLIST.md)
- 原 `fps-dpc-tuner` 历史实测（无畏 55m54s / 三角洲 56m56s）：[dpc_tuner/docs/LEGACY_FPS_DPC_TUNER_README.md](dpc_tuner/docs/LEGACY_FPS_DPC_TUNER_README.md)
- 许可证：[LICENSE](LICENSE)（MIT）
