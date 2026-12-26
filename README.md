# CPU-GPU 超频与 1080p 400Hz FPS 低延迟调优全记录

本项目完整记录了一台 **i5-13600KF + ROG STRIX Z690-A D4 + 双面三星 B-Die DDR4-4000 + 微星 RTX 3080 10G** 主机，从需求对齐、备份回滚、Windows 端全自动显卡降压超频与电源调度优化、32.9 分钟四阶段联合压测，到 BIOS 开启 **Resizable BAR + 双面 B-Die 小参收紧（`tRFC=340` / `tREFI=65535`）** 及 10 分钟高温热浸复检的 **全流程可复现实践**。

> **核心目标**：1080p 400Hz 纯竞技 FPS（**无畏契约 / 三角洲行动 / Apex 英雄**），优先保障 **1% Low 稳帧、750W 电源安全余量与严格反作弊兼容性**。

---

## 一、最终验收结论

- **32.9 分钟四阶段联合压力测试**：`OVERALL PASS=True`（Cinebench R23 8m + Prime95 Blend 8m + TM5 `1usmus v3` 6m + RTX 3080 6GB 显存/花屏扫描/CPU 脉冲双烤 10m）
- **BIOS 改完后 10 分钟联合热浸复检**：`TM5 Absolut @ anta777` + RTX 3080 ~358W 持续加热机箱 → **`TM5_Errors = 0` | `WHEA(17/18/19) = 0` | `TDR(4101) = 0`**
- **反作弊洁净度**：无 `WinRing0` / `RWEverything` / `ThrottleStop` / `AsIO` 等常驻风险驱动；已按精简原则移除 `ProcessGovernor` 常驻任务，仅保留 `MSIAfterburner` 开机静默加载显卡甜点策略。

---

## 二、硬件平台基线

| 组件 | 规格 | 关键调优备注 |
|---|---|---|
| CPU | Intel Core i5-13600KF（6P + 8E，14C/20T） | 华硕预测 **`SP = 66`**，微码 **`0x12F`** |
| 散热 | 瓦尔基里 C360（360mm 一体水冷） | 华硕散热器评分 **`156 pts`** |
| 主板 / BIOS | ASUS ROG STRIX Z690-A GAMING WIFI D4 / `4301` | 2025-04-29 版 BIOS |
| 内存 | 2×16GB 宏碁 `BL.9BWWR.300`（**三星 B-Die，2Rx8 双面**） | **DDR4-4000 Gear 1**（`UCLK=2000 MHz`） |
| 显卡 | 微星 RTX 3080 10G（`0x38971462`，VBIOS `94.02.71.40.69`） | 默认 370W / 上限 430W（**硬封顶 370W**） |
| 电源 | 艾湃电竞 GTR-750W 金牌全模 ATX | **非 ATX 3.0**，严格规避 Ampere 430W 瞬时断电风险 |
| 系统 | Windows 11 Pro for Workstations（26300） | `VBS = 0`、`HAGS = On`、`GameMode = On` |
| 显示器 | 1080p 400Hz | 无畏契约 / 三角洲行动 / Apex 英雄 |

---

## 三、调优前后核心对比表

### A. 显卡（微星 RTX 3080 10G）

| 指标 | 调整前（默频 45s） | **最终稳定档 `final_a`（60s / 双烤 10m）** | 变化 |
|---|---:|---:|---:|
| 核心 VF 曲线 | 默认（撞 370W 墙降频波动） | **`900 mV @ 1965 MHz` 平曲线** | 稳锁高频 |
| 稳态核心频率 | `1906 MHz` | **`1950 MHz`**（标准）/ `1888 MHz`（6GB 极限双烤） | **+44 MHz (+2.3%)** |
| 显存频率 | `19005 MT/s`（+0） | **`20605 MT/s`（`+800 MHz`）** | **+1600 MT/s (+8.4%)** |
| FurMark 2 VK 均帧 / 最低帧 | `145` / `140` FPS | **`146` / `139` FPS** | 稳帧胜出（三档最佳） |
| 满载功耗 | `368 W` | **`336 W`**（60s）/ **`327 W 均 · 332 W 峰`**（双烤） | **-32 ~ -41 W (-9%~-11%)** |
| 核心 / 热点温度 | `64 °C / 80 °C` | **`59 °C / 76 °C`**（60s）/ **`58 °C / 75 °C`**（双烤） | **-5 ~ -6 °C** |
| 显存温度 | `72 °C` | `74 °C`（60s）/ **`84 °C`**（6GB 主动压测） | 安全冗余充足 |
| Resizable BAR（`BAR1`） | `256 MiB`（关闭） | **`16384 MiB`（已开启）** | **DX12 全显存直访** |
| 开机自动生效 | `[Startup]` 为空 | **`apply_gpu_once.ps1`**（应用后自动退出，**零常驻**） | 无需挂小飞机/RTSS |
| 零后台 35s 复测 | — | **`142 / 148 / 151 FPS`** · **`322–327 W`** · `49/67/60°C` | 原生 VBIOS 风扇 `45–46%` |

### B. 内存与 CPU（BIOS 层）

| 项目 | 调整前 | **调整后 / 验收结果** | 备注 |
|---|---|---|---|
| CPU 倍频与功耗墙 | `53P / 41E / 45R` / PL=`4095W` / SA `1.382V` | 维持并验稳 | CB R23 多核 **`24,267`** / 单核 **`2,037`** |
| 内存运行模式 | DDR4-4000 Gear 1 `CL15-16-16-28-44 2T` | 维持 Gear 1（`MC ~1.510V`） | Prime95 Blend + TM5 零报错 |
| **`tRFC`** | `700` | **`340`**（**-51.4%**） | 双面 B-Die 最大收益项 |
| **`tREFI`** | `15600` | **`65535`**（**4.2×**） | 夏天若高温偶发报错可退回 `32768` |
| 副时序 | `tRRDS/L=8/11`, `tFAW=42`, `tRTP=12` | **`tRRDS/L=4/4`, `tFAW=16`, `tWR=16`, `tRTP=8`, `tWTRL/S=12/4`, `tCWL=14`** | 已过 10 分钟 TM5 Absolut + GPU 热浸 |
| **AIDA64 实测** | — | **`60,763 / 59,694 / 62,867 MB/s` · `52.1 ns`** | L1/L2/L3: `0.9 / 3.9 / 14.2 ns` |

![AIDA64 Post-BIOS](docs/aida64_post_bios.jpg)

### C. Windows 隐藏电源调度（`卓越性能` 方案，零常驻后台）

| 参数 | 调整前 | **调整后** | 作用 |
|---|---:|---:|---|
| `CPMINCORES`（P 核停驻下限） | `4%` | **`100%`** | 消除 P 核休眠唤醒微卡顿 |
| `CPMINCORES1`（E 核停驻下限） | `0%` | **`100%`** | 消除核心停驻抖动 |
| `PERFEPP`（能耗偏好） | `5` | **`0`** | 最高硬件响应速度 |
| `SCHEDPOLICY`（异构线程调度） | `5`（自动） | **`2`（优先高性能核）** | 主线程优先调度至 5.3GHz P 核 |
| `SHORTTHREADPOLICY`（短线程调度） | `5`（自动） | **`2`（优先高性能核）** | 输入/爆发帧优先落 P 核 |

> **实战 FPS 量化估算（1080p 400Hz）**：
> - 内存小参收紧（最大赢家）：均帧约 **`+3% ~ +7%`**，**1% Low 约 `+6% ~ +12%`**
> - RTX 3080 降压超频 + 显存：无畏约 `0%~+1%`，Apex/三角洲约 **`+2% ~ +5%`**（功耗降 9%~11%）
> - Resizable BAR：无畏 ≈ `0%`，Apex/三角洲（DX12）约 **`0% ~ +5%`**
> - P-Core `53→54` 与 E-Core 均已评估为低性价比，**当前已达甜点 92%~95% 完工度**。详见 [docs/JOURNEY.md](docs/JOURNEY.md)。

---

## 四、已跑通的完整工作流（可直接复用）

```mermaid
flowchart TD
    P0["Phase 0: 硬件体检与全量备份<br/>(Afterburner / 电源方案 / 注册表 / 事件日志基线)"] --> P1["Phase 1: 基准测试<br/>(CPU-Z Gear1/微码审计 + FurMark 2 基线 + CB R23)"]
    P1 --> P2["Phase 2: RTX 3080 自动化寻优<br/>(ab_curve_tool.ps1 + run_gpu_cand.ps1)<br/>核心曲线扫频 -> GDDR6X 防 ECC 悬崖 -> 三档 60s 对决"]
    P2 --> P3["Phase 3: Windows 低延迟电源调优<br/>(apply_fps_tweaks.ps1: CPMINCORES=100% + 优先 P 核)"]
    P3 --> P4["Phase 4: 32.9 分钟四阶段联合压测<br/>(run_stress_suite.ps1: CB23 8m + P95 8m + TM5 6m + 双烤 10m)"]
    P4 --> P5["Phase 5: 持久化开机任务 + 一键回滚<br/>(persist_startup.ps1 / rollback_defaults.ps1)"]
    P5 --> P6["Phase 6: BIOS 进阶调优与高温复检<br/>(ReBAR + B-Die tRFC=340 / tREFI=65535 + TM5 Absolut 10m)"]
```

---

## 五、仓库目录结构

```text
CPU-GPU/
├── README.md                          # 总览、对比表、已跑通流程图、使用说明
├── .gitignore                         # 忽略本地敏感备份（backup_*/、*.reg、*.pow、cpuz_*.txt）
├── docs/
│   ├── JOURNEY.md                     # 从头到尾完整调优历程、踩坑记录与 SP=66 量化评估
│   ├── BIOS_GUIDE.md                  # ROG STRIX Z690-A D4（4301）精准抄作业单与验稳提示
│   ├── IMPLEMENTATION_PLAN.md         # 初始执行方案归档
│   ├── WALKTHROUGH.md                 # 验收报告归档
│   ├── aida64_post_bios.jpg           # BIOS 调优后 AIDA64 实测截图（52.1 ns）
│   └── bios_photos/                   # 实拍已生效的 6 张 BIOS 关键截图
├── scripts/
│   ├── ab_curve_tool.ps1              # 解析/生成 MSI Afterburner VFCurve 二进制平曲线工具
│   ├── apply_gpu_once.ps1             # 零常驻应用脚本：写入 Profile3 后自动退出小飞机/RTSS
│   ├── run_gpu_cand.ps1               # 自动套用 GPU 参数 + FurMark 2 测分 + 花屏/TDR 监控
│   ├── apply_fps_tweaks.ps1           # 隐藏电源计划优化（Core Parking / EPP / 线程优先 P 核）
│   ├── run_stress_suite.ps1           # 32.9 分钟四阶段全自动压力测试编排脚本
│   ├── persist_startup.ps1            # 切换原生 VBIOS 温控并注册零常驻开机延迟任务
│   ├── phase1_install_and_backup.ps1  # 提权导出电源方案与工具安装脚本
│   └── rollback_defaults.ps1          # 一键恢复默认参数与删除开机任务
└── results/
    ├── rebar_and_timings_summary.txt  # 脱敏后的前后完整参数汇总
    ├── gpu_sweep_summary.txt          # GPU 扫频全档对比摘要（含 +1200 ECC 悬崖实测）
    ├── stress_suite_report.txt        # 32.9 分钟四阶段联合压测完整日志
    ├── tm5_post_bios_log.txt          # BIOS 调优后 TM5 Absolut 日志
    ├── cb23_*.txt / stress_s1_*.txt   # Cinebench R23 多核/8m/单核原始输出
    └── gpu_csv/                       # FurMark 2 逐帧 CSV（基线/扫频/终决/10m 双烤）
```

---

## 六、脚本快速使用与一键回滚说明

> 以下脚本适配 **Windows PowerShell 5.1**，默认工具路径为 `D:\MSI Afterburner`、`D:\图吧工具箱\...`、`D:\搞机工具\CinebenchR23` 与 `D:\OC_Lab`。如需在其他电脑复用，请先修改脚本顶部的工具路径与显卡配置文件名（`VEN_10DE&DEV_...cfg`）。

1. **生成并测试单个 GPU 降压曲线档位**：
   ```powershell
   .\scripts\run_gpu_cand.ps1 -TargetMV 900 -TargetMHz 1965 -MemOffsetMHz 800 -PowerLimitPct 100 -Label "final_a_test" -DurationMs 60000 -CustomFanCurve
   ```
2. **执行四阶段联合压力测试（~33 分钟）**：
   ```powershell
   .\scripts\run_stress_suite.ps1
   ```
3. **开机零常驻显卡超频（当前已采用方案，零 `MSIAfterburner` / `RTSS` / `ProcessGovernor` 后台）**：
   - 运行 [scripts/persist_startup.ps1](scripts/persist_startup.ps1) 注册计划任务 `OC_Lab_Afterburner_Apply`（登录后 5s 调用 [scripts/apply_gpu_once.ps1](scripts/apply_gpu_once.ps1) 写完参数即退出，风扇交回原生硬件 VBIOS 温控）。
4. **一键恢复默认**：
   ```powershell
   .\scripts\rollback_defaults.ps1
   ```
   > **隐私说明**：包含个人用户名、序列号、注册表导出与 `.pow` 的 `backup_20261226/` 目录已通过 `.gitignore` 严格排除在仓库之外，仅保留在本机。
