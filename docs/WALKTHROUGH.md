# 超频调优与压力测试完成报告（Walkthrough）

> **最终验收结论：`PASS`（全部 4 阶段联合压测共 32.9 分钟，零报错 / 零花屏 / 零 WHEA / 零 TDR）**

---

## 一、核心调优成果总览

### 1. 微星 RTX 3080 10G（`0x38971462`）— 降压超频 + 显存超频

| 指标 | 默频基线（45s） | **最终稳定档 `final_a`（60s / 双烤 10m）** | 变化 |
|---|---:|---:|---:|
| 核心曲线 | 默认（撞 370W 功耗墙波动） | **`900 mV @ 1965 MHz` 平曲线** | **稳锁甜点高频** |
| 满载稳态核心频率 | `1906 MHz` | **`1950 MHz`**（标准满载）/ `1888 MHz`（6GB 显存双烤极限） | **+44 MHz** |
| 显存频率 | `19005 MT/s`（+0） | **`20605 MT/s`（`+800 MHz`）** | **+1600 MT/s** |
| FurMark 2 VK 均帧 / **最低帧** | `145` / `140` FPS | **`146` / `139` FPS**（三档对决中 1% Low 最稳） | **稳帧胜出** |
| 满载功耗 | `368 W` | **`336 W`**（标准）/ **`327 W 均 / 332 W 峰`**（双烤） | **-32 ~ -41 W** |
| GPU 核心 / 热点温度 | `64 °C` / `80 °C` | **`59 °C` / `76 °C`**（标准）；`58 °C` / `75 °C`（双烤） | **-5 ~ -6 °C** |
| 显存温度 | `72 °C` | `74 °C`（标准）/ **`84 °C`**（6GB 显存极限双烤，安全线内） | 健康充裕 |
| 风扇转速 | `49%` | `46%`（标准）/ `51–59%`（极限双烤） | 更安静冷静 |
| 功耗墙上限 | `370 W`（100%） | **`370 W`（100%，未触及 750W 电源瞬时风险）** | 安全余量充足 |

#### 关键寻优过程记录（数据驱动避坑）

- **核心曲线拐点**：
  - `900mV @ 1965` → `6595` 分 / `325W` / `55°C`（**能效甜点**）
  - `900mV @ 1995` → `6509` 分（掉分，疑似临界不稳定，**已舍弃**）
  - `925mV @ 2025` → `6627` 分 / `344W` / 最低帧掉至 `128`
  - `925mV @ 2055 (PL105%)` → `6626` 分 / `351W`（与 2025 持平）
- **GDDR6X 显存 ECC 纠错悬崖（重大拦截）**：
  - `+400` → `6571` | `+700` → `6624` | **`+1000` → `6646`** | **`+1200` → `3613`（暴跌 46%！）**
  - `+1200 MHz` 虽然未崩溃，但触发 GDDR6X 严重纠错重传。因此锁定 **`+800 MHz`**，预留 **400 MHz 安全冗余**。
- **60 秒三档终极对决（均为 Mem `+800 MHz`）**：
  - **`final_a`（`900mV @ 1965`, `PL100%`）**：`139 / 146 / 149 FPS`（`336W`，**最低帧最稳，当选最终档**）
  - `final_b`（`925mV @ 2010`, `PL100%`）：`24 / 131 / 151 FPS`（出现严重掉帧卡顿，**舍弃**）
  - `final_c`（`925mV @ 2010`, `PL105%`）：`132 / 148 / 152 FPS`（`367W`，多 31W 但最低帧不如 `final_a`，**舍弃**）

---

### 2. CPU（i5-13600KF）与内存基线实测

体检发现你的 BIOS（`4301`，微码 **`0x12F`**）已经做好了非常扎实的超频：
- **CPU**：全 P 核 **`53x`（5.3 GHz）** / 全 E 核 **`41x`（4.1 GHz）** / Ring **`45x`（4.5 GHz）** / PL1=PL2=**`4095 W`** / SA 电压 Override `1.382 V`
- **内存**：2×16GB **三星 B-Die**（宏碁 `BL.9BWWR.300`），已运行在 **DDR4-4000 MT/s Gear 1（UCLK=2000 MHz）`CL15-16-16-28-44 2T`**
- **Cinebench R23 实测成绩**：
  - **多核（1 轮）**：**`24,144 pts`**
  - **多核（8 分钟持续烤机）**：**`24,267 pts`**（零热降频、零时钟拉伸）
  - **单核**：**`2,037 pts`**

---

### 3. 反作弊安全的 1080p 400Hz FPS 低延迟调优

- **电源方案微调**（当前激活：`卓越性能` `e9a42b02-d5df-448d-aa00-03f14749eb61`）：

| 隐藏参数 | 修改前 | 修改后 | 作用 |
|---|---:|---:|---|
| `CPMINCORES`（P 核停驻下限） | `4%` (`0x04`) | **`100%` (`0x64`)** | 消除 P 核休眠唤醒导致的 1% Low 微卡顿 |
| `CPMINCORES1`（E 核停驻下限） | `0%` (`0x00`) | **`100%` (`0x64`)** | 消除核心停驻抖动 |
| `PERFEPP`（能耗偏好） | `5` | **`0`** | 最高硬件响应速度 |
| `SCHEDPOLICY`（异构线程调度） | `5`（自动） | **`2`（优先高性能核）** | 优先将主线程调度至 5.3GHz P 核 |
| `SHORTTHREADPOLICY`（短线程调度） | `5`（自动） | **`2`（优先高性能核）** | 优先将输入/爆发帧线程送往 P 核 |

- **Process Lasso 精准规则**（`C:\ProgramData\ProcessLasso\config\prolasso.ini`）：
  - **P 核亲和性绑定（`0-11`）** + **ProBalance 豁免** + **自动游戏模式**：
    - `r5apex_dx12.exe`（Apex 英雄）
    - `DeltaForceClient-Win64-Shipping.exe`（三角洲行动）
    - `VALORANT-Win64-Shipping.exe`（无畏契约）
  - *注：Riot Vanguard 可能会忽略外部亲和性写入，但不影响安全运行。*
- **反作弊驱动洁净度复核**：无 `WinRing0` / `RWEverything` / `ThrottleStop` / `AsIO` 等风险常驻驱动（`NONE (CLEAN!)`）。

---

## 二、32.9 分钟四阶段联合压力测试结果

| 阶段 | 测试内容 | 结果 | 硬件事件审计 |
|---|---|---|---|
| **Stage 1（8 min）** | Cinebench R23 多核持续烤机 | **`CB 24,266.98 pts`（PASS）** | `WHEA=0` / `TDR=0` |
| **Stage 2（8 min）** | Prime95 Blend 全 20 线程（CPU + DDR4-4000 G1） | **320K & 4K 全过，`0 Errors`（PASS）** | `WHEA=0` / `TDR=0` |
| **Stage 3（6 min）** | TestMem5（`1usmus v3`，83% ≈ 27.2 GB） | **`0 Errors`（PASS）** | `WHEA=0` / `TDR=0` |
| **Stage 4（10 min）** | RTX 3080（`final_a` + 6GB 显存压测 + 花屏扫描）+ 24 轮 CPU 脉冲瞬态双烤 | **`CoreMax=58°C / HotspotMax=75°C / VRAMMax=84°C / PwrMax=332W / Artifact=False`（PASS）** | `WHEA=0` / `TDR=0` |
| **终审** | 全程 Windows `System` 日志检查 | **总体 `OVERALL PASS=True`** | **`WHEA=0` / `TDR=0`** |

> 完整原始日志保存在 `D:\OC_Lab\logs\stress_suite_report.txt`。

---

## 三、开机自启与一键回滚

### 已配置的开机自启（均通过计划任务以最高权限静默加载）
- `OC_Lab_Afterburner_Apply`：登录延迟 5 秒最小化启动 `MSI Afterburner` 并应用 `Profile3`（`[Startup]` 已同步写入 `final_a` 参数）。
- `OC_Lab_ProcessLasso_Gov`：登录延迟 5 秒静默启动 `ProcessGovernor.exe`，自动接管三款 FPS 游戏的 P 核绑定与游戏模式。

### 全量备份与一键恢复默认
- 原始备份目录：[backup_20261226](file:///c:/Users/Administrator/Desktop/Gemini/超频/backup_20261226)（含原 Afterburner Profile1/2/Defaults、原 `prolasso.ini`、原电源方案 `.pow`、注册表快照、`cpuz_baseline.txt`、`nvidia_smi_baseline.txt`）。
- **一键回滚脚本**：[rollback_defaults.ps1](file:///c:/Users/Administrator/Desktop/Gemini/超频/scripts/rollback_defaults.ps1)（右键使用 PowerShell 运行即可恢复默认功耗墙、原始 Afterburner 配置、删除两条开机任务、还原 `prolasso.ini` 与电源方案）。

---

## 四、额外发现（未来若想进 BIOS 可免费再提性能）

1. **开启 Resizable BAR（目前关闭）**：检测到 `BAR1 Memory Usage Total = 256 MiB`。在 ROG Z690-A BIOS 中开启 `Above 4G Decoding` + `Resizable BAR` 后，RTX 3080 在《三角洲行动》等 DX12 游戏中通常可获得额外的帧率与 1% Low 提升。
2. **三星 B-Die 的 `tRFC` 偏松**：CPU-Z 显示当前 `tRFC = 700`。优质三星 B-Die 在 DDR4-4000 Gear 1 下往往可以收紧到 `300–360` 左右（需逐步压测），对 1080p 400Hz 竞技 FPS 的 1% Low 有显著潜力。
3. **Intel XTU 官方页面**（如需在系统内手动微调 Ring 45x→47x 或 P 核 53x→54x）：[Intel® XTU 官方下载页（ID 17881，7.14.2.135）](https://www.intel.com/content/www/us/en/download/17881/intel-extreme-tuning-utility-intel-xtu.html)（注：其 CDN 对命令行直连返回 403，本次未绕过或下载非官方源）。

---

## 五、BIOS 调优后复核记录（2026-12-26 15:41 追加）

- **`ProcessGovernor` 开机任务已按要求移除**（仅保留 `OC_Lab_Afterburner_Apply`，Windows `卓越性能` 电源方案中的 P 核调度与不停驻参数永久保留）。
- **Resizable BAR 开启确认**：`nvidia-smi -q` 实测 `BAR1 Memory Usage Total` 已由 `256 MiB` → **`16384 MiB`**。
- **双面三星 B-Die 新时序实测生效**（CPU-Z 复核）：DDR4-4000 Gear 1、`CL15-16-16-28-44 2T`、**`tRFC = 340`**、`tREFI = 65535`、`tRRDS/L = 4/4`、`tFAW = 16`、`tWR = 16`、`tRTP = 8`、`tWTR_L/S = 12/4`、`tCWL = 14`。
- **联合热浸压测验收（`TM5 Absolut @ anta777` 10 分钟 + 第 4 分钟起叠加 RTX 3080 ~358W 烤机升温）**：
  - `TM5_Errors = 0` | `WHEA(17/18/19) = 0` | `TDR(4101) = 0`（**PASS**）
  - *开机记录的 1 条 `WHEA ID=3` 属 `Information` 级常规硬件变更通知（ReBAR/BAR1 切换），非硬件报错。*
  - *季节温控提示*：当前室温较低（显卡待机仅 `18–20°C`），夏天若机箱升温后偶发游戏闪退或蓝屏，将 `tREFI` 从 `65535` 退回 `32768` 即可根治。

## 六、建议你顺手做的实战验证
- 进 BIOS 把当前已验收的配置再另存一档 **ASUS User Profile（Slot 2）**。
- 若后续还想继续微调最后一点 1% Low，可单独将 `Cache / Ring Ratio` 从 `45x` 试探到 `46x` / `47x`。
- 分别打开 **无畏契约 / 三角洲 / Apex 英雄** 各打 1–2 局，确认反作弊启动正常、体验帧率稳定性与 1% Low（如某款游戏怀疑 ReBAR 负优化，可用 `nvidiaProfileInspector` 对该游戏单独关闭）。
