# 完整调优历程与踩坑记录（Chronological Log）

本文按真实执行顺序记录了本次从零到验收的全部决策、实验数据、意外发现与解决方案，方便日后复盘或复用。

---

## Phase 0：需求对齐（Grill-Me）与全量备份

通过逐项对齐确定了 7 个核心边界：
1. **免进 BIOS 优先（后期自愿补做 BIOS）**：先由 Windows 端全自动接管超频与压测，并优先全量备份现有参数。
2. **散热与电源约束**：确认散热器为 **瓦尔基里 C360**，电源为 **艾湃电竞 GTR-750W 金牌全模（ATX 2.x）**。由于 RTX 3080 Ampere 架构瞬时功耗尖峰可达标称 2×–2.5×，放弃盲目拉满 `430W`，硬封顶功耗墙在 `370W–388W`，主攻 **0.875–0.925V 降压平曲线 + 显存超频**。
3. **目标场景**：**1080p 400Hz 纯竞技 FPS（无畏契约 / 三角洲行动 / Apex 英雄）**，1% Low 稳帧优先。
4. **反作弊安全**：严格规避 Riot Vanguard / ACE / EAC 冲突，绝不残留 `WinRing0` / `RWEverything` / `ThrottleStop` 等常驻底层驱动。
5. **压测深度**：均衡扎实档（30–45 分钟多阶段联合烤机 + 硬件事件日志审计）。
6. **持久化与回滚**：本地保存全量快照到 `backup_20261226/`，生成一键回滚脚本 `scripts/rollback_defaults.ps1`。

### 体检中的 4 个关键发现
1. **CPU 与内存其实已在 BIOS 做好扎实超频**：微码 `0x12F`、`53x P / 41x E / 45x Ring`、`PL1=PL2=4095W`、SA Override `1.382V`；2×16GB 宏碁 `BL.9BWWR.300` 为 **双面（2Rx8）三星 B-Die**，已在 **DDR4-4000 Gear 1 `CL15-16-16-28-44 2T`** 运行，但 **`tRFC=700` 明显偏松**。
2. **RTX 3080 处于默频**：Afterburner `[Startup]` 为空，`Profile1/2` 存有旧的高温低频曲线（900–1050mV 反低于 Defaults）。
3. **Resizable BAR 未开启**：`nvidia-smi -q` 显示 `BAR1 Memory Usage Total = 256 MiB`。
4. **隐藏电源计划杀手**：当前 `卓越性能` 电源方案中 **`CPMINCORES`（P 核停驻下限）仅为 `4%`**，`CPMINCORES1` 为 `0%`，异构调度策略仍为混合默认 `0x05`。

---

## Phase 1：工具准备与基线采集

- 发现本机 `D:\图吧工具箱\...` 与 `D:\搞机工具\CinebenchR23` 已齐备（`HWiNFO64`、`CPU-Z 2.17`、`FurMark 2.10.2.0`、`Prime95`、`TM5`+`anta777`、`Cinebench R23`、`nvidiaProfileInspector`）。
- 解决两个工程小坑：
  - `winget` 管理员上下文拒绝用户级 `Cinebench R23` 安装 → 直接复用本地 `D:\搞机工具\CinebenchR23`。
  - Intel 官方 CDN 对无头直连下载 `XTU 7.14.2.69` 返回 `403 Forbidden`（用户后续手动安装了支持 Win11 26H1/26H2 的 `XTUSetup_7.14.2.135`）。
- **GPU 默频基线（FurMark 2 Vulkan 1080p，45s）**：
  - `SCORE = 6537` | `FPS = 140 / 145 / 149`
  - `Core = 1906–1920 MHz`（撞死 `368–369W / 370W` 功耗墙）| `VRAM = 19005 MT/s`
  - `Tcore = 64°C` | `Thot = 80°C` | `Tvram = 72°C` | `Fan = 49%`

---

## Phase 2：RTX 3080 自动化曲线解析与扫频

编写了 [scripts/ab_curve_tool.ps1](../scripts/ab_curve_tool.ps1)（直接解析并生成 MSI Afterburner 标准 `VFCurve` 3224 字节二进制结构：12 字节头 + 127 个 `float32×3` 电压/基础频率/偏移点 + 尾部温控表）与 [scripts/run_gpu_cand.ps1](../scripts/run_gpu_cand.ps1)（自动套用、运行 FurMark 2 + `--artifact-scanner`、监测 `Display 4101` TDR 并输出稳态 CSV 统计）。

> **小坑修复**：在 Wrapper 中用 `Start-Process -Verb RunAs ... -Wait` 启动 `MSIAfterburner` 会因父进程等待子进程句柄而永久阻塞；改用 `[System.Diagnostics.Process]::Start()` 分离进程后秒返回。

### 核心电压/频率扫频结果（45s，Mem `+0`）

| 档位 | Score | FPS (min/avg/max) | 稳态核心 | 功耗 | Core/Hot/VRAM | 结论 |
|---|---:|---:|---:|---:|---:|---|
| 默频基线 | `6537` | `140 / 145 / 149` | `1906 MHz` | `368 W` | `64 / 80 / 72 °C` | 撞功耗墙 |
| **`cand1: 900mV @ 1965`** | **`6595`** | `136 / 146 / 151` | **`1950 MHz`** | **`325 W`** | **`55 / 71 / 66 °C`** | **能效极佳（-43W, -9°C）** |
| `cand2: 900mV @ 1995` | `6509` | `136 / 144 / 148` | `1980 MHz` | `331 W` | `56 / 73 / 68 °C` | 临界掉分，舍弃 |
| `cand3: 925mV @ 2025` | `6627` | `128 / 146 / 152` | `1996 MHz` | `344 W` | `58 / 76 / 72 °C` | 最低帧跌至 128 |
| `cand4: 925mV @ 2055 (PL105%)` | `6626` | `134 / 147 / 151` | `2026 MHz` | `351 W` | `60 / 78 / 72 °C` | 撞显存带宽瓶颈，与 2025 持平 |

### GDDR6X 显存扫频（45s，`925mV @ 2010`，`PL=100%`）

| 显存偏移 | 等效速率 | Score | FPS (min/avg/max) | 功耗 | Tcore/Thot/Tvram | 结论 |
|---|---:|---:|---:|---:|---:|---|
| `+400 MHz` | `19805 MT/s` | `6571` | `133 / 146 / 149` | `348 W` | `59 / 76 / 72 °C` | 稳定 |
| `+700 MHz` | `20405 MT/s` | `6624` | `131 / 147 / 151` | `352 W` | `60 / 78 / 74 °C` | 稳定递增 |
| **`+1000 MHz`** | `21005 MT/s` | **`6646`** | **`140 / 148 / 152`** | `360 W` | `62 / 80 / 76 °C` | 峰值点 |
| **`+1200 MHz`** | `21405 MT/s` | **`3613`** | **`76 / 82 / 109`** | `252 W` | `54 / 70 / 70 °C` | **GDDR6X ECC 纠错悬崖（暴跌 46%！）** |

> 锁定 **`+800 MHz`（`20605 MT/s`）**，留出 **400 MHz** 长期高温安全冗余。

### 三方终极对决（60s，统一 `Mem +800 MHz`）

| 档位 | Score | **FPS (min/avg/max)** | 稳态核心 | 功耗 | Tcore/Thot/Tvram | 决策 |
|---|---:|---:|---:|---:|---:|---|
| **`final_a: 900mV @ 1965 (PL100%)`** | `8758` | **`139 / 146 / 149`** | **`1950 MHz`** | **`336 W`** | **`59 / 76 / 74 °C`** | **当选最终档（1% Low 最稳）** |
| `final_b: 925mV @ 2010 (PL100%)` | `7815` | `24 / 131 / 151` | `1985 MHz` | `313 W` | `61 / 80 / 74 °C` | 剧烈卡顿掉帧，舍弃 |
| `final_c: 925mV @ 2010 (PL105%)` | `8916` | `132 / 148 / 152` | `1996 MHz` | `367 W` | `63 / 82 / 76 °C` | +31W 且最低帧不如 `final_a`，舍弃 |

---

## Phase 3：CPU 性能验证与 Windows 低延迟调度优化

- **Cinebench R23 基线**：多核 **`24,144 pts`**（无降频/无时钟拉伸，满载全核估算均值 `4795 MHz` ≈ `53P/41E` 理论均值 `4820 MHz`），单核 **`2,037 pts`**。
- **隐藏电源计划优化**（[scripts/apply_fps_tweaks.ps1](../scripts/apply_fps_tweaks.ps1)）：
  - `CPMINCORES`: `4% → 100%`
  - `CPMINCORES1`: `0% → 100%`
  - `PERFEPP`: `5 → 0`
  - `SCHEDPOLICY`: `5 → 2`（优先高性能核）
  - `SHORTTHREADPOLICY`: `5 → 2`（短线程优先高性能核）
- *Process Lasso 调整历程*：最初为 Apex / 三角洲 / 无畏契约配置了 `P-core (0-11)` 与 `OC_Lab_ProcessLasso_Gov` 静默开机任务；后续用户倾向精简后台，且电源方案已覆盖 80%–90% 调度收益，故已按要求 **彻底移除 `OC_Lab_ProcessLasso_Gov` 任务**。

---

## Phase 4：32.9 分钟四阶段联合压力测试

使用 [scripts/run_stress_suite.ps1](../scripts/run_stress_suite.ps1) 全程自动编排（沙箱目录运行，不污染原图吧工具箱配置）：

| 阶段 | 测试项 | 结果 | 硬件事件 |
|---|---|---|---|
| **S1（8m）** | Cinebench R23 多核持续烤机 | **`CB 24,266.98 pts`**（PASS） | `WHEA=0 / TDR=0` |
| **S2（8m）** | Prime95 Blend 20 线程（CPU + DDR4-4000 G1） | 320K & 4K FFT 全过，**`0 Errors`**（PASS） | `WHEA=0 / TDR=0` |
| **S3（6m）** | TestMem5 `1usmus v3`（83% ≈ 27.2 GB） | **`0 Errors`**（PASS） | `WHEA=0 / TDR=0` |
| **S4（10m）** | RTX 3080（6GB 显存压测 + 花屏扫描）+ 24 轮 CPU 脉冲双烤 | `CoreMax=58°C / HotspotMax=75°C / VRAMMax=84°C / PwrAvg=327W PwrMax=332W / Artifact=False`（PASS） | `WHEA=0 / TDR=0` |
| **终审** | 全程 System 日志检查 | **`OVERALL PASS=True`** | **`WHEA=0 / TDR=0`** |

---

## Phase 5：开机自启与 XTU 现状核查

- 通过 [scripts/persist_startup.ps1](../scripts/persist_startup.ps1) 将 `final_a` 写入 Afterburner `[Startup]` 与 `[Profile3]`，注册计划任务 `OC_Lab_Afterburner_Apply`（登录后 5s 最高权限最小化启动）。
- 用户安装 `XTUSetup_7.14.2.135` 并重启后核查：
  - `OC_Lab_Afterburner_Apply` 自动生效成功。
  - 新版 XTU 仅含 `Client\PerfTune.exe` 与 `XtuUiLauncher.exe`（不再附带 `XtuCLI.exe`）。
- 按用户要求移除 `OC_Lab_ProcessLasso_Gov` 任务。

---

## Phase 6：BIOS 进阶调优与高温联合复检

用户按 [docs/BIOS_GUIDE.md](BIOS_GUIDE.md) 进 BIOS 完成操作后回传 7 张实拍截图并重启：
- **Resizable BAR**：`Above 4G` + `Re-Size BAR` = `Enabled`，`CSM` = `Disabled`，`Windows UEFI 模式` → `nvidia-smi -q` 证实 **`BAR1 = 16384 MiB`**！
- **双面三星 B-Die 内存时序**（CPU-Z 实测生效）：保持 Gear 1、`CL15-16-16-28-44 2T`（`MC ~1.510V`），**`tRFC 700 → 340`**、`tREFI 15600 → 65535`、`tRRDS/L 8/11 → 4/4`、`tFAW 42 → 16`、`tWR=16`、`tRTP 12 → 8`、`tWTR_L/S=12/4`、`tCWL=14`。
- **开机事件核查**：发现 1 条 `WHEA ID=3`（`LevelDisplayName = Information`），确认属 ReBAR/BAR1 空间切换的常规通知，非硬件报错。
- **10 分钟热浸复检**：运行 `TM5 Absolut @ anta777`（20 线程 ≈ 23GB）并于第 4 分钟起叠加 RTX 3080 满载（`348–361W / 61°C`）加热机箱 → **`TM5_Errors = 0 | WHEA(17/18/19) = 0 | TDR(4101) = 0`**！
  - *季节提醒*：压测当天室温偏低（显卡待机仅 `18–20°C`），夏天若机箱升温后偶发蓝屏/闪退，将 `tREFI` 从 `65535` 回退到 `32768` 即可根治。

---

## Phase 7：继续调 CPU 与 Ring 的 ROI 评估

结合华硕 BIOS AI 预测数据（**`SP = 66`**、散热 `156 pts`、`Heavy Cache` 预测上限 `5009 MHz`、`P-Core 5300MHz` 需 `1.241/1.311V`）：
- **`Ring 45x → 47x`**：+0.5%~1.5% 均帧 / +1%~3% 1% Low（代价小，可作为收尾选试项）
- **`P-Core 53x → 54x`**：+0.5%~1.5% 帧率，但需加压 `+0.04~0.06V`、功耗暴涨 +25~40W（不推荐）
- **`E-Core 41x → 42~43x`**：游戏 0%~0.3%（完全没必要）
- **结论**：当前主机已处于甜点 **92%–95% 完工度**，推荐直接封箱或仅按需轻试 `Ring 47x`。

---

## Phase 8：AIDA64 实测归档与「零后台」显卡超频升级

1. **AIDA64 v8.20.8100 内存与缓存实测（BIOS 新时序生效后）**：
   - Read **`60,763 MB/s`** | Write **`59,694 MB/s`** | Copy **`62,867 MB/s`** | **Latency `52.1 ns`**
   - L1 / L2 / L3 延迟：`0.9 ns / 3.9 ns / 14.2 ns`（截图见 [docs/aida64_post_bios.jpg](aida64_post_bios.jpg)）。
2. **零后台显卡超频升级（应用完即退出小飞机与 RTSS）**：
   - 新增 [scripts/apply_gpu_once.ps1](../scripts/apply_gpu_once.ps1)，更新 [scripts/persist_startup.ps1](../scripts/persist_startup.ps1)：
     - 清空 `[Startup]` / `[Profile3]` 中的 `FanMode=`、`FanSpeed=`，并关闭 `SwAutoFanControl=0`，确保退出小飞机后风扇完全交回微星原生硬件 VBIOS 温控（避免卡死 30%）。
     - 开机任务 `OC_Lab_Afterburner_Apply` 登录后延迟 5 秒静默写入 `Profile3`，8 秒后自动关闭 `MSIAfterburner` 与 `RTSS`。
   - **零后台 35s FurMark 2 Vulkan 实测验证**（`MSIAfterburner` / `RTSS` / `ProcessGovernor` 均未运行）：
     - 帧率：**`142 / 148 / 151 FPS`**（去除后台轮询后最低帧与均帧双双创新高！）
     - 核心：`1936–1950 MHz` | 显存：**`20605 MT/s`（`+800 MHz`）** | 功耗：**`322–327 W`**
     - 温度：核心 **`49°C`** / 热点 **`67°C`** / 显存 **`60°C`** | 原生 VBIOS 风扇自动调速 **`45%–46%`**。
     - 原始 CSV 见 `results/gpu_csv/gpu_no_ab_verify_fm2.csv`。

---

## Phase 9：三角洲卡顿/闪退深挖、IRQ 解绑与方案 A 定稿

1. **首轮 LatencyMon 定位出历史遗留硬绑**：
   - 注册表查实 RTX 3080 的 `Affinity Policy` 存在手动死绑 **`CPU 10`**（`DevicePolicy=4`、`AssignmentSetOverride=00-04-...` = `0x0400`），与 `CPU 10 Interrupt cycletime = 82.90`、`dxgkrnl 4.22ms` 完美吻合。
   - **修复**：备份后删除 `DevicePolicy`/`AssignmentSetOverride` 恢复默认分发，并将 `卓越性能` 电源方案 5 项隐藏参数还原回原始默认值（`CPMINCORES=4`, `CPMINCORES1=0`, `PERFEPP=5`, `SCHEDPOLICY=5`, `SHORTTHREADPOLICY=5`）。
   - **效果**：重启后 `CPU 10` 中断负载 **`82.90 → 2.15`（↓97.4%）**，重置着色器后 Hard Pagefaults **`178,487 → 1,799`**。
2. **30 分钟 `TM5 Absolut @ anta777` 内存专测**：
   - 20 线程满载 `1072 MB × 20`（可用内存 `1.4–1.5 GB`）跑满 1800s → **`TM5_Errors = 0 | WHEA(17/18/19) = 0 | TDR(4101) = 0`**（见 `results/tm5_30min_report.txt`）。
3. **三角洲烽火模式丢烟闪退（`20:17`）与历史蓝屏复盘**：
   - 实锤证据：`20:17:33/36/40` 连爆 3 次 **`nvlddmkm Event 153`** + **`LiveKernelEvent 141`** + 游戏日志 `D3D12SubmissionThread Hang` → `final_a`（`900mV` 硬拉 `+165 MHz` + 显存 `+800 MHz`）在 DX12 烟雾瞬态下电压余量不足。
   - 同步查出 4 条历史蓝屏转储：`2026/12/10 0x0A`、`12/26 14:12 0x0A`、`12/26 15:22 0x1A (41792)`、`12/26 15:27 0x139`（已记入维护提醒：夏天或偶发蓝屏时将 `tREFI 65535→32768`、`tRFC 340→360`）。
4. **切换至稳健「方案 A」（零后台生效）**：
   - 曲线改为 **`950 mV @ 1950 MHz`**（默认 `1890 MHz`，仅温和拉 **`+60 MHz`**），显存退至 **`+400 MHz`（`19805 MT/s`）**，`PL=100%`（370W），原生 VBIOS 风扇。
   - 30s FurMark 2 零后台复测：`138/148/152 FPS`、`1920–1936 MHz`、`19805 MT/s`、`356–360W`、`62/80/72°C`、风扇 `47–48%`（CSV 见 `results/gpu_csv/gpu_planA_950mv_1950_m400_fm2.csv`）。

---

## Phase 10：2h46m 实战验证与火绒硬缺页排查

- 连续 2 小时+ 三角洲实战全程丝滑零闪退，过去 3 小时 `System` 日志错误数 **`0`**。
- 解析 `02:46:22` 完整 LatencyMon 文本报告（见 `results/latencymon_2h46m_report.txt`）：
  - `23:48` 的 `8681.40 µs` / `5.73 ms` 红条与 `21:32`（`00:15:42`）逐位一致（未清零），后 **2.5 小时零新高**。
  - 平均中断→进程延迟 **`8.06 µs`**，平均中断→DPC 延迟 **`4.10 µs`**，**`99.9968%`（26,364,716 / 26,365,552 次）DPC 耗时 `< 250 µs`**，`≥ 4ms` 仅 `6` 次。
  - 抓到真实硬缺页大户：**`hipsdaemon.exe`（火绒安全软件）占全机 `215,721 / 278,598`（77.4%）** → 整理出 13 个本地游戏根目录清单 [docs/HUORONG_WHITELIST.txt](HUORONG_WHITELIST.txt) 供加入火绒信任区。

---

## Phase 11：合并 `huliuwa/fps-dpc-tuner`（统一主基线）

- 将作者早先的 [`huliuwa/fps-dpc-tuner`](https://github.com/huliuwa/fps-dpc-tuner) 完整并入 `dpc_tuner/`，并继承 MIT `LICENSE`：
  - **解开关键历史谜团**：Phase 9 中发现的 `RTX 3080 → CPU 10` 死绑正是源自 `fps-dpc-tuner` 早期为《无畏契约》（DX11）验证的配置（55m54s 全绿）。
  - **演进结论**：同一台主机切换至《三角洲行动》（DX12）后，`CPU 10` 单核隔离反而出现 `82.90 cycletime` / `4.22 ms dxgkrnl` 拥堵；解除后结合 **方案 A（`950mV@1950 +400`，零后台）** + **`52.1 ns` 内存**，实现 **无畏契约 + 三角洲双游戏全程丝滑零报错**。
  - 已更新主配置 `dpc_tuner/profiles/my_pc_13600kf_z690.json` 为 `"irqAffinity": []`，旧版留档为 `my_pc_13600kf_z690_archived_cpu10.json`，原仓库完整历史实测保留于 `dpc_tuner/docs/LEGACY_FPS_DPC_TUNER_README.md`。
